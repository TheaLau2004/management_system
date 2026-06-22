from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.schemas.common import BusinessCode, MaintenanceResult, MaintenanceType, NonEmptyStr


class InstallRequest(BaseModel):
    component_no: BusinessCode
    aircraft_no: BusinessCode
    position_code: NonEmptyStr = Field(max_length=64)
    installed_at: datetime
    install_reason: NonEmptyStr
    operator_no: BusinessCode


class RemoveRequest(BaseModel):
    component_no: BusinessCode
    removed_at: datetime
    remove_reason: NonEmptyStr
    operator_no: BusinessCode
    next_status: Literal["available", "maintenance_pending"]


class ReplaceRequest(BaseModel):
    old_component_no: BusinessCode
    new_component_no: BusinessCode
    replaced_at: datetime
    remove_reason: NonEmptyStr
    removed_by: BusinessCode
    old_next_status: Literal["available", "maintenance_pending"]
    new_install_reason: NonEmptyStr
    new_installed_by: BusinessCode

    @model_validator(mode="after")
    def different_components(self) -> "ReplaceRequest":
        if self.old_component_no == self.new_component_no:
            raise ValueError("old_component_no and new_component_no must differ")
        return self


class CreateMaintenanceRequest(BaseModel):
    component_no: BusinessCode
    maintenance_type: MaintenanceType
    fault_description: NonEmptyStr
    created_at: datetime
    sent_at: datetime
    responsible_operator_no: BusinessCode

    @model_validator(mode="after")
    def valid_times(self) -> "CreateMaintenanceRequest":
        if self.sent_at < self.created_at:
            raise ValueError("sent_at cannot be earlier than created_at")
        return self


class StartMaintenanceRequest(BaseModel):
    component_no: BusinessCode
    started_at: datetime
    operator_no: BusinessCode


class CompleteMaintenanceRequest(BaseModel):
    component_no: BusinessCode
    completed_at: datetime
    operator_no: BusinessCode
    result: MaintenanceResult
    retirement_reason: str | None = None
    retired_at: datetime | None = None
    remark: str | None = None

    @model_validator(mode="after")
    def irreparable_requires_reason(self) -> "CompleteMaintenanceRequest":
        if self.result == "irreparable" and not self.retirement_reason:
            raise ValueError("retirement_reason is required for irreparable result")
        if self.retired_at is not None and self.retired_at < self.completed_at:
            raise ValueError("retired_at cannot be earlier than completed_at")
        return self


class CancelMaintenanceRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    component_no: BusinessCode
    cancel_reason: NonEmptyStr
    operator_no: BusinessCode


class ReleaseMaintenanceRequest(BaseModel):
    component_no: BusinessCode
    released_at: datetime
    release_reason: NonEmptyStr
    check_conclusion: NonEmptyStr
    operator_no: BusinessCode
    remark: str | None = None


class RetireRequest(BaseModel):
    component_no: BusinessCode
    retired_at: datetime
    reason: NonEmptyStr
    operator_no: BusinessCode
    open_cancel_reason: str | None = None
    remark: str | None = None
