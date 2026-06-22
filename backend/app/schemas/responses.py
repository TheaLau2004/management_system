from __future__ import annotations

from datetime import date, datetime
from typing import Any

from pydantic import BaseModel, ConfigDict


class FlexibleModel(BaseModel):
    model_config = ConfigDict(extra="allow")


class PaginatedMeta(FlexibleModel):
    page: int
    page_size: int
    total: int


class SuccessResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: Any = None
    meta: dict[str, Any] = {}


class ErrorResponse(FlexibleModel):
    success: bool = False
    message: str
    error_code: str
    details: Any = None


class AircraftResponse(FlexibleModel):
    aircraft_no: str
    aircraft_model: str
    service_status: str
    created_at: datetime | None = None


class AircraftListResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: list[AircraftResponse]
    meta: PaginatedMeta


class AircraftAssemblyItem(FlexibleModel):
    position_code: str
    installed_at: datetime
    current_installation_hours: int | None = None
    component_no: str
    current_status: str
    model_code: str
    model_name: str
    category: str
    design_life_hours: float | None = None
    current_installation_flight_hours: float | None = None
    lifetime_flight_hours: float | None = None
    life_usage_ratio: float | None = None


class AircraftAssemblyData(FlexibleModel):
    aircraft: AircraftResponse
    assembly: list[AircraftAssemblyItem]


class AircraftAssemblyResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: AircraftAssemblyData
    meta: dict[str, Any] = {}


class ComponentBasicResponse(FlexibleModel):
    component_no: str
    model_code: str
    model_name: str
    category: str
    batch_no: str
    manufacture_date: date | None = None
    inbound_at: datetime
    current_status: str | None = None
    database_current_status: str | None = None
    current_aircraft_no: str | None = None
    current_position_code: str | None = None
    is_retired: bool | int | None = None


class ComponentListResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: list[ComponentBasicResponse]
    meta: PaginatedMeta


class ComponentDetailResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: ComponentBasicResponse
    meta: dict[str, Any] = {}


class LocationAsOf(FlexibleModel):
    aircraft_no: str
    position_code: str
    installed_at: datetime | None = None
    removed_at: datetime | None = None


class LifecycleEvent(FlexibleModel):
    event_time: datetime
    event_order: int
    event_type: str
    detail: Any = None


class MaintenanceOrderSnapshot(FlexibleModel):
    maintenance_id: int
    maintenance_type: str
    fault_description: str
    database_current_status: str
    result: str | None = None
    created_at: datetime
    sent_at: datetime
    started_at: datetime | None = None
    completed_at: datetime | None = None
    cancel_reason: str | None = None


class LifecycleUsageSummary(FlexibleModel):
    component_no: str | None = None
    installation_count: int
    closed_installation_hours: int
    active_installation_hours: int
    total_installation_hours: int
    flight_count: int
    flight_hours: float


class RetirementSnapshot(FlexibleModel):
    retirement_id: int
    retired_at: datetime
    reason: str
    remark: str | None = None
    source_maintenance_id: int | None = None


class ComponentLifecycleData(FlexibleModel):
    component: ComponentBasicResponse
    location_as_of: LocationAsOf | None = None
    current_location: LocationAsOf | None = None
    usage_summary: LifecycleUsageSummary
    maintenance_orders: list[MaintenanceOrderSnapshot]
    events: list[LifecycleEvent]
    retirement: RetirementSnapshot | None = None


class ComponentLifecycleResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: ComponentLifecycleData
    meta: dict[str, Any] = {}


class TimelineRangeComponent(FlexibleModel):
    component_no: str
    model_code: str
    model_name: str
    batch_no: str


class TimelineRangeBounds(FlexibleModel):
    start_time: datetime
    end_time: datetime


class TimelineRangeSnapshot(FlexibleModel):
    as_of_time: datetime
    status: str
    aircraft_no: str | None = None
    position_code: str | None = None
    installation_id: int | None = None
    installed_at: datetime | None = None
    removed_at: datetime | None = None
    maintenance_status: str | None = None
    retired: bool = False
    status_source: str
    status_is_estimated: bool = False


class TimelineRangeSummary(FlexibleModel):
    event_count: int
    flight_count: int
    flight_hours: float
    maintenance_count: int
    install_count: int
    remove_count: int
    release_count: int
    retired: bool


class TimelineRangeEvent(FlexibleModel):
    event_time: datetime
    event_order: int
    event_type: str
    title: str
    description: str | None = None
    aircraft_no: str | None = None
    position_code: str | None = None
    related_no: str | None = None
    operator_name: str | None = None
    duration_hours: float | None = None


class ComponentTimelineRangeData(FlexibleModel):
    component: TimelineRangeComponent
    range: TimelineRangeBounds
    start_snapshot: TimelineRangeSnapshot
    end_snapshot: TimelineRangeSnapshot
    summary: TimelineRangeSummary
    events: list[TimelineRangeEvent]


class ComponentTimelineRangeResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: ComponentTimelineRangeData
    meta: dict[str, Any] = {}


class MaintenanceBacklogItem(FlexibleModel):
    component_no: str
    backlog_type: str
    waiting_since: datetime | None = None
    waiting_hours: int | None = None
    risk_category: str
    waiting_since_is_estimate: bool


class MaintenanceBacklogResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: list[MaintenanceBacklogItem]
    meta: dict[str, Any] = {}


class ModelMaintenanceStatsItem(FlexibleModel):
    model_code: str
    model_name: str
    category: str
    component_count: int
    maintained_component_count: int
    work_order_count: int
    completed_count: int
    cancelled_count: int
    repaired_count: int
    needs_rework_count: int
    irreparable_count: int
    avg_repair_duration_hours: float | None = None
    max_repair_duration_hours: int | None = None
    needs_rework_ratio: float | None = None
    irreparable_ratio: float | None = None
    ratio_denominator: int | None = None


class ModelMaintenanceStatsResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: list[ModelMaintenanceStatsItem]
    meta: dict[str, Any] = {}


class OperationResult(FlexibleModel):
    installation_id: int | None = None
    maintenance_id: int | None = None
    retirement_id: int | None = None
    release_id: int | None = None
    component_no: str | None = None
    old_status: str | None = None
    new_status: str | None = None
    component_status: str | None = None


class OperationResultResponse(FlexibleModel):
    success: bool = True
    message: str = "ok"
    data: OperationResult
    meta: dict[str, Any] = {}
