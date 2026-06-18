from __future__ import annotations

from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, Field, model_validator


NonEmptyStr = Annotated[str, Field(min_length=1, max_length=255)]
BusinessCode = Annotated[str, Field(min_length=1, max_length=64)]


class PageParams(BaseModel):
    page: int = Field(default=1, ge=1)
    page_size: int = Field(default=20, ge=1, le=100)

    @property
    def offset(self) -> int:
        return (self.page - 1) * self.page_size


class TimeRangeParams(BaseModel):
    flight_start: datetime | None = None
    flight_end: datetime | None = None

    @model_validator(mode="after")
    def validate_pair(self) -> "TimeRangeParams":
        if (self.flight_start is None) != (self.flight_end is None):
            raise ValueError("flight_start and flight_end must be provided together")
        if self.flight_start is not None and self.flight_end is not None:
            if self.flight_start >= self.flight_end:
                raise ValueError("flight_start must be earlier than flight_end")
        return self


ComponentStatus = Literal[
    "available",
    "installed",
    "maintenance_pending",
    "under_maintenance",
    "retired",
]

MaintenanceStatus = Literal["open", "in_progress", "completed", "cancelled"]
MaintenanceType = Literal["scheduled", "corrective", "inspection", "overhaul", "rework"]
MaintenanceResult = Literal["repaired", "needs_rework", "irreparable"]
