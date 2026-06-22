from __future__ import annotations

from fastapi import APIRouter

from app.core.exceptions import ok
from app.repositories import operation_repository as repo
from app.schemas.responses import OperationResultResponse
from app.schemas.operations import (
    CancelMaintenanceRequest,
    CompleteMaintenanceRequest,
    CreateMaintenanceRequest,
    InstallRequest,
    ReleaseMaintenanceRequest,
    RemoveRequest,
    ReplaceRequest,
    RetireRequest,
    StartMaintenanceRequest,
)


router = APIRouter()


@router.post("/install", response_model=OperationResultResponse)
def install(payload: InstallRequest) -> dict:
    return ok(repo.call_install(**payload.model_dump()), meta={"procedure": "sp_install_component"})


@router.post("/remove", response_model=OperationResultResponse)
def remove(payload: RemoveRequest) -> dict:
    return ok(repo.call_remove(**payload.model_dump()), meta={"procedure": "sp_remove_component"})


@router.post("/replace", response_model=OperationResultResponse)
def replace(payload: ReplaceRequest) -> dict:
    return ok(repo.call_replace(**payload.model_dump()), meta={"procedure": "sp_replace_component"})


@router.post("/maintenance/create", response_model=OperationResultResponse)
def create_maintenance(payload: CreateMaintenanceRequest) -> dict:
    return ok(repo.call_create_maintenance(**payload.model_dump()), meta={"procedure": "sp_create_maintenance_order"})


@router.post("/maintenance/start", response_model=OperationResultResponse)
def start_maintenance(payload: StartMaintenanceRequest) -> dict:
    return ok(repo.call_start_maintenance(**payload.model_dump()), meta={"procedure": "sp_start_maintenance"})


@router.post("/maintenance/complete", response_model=OperationResultResponse)
def complete_maintenance(payload: CompleteMaintenanceRequest) -> dict:
    procedure = "sp_complete_irreparable_and_retire" if payload.result == "irreparable" else "sp_complete_maintenance"
    return ok(repo.call_complete_maintenance(**payload.model_dump()), meta={"procedure": procedure})


@router.post("/maintenance/cancel", response_model=OperationResultResponse)
def cancel_maintenance(payload: CancelMaintenanceRequest) -> dict:
    return ok(
        repo.call_cancel_maintenance(**payload.model_dump()),
        message="维修工单已取消，部件仍处于待维修状态",
        meta={"procedure": "sp_cancel_maintenance"},
    )


@router.post("/maintenance/release", response_model=OperationResultResponse)
def release_maintenance(payload: ReleaseMaintenanceRequest) -> dict:
    return ok(repo.call_release_pending(**payload.model_dump()), meta={"procedure": "sp_release_maintenance_pending"})


@router.post("/retire", response_model=OperationResultResponse)
def retire(payload: RetireRequest) -> dict:
    return ok(repo.call_retire(**payload.model_dump()), meta={"procedure": "sp_retire_component"})
