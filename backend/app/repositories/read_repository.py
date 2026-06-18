from __future__ import annotations

from datetime import datetime
from typing import Any

from sqlalchemy import text

from app.core.database import connection_scope, fetch_all, fetch_one
from app.core.exceptions import ApiError, NotFoundError


def list_aircraft(
    page: int,
    page_size: int,
    aircraft_no: str | None = None,
    aircraft_model: str | None = None,
    service_status: str | None = None,
) -> dict[str, Any]:
    filters = []
    params: dict[str, Any] = {"limit": page_size, "offset": (page - 1) * page_size}
    if aircraft_no:
        filters.append("aircraft_no LIKE :aircraft_no")
        params["aircraft_no"] = f"%{aircraft_no}%"
    if aircraft_model:
        filters.append("aircraft_model LIKE :aircraft_model")
        params["aircraft_model"] = f"%{aircraft_model}%"
    if service_status:
        filters.append("service_status = :service_status")
        params["service_status"] = service_status
    where = f"WHERE {' AND '.join(filters)}" if filters else ""
    rows = fetch_all(
        f"""
        SELECT aircraft_no, aircraft_model, service_status, created_at
        FROM aircraft
        {where}
        ORDER BY aircraft_no
        LIMIT :limit OFFSET :offset
        """,
        params,
    )
    total = fetch_one(f"SELECT COUNT(*) AS total FROM aircraft {where}", params)["total"]
    return {"rows": rows, "total": total}


def get_aircraft(aircraft_no: str) -> dict[str, Any]:
    row = fetch_one(
        """
        SELECT aircraft_no, aircraft_model, service_status, created_at
        FROM aircraft
        WHERE aircraft_no = :aircraft_no
        """,
        {"aircraft_no": aircraft_no},
    )
    if not row:
        raise NotFoundError("Aircraft not found", "AIRCRAFT_NOT_FOUND")
    return row


def list_components(
    page: int,
    page_size: int,
    component_no: str | None = None,
    model_code: str | None = None,
    current_status: str | None = None,
    batch_no: str | None = None,
) -> dict[str, Any]:
    filters = []
    params: dict[str, Any] = {"limit": page_size, "offset": (page - 1) * page_size}
    if component_no:
        filters.append("c.component_no LIKE :component_no")
        params["component_no"] = f"%{component_no}%"
    if model_code:
        filters.append("cm.model_code = :model_code")
        params["model_code"] = model_code
    if current_status:
        filters.append("c.current_status = :current_status")
        params["current_status"] = current_status
    if batch_no:
        filters.append("c.batch_no = :batch_no")
        params["batch_no"] = batch_no
    where = f"WHERE {' AND '.join(filters)}" if filters else ""
    rows = fetch_all(
        f"""
        SELECT c.component_no, cm.model_code, cm.model_name, cm.category,
               c.batch_no, c.manufacture_date, c.inbound_at, c.current_status
        FROM component AS c
        JOIN component_model AS cm ON cm.model_id = c.model_id
        {where}
        ORDER BY c.component_no
        LIMIT :limit OFFSET :offset
        """,
        params,
    )
    total = fetch_one(
        f"""
        SELECT COUNT(*) AS total
        FROM component AS c
        JOIN component_model AS cm ON cm.model_id = c.model_id
        {where}
        """,
        params,
    )["total"]
    return {"rows": rows, "total": total}


def get_component(component_no: str) -> dict[str, Any]:
    row = fetch_one(
        """
        SELECT c.component_no, cm.model_code, cm.model_name, cm.category,
               c.batch_no, c.manufacture_date, c.inbound_at, c.current_status,
               a.aircraft_no AS current_aircraft_no,
               ir.position_code AS current_position_code,
               EXISTS (
                 SELECT 1 FROM retirement_record rr WHERE rr.component_id = c.component_id
               ) AS is_retired
        FROM component AS c
        JOIN component_model AS cm ON cm.model_id = c.model_id
        LEFT JOIN installation_record AS ir
          ON ir.component_id = c.component_id AND ir.removed_at IS NULL
        LEFT JOIN aircraft AS a ON a.aircraft_id = ir.aircraft_id
        WHERE c.component_no = :component_no
        """,
        {"component_no": component_no},
    )
    if not row:
        raise NotFoundError("Component not found", "COMPONENT_NOT_FOUND")
    return row


