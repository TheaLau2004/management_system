from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal
import logging
from typing import Any

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pymysql.err import IntegrityError, OperationalError, ProgrammingError
from sqlalchemy.exc import DBAPIError, IntegrityError as SQLAlchemyIntegrityError
from starlette import status

logger = logging.getLogger("aviation_api")


class ApiError(Exception):
    def __init__(
        self,
        message: str,
        error_code: str,
        http_status: int = status.HTTP_400_BAD_REQUEST,
        details: Any = None,
    ) -> None:
        self.message = message
        self.error_code = error_code
        self.http_status = http_status
        self.details = details


class NotFoundError(ApiError):
    def __init__(self, message: str, error_code: str = "RESOURCE_NOT_FOUND") -> None:
        super().__init__(message, error_code, status.HTTP_404_NOT_FOUND)


class ConflictError(ApiError):
    def __init__(self, message: str, error_code: str = "DATABASE_BUSINESS_CONFLICT") -> None:
        super().__init__(message, error_code, status.HTTP_409_CONFLICT)


def _json_ready(value: Any) -> Any:
    if isinstance(value, list):
        return [_json_ready(item) for item in value]
    if isinstance(value, tuple):
        return [_json_ready(item) for item in value]
    if isinstance(value, dict):
        return {key: _json_ready(item) for key, item in value.items()}
    if isinstance(value, Decimal):
        return int(value) if value == value.to_integral_value() else float(value)
    if isinstance(value, datetime):
        return value.isoformat()
    if isinstance(value, date):
        return value.isoformat()
    return value


def ok(data: Any = None, message: str = "ok", meta: dict[str, Any] | None = None) -> dict[str, Any]:
    return {"success": True, "message": message, "data": _json_ready(data), "meta": _json_ready(meta or {})}


def error_response(
    message: str,
    error_code: str,
    http_status: int,
    details: Any = None,
) -> JSONResponse:
    return JSONResponse(
        status_code=http_status,
        content={
            "success": False,
            "message": message,
            "error_code": error_code,
            "details": details,
        },
    )


def _db_message(exc: BaseException) -> str:
    original = getattr(exc, "orig", exc)
    args = getattr(original, "args", ())
    if len(args) >= 2:
        return str(args[1])
    return "Database operation failed"


KNOWN_BUSINESS_MESSAGES: tuple[tuple[str, str, str, int], ...] = (
    ("aircraft not found for flight log", "Aircraft not found", "RESOURCE_NOT_FOUND", status.HTTP_404_NOT_FOUND),
    ("retired aircraft cannot create flight log", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("aircraft is not in service for flight log", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("flight time range is invalid", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("flight number already exists", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("flight number is required", "Mission number is required", "REQUEST_VALIDATION_FAILED", status.HTTP_422_UNPROCESSABLE_ENTITY),
    ("flight mission type is required", "Mission type is required", "REQUEST_VALIDATION_FAILED", status.HTTP_422_UNPROCESSABLE_ENTITY),
    ("flight history cannot be physically deleted", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("replacement requires same component model", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("normal retirement requires available or maintenance_pending component", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("active installation must be removed before retirement", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("retirement record already exists", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("in_progress maintenance must complete as irreparable before retirement", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("not found", "Requested database resource was not found", "RESOURCE_NOT_FOUND", status.HTTP_404_NOT_FOUND),
    ("already exists", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("already occupied", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("occupied", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("retired", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("state changed", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("not available", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("active maintenance", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("active installation", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
    ("no longer", "Database business rule rejected the operation", "DATABASE_BUSINESS_CONFLICT", status.HTTP_409_CONFLICT),
)


def map_database_error(exc: DBAPIError) -> ApiError:
    original = exc.orig
    raw_message = _db_message(exc)
    lower = raw_message.lower()
    error_code = "DATABASE_OPERATION_FAILED"
    http_status = status.HTTP_500_INTERNAL_SERVER_ERROR
    message = "Database operation failed"

    if isinstance(original, SQLAlchemyIntegrityError | IntegrityError):
        message = "Database integrity constraint failed"
        error_code = "DATABASE_CONSTRAINT_FAILED"
        http_status = status.HTTP_409_CONFLICT
    elif isinstance(original, ProgrammingError):
        message = "Database statement failed"
        error_code = "DATABASE_STATEMENT_FAILED"
        http_status = status.HTTP_500_INTERNAL_SERVER_ERROR
    elif isinstance(original, OperationalError):
        if "denied" in lower:
            message = "Database permission denied"
            error_code = "DATABASE_PERMISSION_DENIED"
            http_status = status.HTTP_500_INTERNAL_SERVER_ERROR
        else:
            for pattern, safe_message, safe_code, safe_status in KNOWN_BUSINESS_MESSAGES:
                if pattern in lower:
                    message = safe_message
                    error_code = safe_code
                    http_status = safe_status
                    break

    return ApiError(message, error_code, http_status)


def install_exception_handlers(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def handle_api_error(_: Request, exc: ApiError) -> JSONResponse:
        return error_response(exc.message, exc.error_code, exc.http_status, exc.details)

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(_: Request, exc: RequestValidationError) -> JSONResponse:
        return error_response(
            "Request validation failed",
            "REQUEST_VALIDATION_FAILED",
            status.HTTP_422_UNPROCESSABLE_ENTITY,
            exc.errors(),
        )

    @app.exception_handler(DBAPIError)
    async def handle_db_error(_: Request, exc: DBAPIError) -> JSONResponse:
        logger.exception("Database error while handling request")
        mapped = map_database_error(exc)
        return error_response(mapped.message, mapped.error_code, mapped.http_status)

    @app.exception_handler(Exception)
    async def handle_unexpected_error(_: Request, exc: Exception) -> JSONResponse:
        logger.error(
            "Unexpected error while handling request",
            exc_info=(type(exc), exc, exc.__traceback__),
        )
        return error_response(
            "Unexpected server error",
            "UNEXPECTED_ERROR",
            status.HTTP_500_INTERNAL_SERVER_ERROR,
        )
