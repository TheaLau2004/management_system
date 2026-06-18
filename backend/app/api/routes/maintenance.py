from __future__ import annotations

from datetime import datetime

from fastapi import APIRouter, Query

from app.core.config import resolve_as_of_time
from app.core.exceptions import ApiError, ok
from app.repositories import read_repository as repo
from app.schemas.common import MaintenanceResult, MaintenanceStatus, MaintenanceType
from app.schemas.responses import MaintenanceBacklogResponse, SuccessResponse


router = APIRouter()


@router.get("/orders", response_model=SuccessResponse)
def orders(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    component_no: str | None = None,
    status: MaintenanceStatus | None = None,
    result: MaintenanceResult | None = None,
    maintenance_type: MaintenanceType | None = None,
    responsible_operator_no: str | None = None,
    created_from: datetime | None = None,
    created_to: datetime | None = None,
) -> dict:
    if created_from is not None and created_to is not None and created_from > created_to:
        raise ApiError("created_from cannot be later than created_to", "INVALID_TIME_RANGE")
    result_set = repo.maintenance_orders(
        page, page_size, component_no, status, result, maintenance_type,
        responsible_operator_no, created_from, created_to,
    )
    return ok(result_set["rows"], meta={"page": page, "page_size": page_size, "total": result_set["total"]})


@router.get("/backlog", response_model=MaintenanceBacklogResponse)
def backlog(
    as_of_time: datetime | None = None,
    warning_threshold_hours: int = Query(72, gt=0),
    overdue_threshold_hours: int = Query(168, gt=0),
) -> dict:
    if overdue_threshold_hours <= warning_threshold_hours:
        raise ApiError(
            "overdue_threshold_hours must be greater than warning_threshold_hours",
            "INVALID_THRESHOLD",
        )
    effective_as_of = resolve_as_of_time(as_of_time)
    return ok(
        repo.maintenance_backlog(effective_as_of, warning_threshold_hours, overdue_threshold_hours),
        meta={
            "as_of_time": effective_as_of.isoformat(),
            "warning_threshold_hours": warning_threshold_hours,
            "overdue_threshold_hours": overdue_threshold_hours,
            "threshold_source": "request_or_demo_default",
            "industry_standard": False,
            "q_mapping": "Q08",
        },
    )
