from __future__ import annotations


def test_health_uses_stage4_test_database(client):
    response = client.get("/api/v1/health")
    assert response.status_code == 200
    body = response.json()
    assert body["database"] == "connected"
    assert body["database_name"] == "aviation_maintenance_stage4_test"
    assert "password" not in str(body).lower()


def test_root_docs_and_openapi(client):
    assert client.get("/").status_code == 200
    assert client.get("/docs").status_code == 200
    openapi = client.get("/openapi.json")
    assert openapi.status_code == 200
    schema = openapi.json()
    assert "/api/v1/components/{component_no}/lifecycle" in schema["paths"]
    lifecycle_response = schema["paths"]["/api/v1/components/{component_no}/lifecycle"]["get"]["responses"]["200"]
    assert "$ref" in lifecycle_response["content"]["application/json"]["schema"]
    install_response = schema["paths"]["/api/v1/operations/install"]["post"]["responses"]["200"]
    assert "$ref" in install_response["content"]["application/json"]["schema"]


def test_database_url_escapes_special_password(monkeypatch):
    from app.core.config import Settings

    settings = Settings(
        app_name="x",
        app_version="x",
        app_env="test",
        app_host="127.0.0.1",
        app_port=8000,
        app_debug=False,
        db_host="127.0.0.1",
        db_port=3306,
        db_name="aviation_maintenance_stage4_test",
        db_user="root",
        db_password="p@:/#%",
        db_charset="utf8mb4",
        cors_origins=(),
        default_as_of_time=None,
    )
    assert "p@:/#%" not in str(settings.sqlalchemy_url)
    assert "p@:/#%" not in settings.safe_database_url
    assert "***" in settings.safe_database_url


def test_rebuild_requires_explicit_authorization(monkeypatch):
    from conftest import rebuild_is_authorized

    monkeypatch.delenv("ALLOW_TEST_DB_REBUILD", raising=False)
    assert rebuild_is_authorized() is False
    monkeypatch.setenv("ALLOW_TEST_DB_REBUILD", "true")
    assert rebuild_is_authorized() is True