def lifecycle(component_no: str, as_of_time: datetime, flight_start: datetime | None, flight_end: datetime | None) -> dict[str, Any]:
    component = get_component(component_no)
    params = {
        "component_no": component_no,
        "as_of_time": as_of_time,
        "flight_start": flight_start,
        "flight_end": flight_end,
    }
    location_rows = fetch_all(
        """
        SELECT a.aircraft_no, ir.position_code, ir.installed_at, ir.removed_at
        FROM component c
        JOIN installation_record ir ON ir.component_id = c.component_id
        JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
        WHERE c.component_no = :component_no
          AND ir.installed_at <= :as_of_time
          AND (ir.removed_at IS NULL OR :as_of_time < ir.removed_at)
        ORDER BY ir.installed_at DESC, ir.installation_id DESC
        """,
        params,
    )
    if len(location_rows) > 1:
        raise ApiError(
            "Multiple active locations found at as_of_time",
            "LIFECYCLE_LOCATION_CONFLICT",
            409,
        )
    location_as_of = location_rows[0] if location_rows else None
    events = fetch_all(
        """
        WITH target_component AS (
          SELECT c.component_id, c.component_no, c.batch_no, c.inbound_at, c.current_status,
                 cm.model_code, cm.model_name
          FROM component c
          JOIN component_model cm ON cm.model_id = c.model_id
          WHERE c.component_no = :component_no
        ),
        events AS (
          SELECT tc.inbound_at AS event_time, 10 AS event_order, 'INBOUND' AS event_type,
                 JSON_OBJECT('component_no', tc.component_no, 'batch_no', tc.batch_no) AS detail
          FROM target_component tc
          UNION ALL
          SELECT ir.installed_at, 20, 'INSTALL',
                 JSON_OBJECT('aircraft_no', a.aircraft_no, 'position_code', ir.position_code, 'reason', ir.install_reason)
          FROM target_component tc
          JOIN installation_record ir ON ir.component_id = tc.component_id
          JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
          UNION ALL
          SELECT ir.removed_at, 30, 'REMOVE',
                 JSON_OBJECT('aircraft_no', a.aircraft_no, 'position_code', ir.position_code, 'reason', ir.remove_reason)
          FROM target_component tc
          JOIN installation_record ir ON ir.component_id = tc.component_id
          JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
          WHERE ir.removed_at IS NOT NULL
          UNION ALL
          SELECT mr.created_at, 40, 'MAINTENANCE_CREATED',
                 JSON_OBJECT('maintenance_id', mr.maintenance_id, 'status', mr.status, 'type', mr.maintenance_type)
          FROM target_component tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
          UNION ALL
          SELECT mr.started_at, 50, 'MAINTENANCE_STARTED',
                 JSON_OBJECT('maintenance_id', mr.maintenance_id)
          FROM target_component tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
          WHERE mr.started_at IS NOT NULL
          UNION ALL
          SELECT mr.completed_at, 60, 'MAINTENANCE_COMPLETED',
                 JSON_OBJECT('maintenance_id', mr.maintenance_id, 'result', mr.result)
          FROM target_component tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
          WHERE mr.completed_at IS NOT NULL
          UNION ALL
          SELECT mrr.released_at, 70, 'MAINTENANCE_RELEASED',
                 JSON_OBJECT('release_id', mrr.release_id, 'reason', mrr.release_reason)
          FROM target_component tc JOIN maintenance_release_record mrr ON mrr.component_id = tc.component_id
          UNION ALL
          SELECT rr.retired_at, 80, 'RETIRED',
                 JSON_OBJECT('retirement_id', rr.retirement_id, 'reason', rr.reason)
          FROM target_component tc JOIN retirement_record rr ON rr.component_id = tc.component_id
        )
        SELECT event_time, event_order, event_type, detail
        FROM events
        WHERE event_time IS NOT NULL
          AND event_time <= :as_of_time
        ORDER BY event_time, event_order, event_type
        """,
        params,
    )
    install_summary = fetch_one(
        """
        SELECT c.component_no,
               COUNT(ir.installation_id) AS installation_count,
               COALESCE(SUM(CASE WHEN ir.removed_at IS NOT NULL AND ir.removed_at <= :as_of_time
                 THEN TIMESTAMPDIFF(HOUR, ir.installed_at, ir.removed_at) ELSE 0 END), 0) AS closed_installation_hours,
               COALESCE(SUM(CASE WHEN ir.installed_at <= :as_of_time
                   AND (ir.removed_at IS NULL OR :as_of_time < ir.removed_at)
                 THEN TIMESTAMPDIFF(HOUR, ir.installed_at, :as_of_time) ELSE 0 END), 0) AS active_installation_hours,
               COALESCE(SUM(TIMESTAMPDIFF(HOUR, ir.installed_at, LEAST(COALESCE(ir.removed_at, :as_of_time), :as_of_time))), 0) AS total_installation_hours
        FROM component c
        LEFT JOIN installation_record ir
          ON ir.component_id = c.component_id
         AND ir.installed_at <= :as_of_time
        WHERE c.component_no = :component_no
        GROUP BY c.component_id, c.component_no
        """,
        params,
    )
    flight_filter = ""
    if flight_start is not None and flight_end is not None:
        flight_filter = "AND :flight_start <= fl.takeoff_time AND fl.landing_time <= :flight_end"
    flight_summary = fetch_one(
        f"""
        WITH target_component AS (
          SELECT component_id FROM component WHERE component_no = :component_no
        ),
        eligible_flights AS (
          SELECT DISTINCT fl.flight_id,
                 TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time) / 60.0 AS flight_hours
          FROM target_component tc
          JOIN installation_record ir ON ir.component_id = tc.component_id
          JOIN flight_log fl ON fl.aircraft_id = ir.aircraft_id
          WHERE ir.installed_at <= fl.takeoff_time
            AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
            AND fl.landing_time <= :as_of_time
            {flight_filter}
        )
        SELECT COUNT(*) AS flight_count,
               COALESCE(SUM(flight_hours), 0) AS flight_hours
        FROM eligible_flights
        """,
        params,
    )
    maintenance_orders = fetch_all(
        """
        SELECT mr.maintenance_id, mr.maintenance_type, mr.fault_description,
               mr.status AS database_current_status,
               CASE WHEN mr.completed_at <= :as_of_time THEN mr.result ELSE NULL END AS result,
               mr.created_at, mr.sent_at,
               CASE WHEN mr.started_at <= :as_of_time THEN mr.started_at ELSE NULL END AS started_at,
               CASE WHEN mr.completed_at <= :as_of_time THEN mr.completed_at ELSE NULL END AS completed_at,
               mr.cancel_reason,
               CASE WHEN mr.status = 'cancelled' THEN FALSE ELSE NULL END AS cancelled_at_available
        FROM component c
        JOIN maintenance_record mr ON mr.component_id = c.component_id
        WHERE c.component_no = :component_no
          AND mr.created_at <= :as_of_time
        ORDER BY mr.created_at, mr.maintenance_id
        """,
        params,
    )
    retirement = fetch_one(
        """
        SELECT rr.retirement_id, rr.retired_at, rr.reason, rr.remark,
               rr.source_maintenance_id
        FROM component c
        JOIN retirement_record rr ON rr.component_id = c.component_id
        WHERE c.component_no = :component_no
          AND rr.retired_at <= :as_of_time
        """,
        params,
    )
    lifecycle_component = {
        key: value
        for key, value in component.items()
        if key not in {"current_status", "current_aircraft_no", "current_position_code"}
    }
    lifecycle_component["database_current_status"] = component.get("current_status")
    return {
        "component": lifecycle_component,
        "location_as_of": location_as_of,
        "current_location": location_as_of,
        "usage_summary": {
            **(install_summary or {}),
            **(flight_summary or {}),
        },
        "maintenance_orders": maintenance_orders,
        "events": events,
        "retirement": retirement,
    }


