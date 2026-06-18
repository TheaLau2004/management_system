from __future__ import annotations

from contextlib import contextmanager
from typing import Any, Iterator, Mapping, Sequence

from sqlalchemy import create_engine, text
from sqlalchemy.engine import Connection, Engine, RowMapping

from app.core.config import get_settings


_engine: Engine | None = None


def get_engine() -> Engine:
    global _engine
    if _engine is None:
        settings = get_settings()
        _engine = create_engine(
            settings.sqlalchemy_url,
            pool_pre_ping=True,
            pool_recycle=1800,
            future=True,
        )
    return _engine


def dispose_engine() -> None:
    global _engine
    if _engine is not None:
        _engine.dispose()
        _engine = None


@contextmanager
def connection_scope() -> Iterator[Connection]:
    conn = get_engine().connect()
    try:
        yield conn
    finally:
        conn.close()


def fetch_all(sql: str, params: Mapping[str, Any] | None = None) -> list[dict[str, Any]]:
    with connection_scope() as conn:
        rows = conn.execute(text(sql), params or {}).mappings().all()
        return [dict(row) for row in rows]


def fetch_one(sql: str, params: Mapping[str, Any] | None = None) -> dict[str, Any] | None:
    with connection_scope() as conn:
        row = conn.execute(text(sql), params or {}).mappings().first()
        return dict(row) if row else None


def execute_scalar(sql: str, params: Mapping[str, Any] | None = None) -> Any:
    with connection_scope() as conn:
        return conn.execute(text(sql), params or {}).scalar()


def execute_write_statements(
    statements: Sequence[tuple[str, Mapping[str, Any] | None]],
) -> list[RowMapping]:
    with connection_scope() as conn:
        try:
            result_rows: list[RowMapping] = []
            for sql, params in statements:
                result = conn.execute(text(sql), params or {})
                if result.returns_rows:
                    row = result.mappings().first()
                    if row:
                        result_rows.append(row)
            conn.commit()
            return result_rows
        except Exception:
            conn.rollback()
            raise
