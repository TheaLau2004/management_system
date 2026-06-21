from __future__ import annotations

from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field

from app.schemas.common import BusinessCode, NonEmptyStr
from app.schemas.responses import FlexibleModel, PaginatedMeta


class FlightLogCreateRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    aircraft_no: BusinessCode
    mission_no: BusinessCode
    mission_type: NonEmptyStr = Field(max_length=64)
    takeoff_time: datetime
    landing_time: datetime
    remark: str | None = None


class FlightLogItem(FlexibleModel):
    flight_id: int
    aircraft_no: str
    aircraft_model: str
    service_status: str
    mission_no: str | None = None
    mission_type: str | None = None
    takeoff_time: datetime
    landing_time: datetime
    flight_hours: float
    remark: str | None = None
    affected_component_count: int
    affected_components: list[str] = Field(default_factory=list)


class FlightLogCreateResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: FlightLogItem
    meta: dict = Field(default_factory=dict)


class FlightLogListResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: list[FlightLogItem]
    meta: PaginatedMeta