def aircraft_assembly(aircraft_no: str, as_of_time: datetime) -> dict[str, Any]:
    aircraft = get_aircraft(aircraft_no)
    rows = fetch_all(
        """
        WITH target_aircraft AS (
          SELECT aircraft_id, aircraft_no, aircraft_model
          FROM aircraft
          WHERE aircraft_no = :aircraft_no
        ),
        current_assembly AS (
          SELECT ir.installation_id, ir.component_id, ir.aircraft_id, ir.position_code, ir.installed_at, ir.removed_at
          FROM installation_record ir
          JOIN target_aircraft ta ON ta.aircraft_id = ir.aircraft_id
          WHERE ir.installed_at <= :as_of_time
            AND (ir.removed_at IS NULL OR :as_of_time < ir.removed_at)
        ),
        current_flight AS (
          SELECT ca.installation_id,
                 COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS current_installation_flight_hours
          FROM current_assembly ca
          LEFT JOIN flight_log fl
            ON fl.aircraft_id = ca.aircraft_id
           AND ca.installed_at <= fl.takeoff_time
           AND fl.landing_time <= :as_of_time
           AND (ca.removed_at IS NULL OR fl.landing_time <= ca.removed_at)
          GROUP BY ca.installation_id
        ),
        lifetime_flight AS (
          SELECT ir.component_id,
                 COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS lifetime_flight_hours
          FROM installation_record ir
          JOIN flight_log fl
            ON fl.aircraft_id = ir.aircraft_id
           AND ir.installed_at <= fl.takeoff_time
           AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
           AND fl.landing_time <= :as_of_time
          GROUP BY ir.component_id
        )
        SELECT ca.position_code, ca.installed_at,
               TIMESTAMPDIFF(HOUR, ca.installed_at, :as_of_time) AS current_installation_hours,
               c.component_no, c.current_status,
               cm.model_code, cm.model_name, cm.category, cm.design_life_hours,
               cf.current_installation_flight_hours,
               COALESCE(lf.lifetime_flight_hours, 0) AS lifetime_flight_hours,
               CASE
                 WHEN cm.design_life_hours IS NULL OR cm.design_life_hours = 0 THEN NULL
                 ELSE ROUND(COALESCE(lf.lifetime_flight_hours, 0) / cm.design_life_hours, 4)
               END AS life_usage_ratio
        FROM current_assembly ca
        JOIN component c ON c.component_id = ca.component_id
        JOIN component_model cm ON cm.model_id = c.model_id
        LEFT JOIN current_flight cf ON cf.installation_id = ca.installation_id
        LEFT JOIN lifetime_flight lf ON lf.component_id = ca.component_id
        ORDER BY ca.position_code
        """,
        {"aircraft_no": aircraft_no, "as_of_time": as_of_time},
    )
    return {"aircraft": aircraft, "assembly": rows}


