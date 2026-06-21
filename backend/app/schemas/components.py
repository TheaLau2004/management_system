from __future__ import annotations

from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.schemas.common import BusinessCode


InitialComponentStatus = Literal[
    "available",
    "maintenance_pending",
    "under_maintenance",
    "retired",
]


class ComponentCreateRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    component_no: BusinessCode
    model_code: BusinessCode
    batch_no: BusinessCode
    manufacture_date: date | None = None
    inbound_at: datetime = Field(default_factory=datetime.now)
    current_status: InitialComponentStatus = "available"

    @model_validator(mode="after")
    def manufacture_not_after_inbound(self) -> "ComponentCreateRequest":
        if self.manufacture_date is not None and self.manufacture_date > self.inbound_at.date():
            raise ValueError("manufacture_date cannot be later than inbound_at")
        return self
