from __future__ import annotations

from fastapi import APIRouter, Query

from app.core.exceptions import ok
from app.repositories import flight_repository as repo
from app.schemas.flights import FlightLogCreateRequest, FlightLogCreateResponse, FlightLogListResponse


router = APIRouter()


@router.get("", response_model=FlightLogListResponse)
def flight_logs(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    aircraft_no: str | None = None,
    mission_no: str | None = None,
) -> dict:
    result = repo.list_flight_logs(page, page_size, aircraft_no, mission_no)
    return ok(
        result["rows"],
        meta={"page": page, "page_size": page_size, "total": result["total"]},
    )


@router.post("", response_model=FlightLogCreateResponse)
def create_flight_log(payload: FlightLogCreateRequest) -> dict:
    return ok(
        repo.create_flight_log(**payload.model_dump()),
        message="Flight log created",
        meta={"procedure": "sp_create_flight_log"},
    )