def maintenance_orders(
    page: int,
    page_size: int,
    component_no: str | None,
    status: str | None,
    result: str | None,
    maintenance_type: str | None,
    responsible_operator_no: str | None,
    created_from: datetime | None,
    created_to: datetime | None,
) -> dict[str, Any]:
    filters = []
    params: dict[str, Any] = {"limit": page_size, "offset": (page - 1) * page_size}
    if component_no:
        filters.append("c.component_no = :component_no")
        params["component_no"] = component_no
    if status:
        filters.append("mr.status = :status")
        params["status"] = status
    if result:
        filters.append("mr.result = :result")
        params["result"] = result
    if maintenance_type:
        filters.append("mr.maintenance_type = :maintenance_type")
        params["maintenance_type"] = maintenance_type
    if responsible_operator_no:
        filters.append("ou.operator_no = :responsible_operator_no")
        params["responsible_operator_no"] = responsible_operator_no
    if created_from:
        filters.append("mr.created_at >= :created_from")
        params["created_from"] = created_from
    if created_to:
        filters.append("mr.created_at <= :created_to")
        params["created_to"] = created_to
    where = f"WHERE {' AND '.join(filters)}" if filters else ""
    rows = fetch_all(
        f"""
        SELECT mr.maintenance_id, c.component_no, mr.maintenance_type,
               mr.fault_description, mr.status, mr.result, mr.created_at,
               mr.sent_at, mr.started_at, mr.completed_at, mr.cancel_reason,
               ou.operator_no AS responsible_operator_no
        FROM maintenance_record mr
        JOIN component c ON c.component_id = mr.component_id
        JOIN operator_user ou ON ou.operator_id = mr.responsible_by
        {where}
        ORDER BY mr.created_at DESC, mr.maintenance_id DESC
        LIMIT :limit OFFSET :offset
        """,
        params,
    )
    total = fetch_one(
        f"""
        SELECT COUNT(*) AS total
        FROM maintenance_record mr
        JOIN component c ON c.component_id = mr.component_id
        JOIN operator_user ou ON ou.operator_id = mr.responsible_by
        {where}
        """,
        params,
    )["total"]
    return {"rows": rows, "total": total}


