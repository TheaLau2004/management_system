from __future__ import annotations

from datetime import datetime
from typing import Any

from sqlalchemy import text
from sqlalchemy.engine import Connection

from app.core.database import connection_scope
from app.core.exceptions import ConflictError, NotFoundError


def _fetch_one(conn: Connection, sql: str, params: dict[str, Any]) -> dict[str, Any] | None:
    row = conn.execute(text(sql), params).mappings().first()
    return dict(row) if row else None


def resolve_component_id(conn: Connection, component_no: str) -> int:
    row = _fetch_one(conn, "SELECT component_id FROM component WHERE component_no = :value", {"value": component_no})
    if not row:
        raise NotFoundError("Component not found", "COMPONENT_NOT_FOUND")
    return int(row["component_id"])


def resolve_aircraft_id(conn: Connection, aircraft_no: str) -> int:
    row = _fetch_one(conn, "SELECT aircraft_id FROM aircraft WHERE aircraft_no = :value", {"value": aircraft_no})
    if not row:
        raise NotFoundError("Aircraft not found", "AIRCRAFT_NOT_FOUND")
    return int(row["aircraft_id"])


def resolve_operator_id(conn: Connection, operator_no: str) -> int:
    row = _fetch_one(conn, "SELECT operator_id FROM operator_user WHERE operator_no = :value", {"value": operator_no})
    if not row:
        raise NotFoundError("Operator not found", "OPERATOR_NOT_FOUND")
    return int(row["operator_id"])


def resolve_active_installation_id(conn: Connection, component_no: str) -> int:
    row = _fetch_one(
        conn,
        """
        SELECT ir.installation_id
        FROM component c
        JOIN installation_record ir ON ir.component_id = c.component_id
        WHERE c.component_no = :component_no
          AND ir.removed_at IS NULL
        """,
        {"component_no": component_no},
    )
    if not row:
        raise NotFoundError("Active installation not found", "ACTIVE_INSTALLATION_NOT_FOUND")
    return int(row["installation_id"])


def resolve_maintenance_id(conn: Connection, component_no: str, status: str) -> int:
    row = _fetch_one(
        conn,
        """
        SELECT mr.maintenance_id
        FROM component c
        JOIN maintenance_record mr ON mr.component_id = c.component_id
        WHERE c.component_no = :component_no
          AND mr.status = :status
        ORDER BY mr.maintenance_id DESC
        LIMIT 1
        """,
        {"component_no": component_no, "status": status},
    )
    if not row:
        raise NotFoundError("Maintenance order not found", "MAINTENANCE_ORDER_NOT_FOUND")
    return int(row["maintenance_id"])


def _call_with_out(conn: Connection, call_sql: str, params: dict[str, Any], out_sql: str) -> dict[str, Any]:
    conn.execute(text(call_sql), params)
    row = conn.execute(text(out_sql)).mappings().first()
    return dict(row or {})


def call_install(component_no: str, aircraft_no: str, position_code: str, installed_at: datetime, install_reason: str, operator_no: str) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            result = _call_with_out(
                conn,
                "CALL sp_install_component(:component_id, :aircraft_id, :position_code, :installed_at, :install_reason, :operator_id, @out_installation_id)",
                {
                    "component_id": resolve_component_id(conn, component_no),
                    "aircraft_id": resolve_aircraft_id(conn, aircraft_no),
                    "position_code": position_code,
                    "installed_at": installed_at,
                    "install_reason": install_reason,
                    "operator_id": resolve_operator_id(conn, operator_no),
                },
                "SELECT @out_installation_id AS installation_id",
            )
            conn.commit()
            return result
        except Exception:
            conn.rollback()
            raise


def call_remove(component_no: str, removed_at: datetime, remove_reason: str, operator_no: str, next_status: str) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            installation_id = resolve_active_installation_id(conn, component_no)
            conn.execute(
                text("CALL sp_remove_component(:installation_id, :removed_at, :remove_reason, :operator_id, :next_status)"),
                {
                    "installation_id": installation_id,
                    "removed_at": removed_at,
                    "remove_reason": remove_reason,
                    "operator_id": resolve_operator_id(conn, operator_no),
                    "next_status": next_status,
                },
            )
            conn.commit()
            return {"installation_id": installation_id}
        except Exception:
            conn.rollback()
            raise


def call_replace(old_component_no: str, new_component_no: str, replaced_at: datetime, remove_reason: str, removed_by: str, old_next_status: str, new_install_reason: str, new_installed_by: str) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            result = _call_with_out(
                conn,
                "CALL sp_replace_component(:old_installation_id, :new_component_id, :replaced_at, :remove_reason, :removed_by, :old_next_status, :new_install_reason, :new_installed_by, @out_installation_id)",
                {
                    "old_installation_id": resolve_active_installation_id(conn, old_component_no),
                    "new_component_id": resolve_component_id(conn, new_component_no),
                    "replaced_at": replaced_at,
                    "remove_reason": remove_reason,
                    "removed_by": resolve_operator_id(conn, removed_by),
                    "old_next_status": old_next_status,
                    "new_install_reason": new_install_reason,
                    "new_installed_by": resolve_operator_id(conn, new_installed_by),
                },
                "SELECT @out_installation_id AS installation_id",
            )
            conn.commit()
            return result
        except Exception:
            conn.rollback()
            raise


