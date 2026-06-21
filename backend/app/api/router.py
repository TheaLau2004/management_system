from __future__ import annotations

from fastapi import APIRouter

from app.api.routes import aircraft, analytics, components, flights, health, maintenance, operations


api_router = APIRouter(prefix="/api/v1")
api_router.include_router(health.router, tags=["health"])
api_router.include_router(aircraft.router, prefix="/aircraft", tags=["aircraft"])
api_router.include_router(components.router, prefix="/components", tags=["components"])
api_router.include_router(maintenance.router, prefix="/maintenance", tags=["maintenance"])
api_router.include_router(analytics.router, prefix="/analytics", tags=["analytics"])
api_router.include_router(operations.router, prefix="/operations", tags=["operations"])
api_router.include_router(flights.router, prefix="/flights", tags=["flights"])
