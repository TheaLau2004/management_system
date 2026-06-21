from __future__ import annotations

from datetime import datetime
from typing import Any

from sqlalchemy import text
from sqlalchemy.engine import Connection

from app.core.database import connection_scope


def _affected_components(conn: Connection, flight_id: int) -> list[str]:
    rows = conn.execute(
        text(
            """
            SELECT c.component_no
            FROM flight_log fl
            JOIN installation_record ir
              ON ir.aircraft_id = fl.aircraft_id
             AND ir.installed_at <= fl.takeoff_time
             AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
            JOIN component c ON c.component_id = ir.component_id
            WHERE fl.flight_id = :flight_id
            ORDER BY c.component_no
            """
        ),
        {"flight_id": flight_id},
    ).scalars().all()
    return [str(component_no) for component_no in rows]


def _flight_row(conn: Connection, flight_id: int) -> dict[str, Any]:
    row = conn.execute(
        text(
            """
            SELECT fl.flight_id, a.aircraft_no, a.aircraft_model, a.service_status,
                   fl.mission_no, fl.mission_type, fl.takeoff_time, fl.landing_time,
                   TIMESTAMPDIFF(SECOND, fl.takeoff_time, fl.landing_time) / 3600.0 AS flight_hours,
                   fl.remark
            FROM flight_log fl
            JOIN aircraft a ON a.aircraft_id = fl.aircraft_id
            WHERE fl.flight_id = :flight_id
            """
        ),
        {"flight_id": flight_id},
    ).mappings().one()
    result = dict(row)
    result["affected_components"] = _affected_components(conn, flight_id)
    result["affected_component_count"] = len(result["affected_components"])
    return result


def create_flight_log(
    aircraft_no: str,
    mission_no: str,
    mission_type: str,
    takeoff_time: datetime,
    landing_time: datetime,
    remark: str | None,
) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            conn.execute(
                text(
                    """
                    CALL sp_create_flight_log(
                      :aircraft_no, :mission_no, :mission_type,
                      :takeoff_time, :landing_time, :remark, @out_flight_id
                    )
                    """
                ),
                {
                    "aircraft_no": aircraft_no,
                    "mission_no": mission_no,
                    "mission_type": mission_type,
                    "takeoff_time": takeoff_time,
                    "landing_time": landing_time,
                    "remark": remark,
                },
            )
            flight_id = conn.execute(text("SELECT @out_flight_id")).scalar_one()
            result = _flight_row(conn, int(flight_id))
            conn.commit()
            return result
        except Exception:
            conn.rollback()
            raise


def list_flight_logs(
    page: int,
    page_size: int,
    aircraft_no: str | None,
    mission_no: str | None,
) -> dict[str, Any]:
    filters: list[str] = []
    params: dict[str, Any] = {"limit": page_size, "offset": (page - 1) * page_size}
    if aircraft_no:
        filters.append("a.aircraft_no = :aircraft_no")
        params["aircraft_no"] = aircraft_no
    if mission_no:
        filters.append("fl.mission_no = :mission_no")
        params["mission_no"] = mission_no
    where = f"WHERE {' AND '.join(filters)}" if filters else ""

    with connection_scope() as conn:
        rows = conn.execute(
            text(
                f"""
                SELECT fl.flight_id, a.aircraft_no, a.aircraft_model, a.service_status,
                       fl.mission_no, fl.mission_type, fl.takeoff_time, fl.landing_time,
                       TIMESTAMPDIFF(SECOND, fl.takeoff_time, fl.landing_time) / 3600.0 AS flight_hours,
                       fl.remark,
                       (
                         SELECT COUNT(*)
                         FROM installation_record ir
                         WHERE ir.aircraft_id = fl.aircraft_id
                           AND ir.installed_at <= fl.takeoff_time
                           AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
                       ) AS affected_component_count
                FROM flight_log fl
                JOIN aircraft a ON a.aircraft_id = fl.aircraft_id
                {where}
                ORDER BY fl.takeoff_time DESC, fl.flight_id DESC
                LIMIT :limit OFFSET :offset
                """
            ),
            params,
        ).mappings().all()
        total = conn.execute(
            text(
                f"""
                SELECT COUNT(*)
                FROM flight_log fl
                JOIN aircraft a ON a.aircraft_id = fl.aircraft_id
                {where}
                """
            ),
            params,
        ).scalar_one()

        result_rows = []
        for row in rows:
            item = dict(row)
            item["affected_components"] = _affected_components(conn, int(item["flight_id"]))
            result_rows.append(item)
        return {"rows": result_rows, "total": int(total)}