def call_create_maintenance(component_no: str, maintenance_type: str, fault_description: str, created_at: datetime, sent_at: datetime, responsible_operator_no: str) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            result = _call_with_out(
                conn,
                "CALL sp_create_maintenance_order(:component_id, :maintenance_type, :fault_description, :created_at, :sent_at, :operator_id, @out_maintenance_id)",
                {
                    "component_id": resolve_component_id(conn, component_no),
                    "maintenance_type": maintenance_type,
                    "fault_description": fault_description,
                    "created_at": created_at,
                    "sent_at": sent_at,
                    "operator_id": resolve_operator_id(conn, responsible_operator_no),
                },
                "SELECT @out_maintenance_id AS maintenance_id",
            )
            conn.commit()
            return result
        except Exception:
            conn.rollback()
            raise


def call_start_maintenance(component_no: str, started_at: datetime, operator_no: str) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            maintenance_id = resolve_maintenance_id(conn, component_no, "open")
            conn.execute(
                text("CALL sp_start_maintenance(:maintenance_id, :started_at, :operator_id)"),
                {"maintenance_id": maintenance_id, "started_at": started_at, "operator_id": resolve_operator_id(conn, operator_no)},
            )
            conn.commit()
            return {"maintenance_id": maintenance_id}
        except Exception:
            conn.rollback()
            raise


def call_complete_maintenance(component_no: str, completed_at: datetime, operator_no: str, result: str, retirement_reason: str | None, retired_at: datetime | None, remark: str | None) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            maintenance_id = resolve_maintenance_id(conn, component_no, "in_progress")
            operator_id = resolve_operator_id(conn, operator_no)
            if result == "irreparable":
                output = _call_with_out(
                    conn,
                    "CALL sp_complete_irreparable_and_retire(:maintenance_id, :completed_at, :retired_at, :reason, :operator_id, :remark, @out_retirement_id)",
                    {
                        "maintenance_id": maintenance_id,
                        "completed_at": completed_at,
                        "retired_at": retired_at or completed_at,
                        "reason": retirement_reason or "irreparable maintenance result",
                        "operator_id": operator_id,
                        "remark": remark,
                    },
                    "SELECT @out_retirement_id AS retirement_id",
                )
                conn.commit()
                return output | {"maintenance_id": maintenance_id}
            conn.execute(
                text("CALL sp_complete_maintenance(:maintenance_id, :completed_at, :operator_id, :result)"),
                {"maintenance_id": maintenance_id, "completed_at": completed_at, "operator_id": operator_id, "result": result},
            )
            conn.commit()
            return {"maintenance_id": maintenance_id}
        except Exception:
            conn.rollback()
            raise


def call_cancel_maintenance(component_no: str, cancel_reason: str, operator_no: str) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            order = _fetch_one(
                conn,
                """
                SELECT mr.maintenance_id, mr.status
                FROM component c
                JOIN maintenance_record mr ON mr.component_id = c.component_id
                WHERE c.component_no = :component_no
                ORDER BY mr.maintenance_id DESC
                LIMIT 1
                """,
                {"component_no": component_no},
            )
            if not order:
                raise NotFoundError("Maintenance order not found", "MAINTENANCE_ORDER_NOT_FOUND")
            if order["status"] != "open":
                raise ConflictError("Only open maintenance orders can be cancelled")
            maintenance_id = int(order["maintenance_id"])
            conn.execute(
                text("CALL sp_cancel_maintenance(:maintenance_id, :reason, :operator_id)"),
                {"maintenance_id": maintenance_id, "reason": cancel_reason, "operator_id": resolve_operator_id(conn, operator_no)},
            )
            result = _fetch_one(
                conn,
                """
                SELECT mr.status AS new_status, c.current_status AS component_status
                FROM maintenance_record mr
                JOIN component c ON c.component_id = mr.component_id
                WHERE mr.maintenance_id = :maintenance_id
                """,
                {"maintenance_id": maintenance_id},
            )
            conn.commit()
            return {
                "maintenance_id": maintenance_id,
                "component_no": component_no,
                "old_status": "open",
                "new_status": result["new_status"] if result else "cancelled",
                "component_status": result["component_status"] if result else "maintenance_pending",
            }
        except Exception:
            conn.rollback()
            raise


def call_release_pending(component_no: str, released_at: datetime, release_reason: str, check_conclusion: str, operator_no: str, remark: str | None) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            result = _call_with_out(
                conn,
                "CALL sp_release_maintenance_pending(:component_id, :released_at, :release_reason, :check_conclusion, :operator_id, :remark, @out_release_id)",
                {
                    "component_id": resolve_component_id(conn, component_no),
                    "released_at": released_at,
                    "release_reason": release_reason,
                    "check_conclusion": check_conclusion,
                    "operator_id": resolve_operator_id(conn, operator_no),
                    "remark": remark,
                },
                "SELECT @out_release_id AS release_id",
            )
            conn.commit()
            return result
        except Exception:
            conn.rollback()
            raise


def call_retire(component_no: str, retired_at: datetime, reason: str, operator_no: str, open_cancel_reason: str | None, remark: str | None) -> dict[str, Any]:
    with connection_scope() as conn:
        try:
            result = _call_with_out(
                conn,
                "CALL sp_retire_component(:component_id, :retired_at, :reason, :operator_id, :open_cancel_reason, :remark, @out_retirement_id)",
                {
                    "component_id": resolve_component_id(conn, component_no),
                    "retired_at": retired_at,
                    "reason": reason,
                    "operator_id": resolve_operator_id(conn, operator_no),
                    "open_cancel_reason": open_cancel_reason,
                    "remark": remark,
                },
                "SELECT @out_retirement_id AS retirement_id",
            )
            conn.commit()
            return result
        except Exception:
            conn.rollback()
            raise