def maintenance_backlog(as_of_time: datetime, warning_threshold_hours: int, overdue_threshold_hours: int) -> list[dict[str, Any]]:
    return fetch_all(
        """
        WITH active_work AS (
          SELECT mr.*
          FROM maintenance_record mr
          WHERE mr.status IN ('open', 'in_progress')
        ),
        pending_without_order AS (
          SELECT c.component_id, c.component_no, 'missing_order' AS backlog_type,
                 COALESCE(
                   (SELECT MAX(mr.completed_at) FROM maintenance_record mr WHERE mr.component_id = c.component_id AND mr.completed_at IS NOT NULL),
                   c.inbound_at
                 ) AS waiting_since
          FROM component c
          WHERE c.current_status = 'maintenance_pending'
            AND NOT EXISTS (SELECT 1 FROM active_work aw WHERE aw.component_id = c.component_id)
        ),
        active_backlog AS (
          SELECT c.component_id, c.component_no, mr.status AS backlog_type,
                 CASE WHEN mr.status = 'open' THEN mr.sent_at ELSE mr.started_at END AS waiting_since
          FROM active_work mr
          JOIN component c ON c.component_id = mr.component_id
        ),
        combined AS (
          SELECT * FROM pending_without_order
          UNION ALL
          SELECT * FROM active_backlog
        )
        SELECT component_no, backlog_type, waiting_since,
               TIMESTAMPDIFF(HOUR, waiting_since, :as_of_time) AS waiting_hours,
               CASE
                 WHEN backlog_type = 'missing_order' THEN 'missing_order'
                 WHEN TIMESTAMPDIFF(HOUR, waiting_since, :as_of_time) >= :overdue THEN 'overdue'
                 WHEN TIMESTAMPDIFF(HOUR, waiting_since, :as_of_time) >= :warning THEN 'warning'
                 ELSE 'normal'
               END AS risk_category,
               CASE WHEN backlog_type = 'missing_order' THEN TRUE ELSE FALSE END AS waiting_since_is_estimate
        FROM combined
        ORDER BY risk_category, waiting_hours DESC, component_no
        """,
        {"as_of_time": as_of_time, "warning": warning_threshold_hours, "overdue": overdue_threshold_hours},
    )


