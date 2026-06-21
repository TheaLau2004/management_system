from __future__ import annotations

from datetime import date, datetime
from typing import Any

from sqlalchemy import text
from sqlalchemy.exc import IntegrityError as SQLAlchemyIntegrityError

from app.core.database import connection_scope
from app.core.exceptions import ApiError, ConflictError, NotFoundError


def _is_duplicate_component_no(exc: SQLAlchemyIntegrityError) -> bool:
    message = str(getattr(exc, "orig", exc)).lower()
    return "duplicate entry" in message and "uk_component_no" in message


def create_component(
    component_no: str,
    model_code: str,
    batch_no: str,
    manufacture_date: date | None,
    inbound_at: datetime,
    current_status: str,
) -> dict[str, Any]:
    if current_status != "available":
        raise ApiError(
            "New components must enter inventory with available status",
            "INVALID_INITIAL_STATUS",
        )

    with connection_scope() as conn:
        try:
            model = conn.execute(
                text("SELECT model_id FROM component_model WHERE model_code = :model_code"),
                {"model_code": model_code},
            ).mappings().first()
            if model is None:
                raise NotFoundError("Component model not found", "MODEL_NOT_FOUND")

            result = conn.execute(
                text(
                    """
                    INSERT INTO component (
                      component_no, model_id, batch_no, manufacture_date,
                      inbound_at, current_status
                    ) VALUES (
                      :component_no, :model_id, :batch_no, :manufacture_date,
                      :inbound_at, :current_status
                    )
                    """
                ),
                {
                    "component_no": component_no,
                    "model_id": model["model_id"],
                    "batch_no": batch_no,
                    "manufacture_date": manufacture_date,
                    "inbound_at": inbound_at,
                    "current_status": current_status,
                },
            )
            component_id = int(result.lastrowid)
            row = conn.execute(
                text(
                    """
                    SELECT c.component_no, cm.model_code, cm.model_name, cm.category,
                           c.batch_no, c.manufacture_date, c.inbound_at,
                           c.current_status, 0 AS is_retired
                    FROM component AS c
                    JOIN component_model AS cm ON cm.model_id = c.model_id
                    WHERE c.component_id = :component_id
                    """
                ),
                {"component_id": component_id},
            ).mappings().one()
            conn.commit()
            return dict(row)
        except SQLAlchemyIntegrityError as exc:
            conn.rollback()
            if _is_duplicate_component_no(exc):
                raise ConflictError(
                    "Component number already exists",
                    "DATABASE_BUSINESS_CONFLICT",
                ) from exc
            raise
        except Exception:
            conn.rollback()
            raise
