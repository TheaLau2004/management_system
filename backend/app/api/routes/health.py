from __future__ import annotations

from fastapi import APIRouter

from app.core.config import get_settings
from app.core.database import fetch_one
from app.core.exceptions import ok


router = APIRouter()


@router.get("/health")
def health() -> dict:
    settings = get_settings()
    row = fetch_one("SELECT DATABASE() AS database_name")
    return {
        "status": "healthy",
        "database": "connected",
        "database_name": row["database_name"] if row else settings.db_name,
        "version": settings.app_version,
    }


@router.get("/info")
def info() -> dict:
    settings = get_settings()
    return ok(
        {
            "project": "航空部件生命周期与维修管理系统",
            "api_version": settings.app_version,
            "environment": settings.app_env,
            "modules": [
                "aircraft",
                "components",
                "lifecycle",
                "maintenance",
                "analytics",
                "operations",
            ],
        }
    )

