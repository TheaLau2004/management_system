from __future__ import annotations

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.router import api_router
from app.core.config import get_settings
from app.core.exceptions import install_exception_handlers, ok
from app.core.logging import configure_logging, request_logging_middleware


configure_logging()
settings = get_settings()

app = FastAPI(
    title="航空部件生命周期与维修管理系统 API",
    version=settings.app_version,
    description="Phase 7 FastAPI backend for the aviation component lifecycle and maintenance database project.",
)

if settings.cors_origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=list(settings.cors_origins),
        allow_credentials=False,
        allow_methods=["*"],
        allow_headers=["*"],
    )

app.middleware("http")(request_logging_middleware)
install_exception_handlers(app)
app.include_router(api_router)


@app.get("/")
def root() -> dict:
    return ok(
        {
            "project": "航空部件生命周期与维修管理系统",
            "api_version": settings.app_version,
            "docs": "/docs",
            "health": "/api/v1/health",
        }
    )


@app.get("/health")
def root_health() -> dict:
    from app.api.routes.health import health

    return health()

