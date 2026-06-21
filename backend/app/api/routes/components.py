from __future__ import annotations

from datetime import datetime

from fastapi import APIRouter, Query

from app.core.config import resolve_as_of_time
from app.core.exceptions import ok
from app.repositories import component_repository as component_repo
from app.repositories import read_repository as repo
from app.schemas.components import ComponentCreateRequest
from app.schemas.common import ComponentStatus
from app.schemas.responses import ComponentDetailResponse, ComponentLifecycleResponse, ComponentListResponse


router = APIRouter()


@router.post("", response_model=ComponentDetailResponse)
def create_component(payload: ComponentCreateRequest) -> dict:
    return ok(
        component_repo.create_component(**payload.model_dump()),
        message="Component created successfully",
    )


@router.get("", response_model=ComponentListResponse)
def list_components(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    component_no: str | None = None,
    model_code: str | None = None,
    current_status: ComponentStatus | None = None,
    batch_no: str | None = None,
) -> dict:
    result = repo.list_components(page, page_size, component_no, model_code, current_status, batch_no)
    return ok(result["rows"], meta={"page": page, "page_size": page_size, "total": result["total"]})


@router.get("/{component_no}", response_model=ComponentDetailResponse)
def get_component(component_no: str) -> dict:
    return ok(repo.get_component(component_no))


@router.get("/{component_no}/lifecycle", response_model=ComponentLifecycleResponse)
def lifecycle(
    component_no: str,
    as_of_time: datetime | None = None,
    flight_start: datetime | None = None,
    flight_end: datetime | None = None,
) -> dict:
    if (flight_start is None) != (flight_end is None):
        from app.core.exceptions import ApiError

        raise ApiError("flight_start and flight_end must be provided together", "INVALID_TIME_RANGE")
    if flight_start is not None and flight_end is not None and flight_start >= flight_end:
        from app.core.exceptions import ApiError

        raise ApiError("flight_start must be earlier than flight_end", "INVALID_TIME_RANGE")
    effective_as_of = resolve_as_of_time(as_of_time)
    return ok(
        repo.lifecycle(component_no, effective_as_of, flight_start, flight_end),
        meta={
            "as_of_time": effective_as_of.isoformat(),
            "data_source": "database",
            "q_mapping": ["Q01", "Q03", "Q04", "Q09"],
        },
    )