def model_maintenance_stats() -> list[dict[str, Any]]:
    return fetch_all(
        """
        WITH component_counts AS (
          SELECT model_id, COUNT(*) AS component_count
          FROM component
          GROUP BY model_id
        ),
        maintenance_agg AS (
          SELECT c.model_id,
                 COUNT(DISTINCT mr.component_id) AS maintained_component_count,
                 COUNT(*) AS work_order_count,
                 SUM(mr.status = 'completed') AS completed_count,
                 SUM(mr.status = 'cancelled') AS cancelled_count,
                 SUM(mr.result = 'repaired') AS repaired_count,
                 SUM(mr.result = 'needs_rework') AS needs_rework_count,
                 SUM(mr.result = 'irreparable') AS irreparable_count,
                 AVG(CASE WHEN mr.status = 'completed' THEN TIMESTAMPDIFF(HOUR, mr.started_at, mr.completed_at) END) AS avg_repair_duration_hours,
                 MAX(CASE WHEN mr.status = 'completed' THEN TIMESTAMPDIFF(HOUR, mr.started_at, mr.completed_at) END) AS max_repair_duration_hours
          FROM component c
          JOIN maintenance_record mr ON mr.component_id = c.component_id
          GROUP BY c.model_id
        )
        SELECT cm.model_code, cm.model_name, cm.category,
               COALESCE(cc.component_count, 0) AS component_count,
               COALESCE(ma.maintained_component_count, 0) AS maintained_component_count,
               COALESCE(ma.work_order_count, 0) AS work_order_count,
               COALESCE(ma.completed_count, 0) AS completed_count,
               COALESCE(ma.cancelled_count, 0) AS cancelled_count,
               COALESCE(ma.repaired_count, 0) AS repaired_count,
               COALESCE(ma.needs_rework_count, 0) AS needs_rework_count,
               COALESCE(ma.irreparable_count, 0) AS irreparable_count,
               ma.avg_repair_duration_hours, ma.max_repair_duration_hours,
               CASE WHEN ma.completed_count > 0 THEN ma.needs_rework_count / ma.completed_count ELSE NULL END AS needs_rework_ratio,
               CASE WHEN ma.completed_count > 0 THEN ma.irreparable_count / ma.completed_count ELSE NULL END AS irreparable_ratio,
               ma.completed_count AS ratio_denominator
        FROM component_model cm
        LEFT JOIN component_counts cc ON cc.model_id = cm.model_id
        LEFT JOIN maintenance_agg ma ON ma.model_id = cm.model_id
        ORDER BY cm.model_code
        """
    )


def maintenance_intervals(model_code: str | None, component_no: str | None) -> dict[str, Any]:
    filters = ["mr.status = 'completed'", "mr.completed_at IS NOT NULL"]
    params: dict[str, Any] = {}
    if model_code:
        filters.append("cm.model_code = :model_code")
        params["model_code"] = model_code
    if component_no:
        filters.append("c.component_no = :component_no")
        params["component_no"] = component_no
    where = " AND ".join(filters)
    detail = fetch_all(
        f"""
        WITH completed_orders AS (
          SELECT c.component_id, c.component_no, cm.model_code, mr.maintenance_id, mr.completed_at,
                 LAG(mr.completed_at) OVER (PARTITION BY c.component_id ORDER BY mr.completed_at, mr.maintenance_id) AS previous_completed_at
          FROM component c
          JOIN component_model cm ON cm.model_id = c.model_id
          JOIN maintenance_record mr ON mr.component_id = c.component_id
          WHERE {where}
        )
        SELECT component_no, model_code, maintenance_id, previous_completed_at, completed_at,
               TIMESTAMPDIFF(HOUR, previous_completed_at, completed_at) AS interval_hours
        FROM completed_orders
        WHERE previous_completed_at IS NOT NULL
        ORDER BY model_code, component_no, completed_at
        """,
        params,
    )
    by_model = fetch_all(
        f"""
        WITH completed_orders AS (
          SELECT c.component_id, cm.model_code, mr.completed_at,
                 LAG(mr.completed_at) OVER (PARTITION BY c.component_id ORDER BY mr.completed_at, mr.maintenance_id) AS previous_completed_at
          FROM component c
          JOIN component_model cm ON cm.model_id = c.model_id
          JOIN maintenance_record mr ON mr.component_id = c.component_id
          WHERE {where}
        ),
        intervals AS (
          SELECT model_code, TIMESTAMPDIFF(HOUR, previous_completed_at, completed_at) AS interval_hours
          FROM completed_orders
          WHERE previous_completed_at IS NOT NULL
        )
        SELECT model_code, COUNT(*) AS sample_count, AVG(interval_hours) AS average_interval_hours
        FROM intervals
        GROUP BY model_code
        ORDER BY model_code
        """,
        params,
    )
    return {"detail": detail, "by_model": by_model}


