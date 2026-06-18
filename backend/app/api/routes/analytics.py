from __future__ import annotations

from datetime import datetime

from fastapi import APIRouter

from app.core.config import resolve_as_of_time
from app.core.exceptions import ok
from app.repositories import read_repository as repo
from app.schemas.responses import ModelMaintenanceStatsResponse, SuccessResponse


router = APIRouter()


@router.get("/maintenance/models", response_model=ModelMaintenanceStatsResponse)
def maintenance_models() -> dict:
    return ok(repo.model_maintenance_stats(), meta={"q_mapping": "Q05"})


@router.get("/maintenance/intervals", response_model=SuccessResponse)
def maintenance_intervals(model_code: str | None = None, component_no: str | None = None) -> dict:
    return ok(
        repo.maintenance_intervals(model_code, component_no),
        meta={
            "q_mapping": "Q06",
            "sample_rule": "first completed maintenance is not an interval sample",
        },
    )


@router.get("/replacements", response_model=SuccessResponse)
def replacements() -> dict:
    return ok(
        repo.replacements(),
        meta={
            "q_mapping": "Q07",
            "incoming_model_replacement_count": "作为新装入型号出现的更换次数，不表示故障率",
        },
    )


@router.get("/retirements", response_model=SuccessResponse)
def retirements(as_of_time: datetime | None = None) -> dict:
    effective_as_of = resolve_as_of_time(as_of_time)
    return ok(
        repo.retirement_analysis(effective_as_of),
        meta={
            "q_mapping": "Q09",
            "as_of_time": effective_as_of.isoformat(),
            "duration_fields": [
                "calendar_service_duration",
                "installation_duration",
                "flight_usage_duration",
            ],
        },
    )


@router.get("/operators", response_model=SuccessResponse)
def operators() -> dict:
    return ok(repo.operator_responsibility(), meta={"q_mapping": "Q10"})
