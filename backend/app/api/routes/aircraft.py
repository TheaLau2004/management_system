from __future__ import annotations

from datetime import datetime

from fastapi import APIRouter, Query

from app.core.config import resolve_as_of_time
from app.core.exceptions import ok
from app.repositories import read_repository as repo
from app.schemas.responses import AircraftAssemblyResponse, AircraftListResponse, SuccessResponse


router = APIRouter()


@router.get("", response_model=AircraftListResponse)
def list_aircraft(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    aircraft_no: str | None = None,
    aircraft_model: str | None = None,
    service_status: str | None = None,
) -> dict:
    result = repo.list_aircraft(page, page_size, aircraft_no, aircraft_model, service_status)
    return ok(result["rows"], meta={"page": page, "page_size": page_size, "total": result["total"]})


@router.get("/{aircraft_no}", response_model=SuccessResponse)
def get_aircraft(aircraft_no: str) -> dict:
    return ok(repo.get_aircraft(aircraft_no))


@router.get("/{aircraft_no}/assembly", response_model=AircraftAssemblyResponse)
def get_assembly(aircraft_no: str, as_of_time: datetime | None = None) -> dict:
    effective_as_of = resolve_as_of_time(as_of_time)
    return ok(
        repo.aircraft_assembly(aircraft_no, effective_as_of),
        meta={
            "as_of_time": effective_as_of.isoformat(),
            "data_source": "database",
            "q_mapping": "Q02",
        },
    )