def replacements() -> dict[str, Any]:
    by_position = fetch_all(
        """
        WITH seq AS (
          SELECT ir.installation_id, a.aircraft_no, ir.position_code, ir.installed_at,
                 LAG(ir.removed_at) OVER (PARTITION BY ir.aircraft_id, ir.position_code ORDER BY ir.installed_at, ir.installation_id) AS previous_removed_at,
                 ROW_NUMBER() OVER (PARTITION BY ir.aircraft_id, ir.position_code ORDER BY ir.installed_at, ir.installation_id) AS rn
          FROM installation_record ir
          JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
        )
        SELECT aircraft_no, position_code,
               SUM(rn > 1) AS replacement_count,
               SUM(rn > 1 AND previous_removed_at = installed_at) AS immediate_replacement_count
        FROM seq
        GROUP BY aircraft_no, position_code
        ORDER BY replacement_count DESC, aircraft_no, position_code
        """
    )
    by_model = fetch_all(
        """
        WITH seq AS (
          SELECT ir.installation_id, cm.model_code,
                 ROW_NUMBER() OVER (PARTITION BY ir.aircraft_id, ir.position_code ORDER BY ir.installed_at, ir.installation_id) AS rn
          FROM installation_record ir
          JOIN component c ON c.component_id = ir.component_id
          JOIN component_model cm ON cm.model_id = c.model_id
        )
        SELECT model_code, SUM(rn > 1) AS incoming_model_replacement_count
        FROM seq
        GROUP BY model_code
        ORDER BY incoming_model_replacement_count DESC, model_code
        """
    )
    return {"by_position": by_position, "by_incoming_model": by_model}


def retirement_analysis(as_of_time: datetime) -> list[dict[str, Any]]:
    return fetch_all(
        """
        WITH retired_components AS (
          SELECT rr.retirement_id, rr.component_id, rr.source_maintenance_id, rr.retired_at,
                 rr.reason, c.inbound_at, cm.model_code, cm.design_life_hours
          FROM retirement_record rr
          JOIN component c ON c.component_id = rr.component_id
          JOIN component_model cm ON cm.model_id = c.model_id
          WHERE rr.retired_at <= :as_of_time
        ),
        installation_duration AS (
          SELECT rc.retirement_id,
                 COALESCE(SUM(TIMESTAMPDIFF(HOUR, ir.installed_at, LEAST(COALESCE(ir.removed_at, rc.retired_at), rc.retired_at))), 0) AS installation_duration_hours
          FROM retired_components rc
          LEFT JOIN installation_record ir
            ON ir.component_id = rc.component_id
           AND ir.installed_at <= rc.retired_at
          GROUP BY rc.retirement_id
        ),
        flight_usage AS (
          SELECT rc.retirement_id,
                 COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS flight_usage_hours
          FROM retired_components rc
          LEFT JOIN installation_record ir
            ON ir.component_id = rc.component_id
           AND ir.installed_at <= rc.retired_at
          LEFT JOIN flight_log fl
            ON fl.aircraft_id = ir.aircraft_id
           AND ir.installed_at <= fl.takeoff_time
           AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
           AND fl.landing_time <= rc.retired_at
          GROUP BY rc.retirement_id
        )
        SELECT rc.model_code, rc.reason,
               COUNT(*) AS retired_count,
               SUM(rc.source_maintenance_id IS NULL) AS normal_retirement_count,
               SUM(rc.source_maintenance_id IS NOT NULL) AS irreparable_retirement_count,
               AVG(TIMESTAMPDIFF(HOUR, rc.inbound_at, rc.retired_at)) AS avg_calendar_service_hours,
               AVG(id.installation_duration_hours) AS avg_installation_duration_hours,
               AVG(fu.flight_usage_hours) AS avg_flight_usage_hours,
               AVG(CASE
                 WHEN rc.design_life_hours IS NULL OR rc.design_life_hours = 0 THEN NULL
                 ELSE fu.flight_usage_hours / rc.design_life_hours
               END) AS avg_design_life_usage_ratio
        FROM retired_components rc
        LEFT JOIN installation_duration id ON id.retirement_id = rc.retirement_id
        LEFT JOIN flight_usage fu ON fu.retirement_id = rc.retirement_id
        GROUP BY rc.model_code, rc.reason
        ORDER BY rc.model_code, rc.reason
        """,
        {"as_of_time": as_of_time},
    )


