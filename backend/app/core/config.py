from __future__ import annotations

import os
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Mapping

from sqlalchemy import URL


PROJECT_ROOT = Path(__file__).resolve().parents[3]
BACKEND_ROOT = PROJECT_ROOT / "backend"


def _read_env_file(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.exists():
        return values
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def _merged_env() -> dict[str, str]:
    # Priority: process environment > backend/.env > project-root .env.
    merged = _read_env_file(PROJECT_ROOT / ".env")
    merged.update(_read_env_file(BACKEND_ROOT / ".env"))
    merged.update(os.environ)
    return merged


@dataclass(frozen=True)
class Settings:
    app_name: str
    app_version: str
    app_env: str
    app_host: str
    app_port: int
    app_debug: bool
    db_host: str
    db_port: int
    db_name: str
    db_user: str
    db_password: str
    db_charset: str
    cors_origins: tuple[str, ...]
    default_as_of_time: datetime | None

    @property
    def safe_database_url(self) -> str:
        url = URL.create(
            drivername="mysql+pymysql",
            username=self.db_user,
            password="***" if self.db_password else None,
            host=self.db_host,
            port=self.db_port,
            database=self.db_name,
            query={"charset": self.db_charset},
        )
        return str(url)

    @property
    def sqlalchemy_url(self) -> URL:
        return URL.create(
            drivername="mysql+pymysql",
            username=self.db_user,
            password=self.db_password,
            host=self.db_host,
            port=self.db_port,
            database=self.db_name,
            query={"charset": self.db_charset},
        )


def get_settings() -> Settings:
    env = _merged_env()
    cors_raw = env.get(
        "CORS_ORIGINS",
        "http://localhost:5173,http://127.0.0.1:5173",
    )
    origins = tuple(item.strip() for item in cors_raw.split(",") if item.strip())
    default_as_of_raw = env.get("DEFAULT_AS_OF_TIME", "").strip()
    default_as_of_time = datetime.fromisoformat(default_as_of_raw) if default_as_of_raw else None
    return Settings(
        app_name=env.get("APP_NAME", "Aviation Component Lifecycle API"),
        app_version=env.get("APP_VERSION", "0.7.0"),
        app_env=env.get("APP_ENV", "development"),
        app_host=env.get("APP_HOST", "127.0.0.1"),
        app_port=int(env.get("APP_PORT", "8000")),
        app_debug=env.get("APP_DEBUG", "false").lower() in {"1", "true", "yes"},
        db_host=env.get("DB_HOST", "127.0.0.1"),
        db_port=int(env.get("DB_PORT", "3306")),
        db_name=env.get("DB_NAME", "aviation_maintenance"),
        db_user=env.get("DB_USER", "root"),
        db_password=env.get("DB_PASSWORD", ""),
        db_charset=env.get("DB_CHARSET", "utf8mb4"),
        cors_origins=origins,
        default_as_of_time=default_as_of_time,
    )


def resolve_as_of_time(request_value: datetime | None, settings: Settings | None = None) -> datetime:
    if request_value is not None:
        return request_value
    effective_settings = settings or get_settings()
    if effective_settings.default_as_of_time is not None:
        return effective_settings.default_as_of_time
    return datetime.now()