def operator_responsibility() -> list[dict[str, Any]]:
    return fetch_all(
        """
        WITH install_stats AS (
          SELECT installed_by AS operator_id, COUNT(*) AS install_count, MAX(installed_at) AS latest_event_time
          FROM installation_record
          GROUP BY installed_by
        ),
        remove_stats AS (
          SELECT removed_by AS operator_id, COUNT(*) AS remove_count, MAX(removed_at) AS latest_event_time
          FROM installation_record
          WHERE removed_by IS NOT NULL
          GROUP BY removed_by
        ),
        maintenance_stats AS (
          SELECT responsible_by AS operator_id, COUNT(*) AS maintenance_work_order_count, MAX(created_at) AS latest_event_time
          FROM maintenance_record
          GROUP BY responsible_by
        ),
        release_stats AS (
          SELECT released_by AS operator_id, COUNT(*) AS release_count, MAX(released_at) AS latest_event_time
          FROM maintenance_release_record
          GROUP BY released_by
        ),
        retirement_stats AS (
          SELECT approved_by AS operator_id, COUNT(*) AS retirement_approval_count, MAX(retired_at) AS latest_event_time
          FROM retirement_record
          GROUP BY approved_by
        )
        SELECT ou.operator_no, ou.name, ou.role, ou.is_active,
               COALESCE(ins.install_count, 0) AS install_count,
               COALESCE(rem.remove_count, 0) AS remove_count,
               COALESCE(ms.maintenance_work_order_count, 0) AS maintenance_work_order_responsibility_count,
               COALESCE(rel.release_count, 0) AS release_count,
               COALESCE(rs.retirement_approval_count, 0) AS retirement_approval_count,
               COALESCE(ins.install_count, 0) + COALESCE(rem.remove_count, 0)
                 + COALESCE(ms.maintenance_work_order_count, 0)
                 + COALESCE(rel.release_count, 0)
                 + COALESCE(rs.retirement_approval_count, 0) AS total_responsibility_count,
               NULLIF(GREATEST(
                 COALESCE(ins.latest_event_time, '1000-01-01'),
                 COALESCE(rem.latest_event_time, '1000-01-01'),
                 COALESCE(ms.latest_event_time, '1000-01-01'),
                 COALESCE(rel.latest_event_time, '1000-01-01'),
                 COALESCE(rs.latest_event_time, '1000-01-01')
               ), '1000-01-01') AS latest_responsibility_time
        FROM operator_user ou
        LEFT JOIN install_stats ins ON ins.operator_id = ou.operator_id
        LEFT JOIN remove_stats rem ON rem.operator_id = ou.operator_id
        LEFT JOIN maintenance_stats ms ON ms.operator_id = ou.operator_id
        LEFT JOIN release_stats rel ON rel.operator_id = ou.operator_id
        LEFT JOIN retirement_stats rs ON rs.operator_id = ou.operator_id
        ORDER BY total_responsibility_count DESC, ou.operator_no
        """
    )
