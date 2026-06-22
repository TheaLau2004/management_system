from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text


PROJECT_ROOT = Path(__file__).resolve().parents[2]
TEST_DB = "aviation_maintenance_stage4_test"
FORBIDDEN_DATABASES = {"aviation_maintenance", "aviation_maintenance_perf"}


def rebuild_is_authorized() -> bool:
    return os.getenv("ALLOW_TEST_DB_REBUILD", "").lower() in {"1", "true", "yes"}


def assert_safe_test_database() -> None:
    if not rebuild_is_authorized():
        pytest.exit("Test database rebuild is not authorized; set ALLOW_TEST_DB_REBUILD=true")
    if TEST_DB in FORBIDDEN_DATABASES or not TEST_DB.endswith("_test"):
        pytest.exit(f"Unsafe test database name: {TEST_DB}")


def _run_mysql_script(relative_path: str) -> None:
    script = relative_path.replace("/", "\\")
    command = f"mysql --login-path=phase3_local {TEST_DB} < {script}"
    if relative_path.endswith("00_create_stage4_test_database.sql"):
        command = f"mysql --login-path=phase3_local < {script}"
    result = subprocess.run(
        ["cmd", "/c", command],
        cwd=PROJECT_ROOT,
        capture_output=True,
        text=True,
        timeout=120,
    )
    if result.returncode != 0:
        raise RuntimeError(
            f"MySQL script failed: {relative_path}\nSTDOUT:\n{result.stdout}\nSTDERR:\n{result.stderr}"
        )


@pytest.fixture(scope="session", autouse=True)
def prepare_database() -> None:
    assert_safe_test_database()
    os.environ["DB_NAME"] = TEST_DB
    os.environ["DEFAULT_AS_OF_TIME"] = "2026-08-01T00:00:00"
    scripts = [
        "database/phase4_test/00_create_stage4_test_database.sql",
        "database/phase4_test/01_stage3_schema_for_stage4_test.sql",
        "database/phase4_test/02_stage3_seed_for_stage4_test.sql",
        "database/07_phase4_precheck.sql",
        "database/08_phase4_schema_extensions.sql",
        "database/09_phase4_triggers.sql",
        "database/10_phase4_procedures.sql",
        "database/12_phase4_test_fixture.sql",
        "database/20_phase6_query_precheck.sql",
        "database/21_phase6_query_fixture.sql",
    ]
    for script in scripts:
        _run_mysql_script(script)


@pytest.fixture()
def client() -> TestClient:
    os.environ["DB_NAME"] = TEST_DB
    sys.path.insert(0, str(PROJECT_ROOT / "backend"))
    from app.core.database import dispose_engine

    dispose_engine()
    from app.main import app

    return TestClient(app)


@pytest.fixture()
def db_engine():
    os.environ["DB_NAME"] = TEST_DB
    sys.path.insert(0, str(PROJECT_ROOT / "backend"))
    from app.core.database import dispose_engine, get_engine

    dispose_engine()
    return get_engine()


@pytest.fixture()
def apitest_seed(db_engine) -> None:
    with db_engine.begin() as conn:
        conn.execute(
            text(
                """
                INSERT IGNORE INTO operator_user (operator_no, name, role, is_active)
                VALUES ('APITEST-OP', 'API Test Operator', 'tester', 1)
                """
            )
        )
        conn.execute(
            text(
                """
                INSERT IGNORE INTO operator_user (operator_no, name, role, is_active)
                VALUES ('APITEST-OP-NORESP', 'API Test No Responsibility', 'tester', 1)
                """
            )
        )
        conn.execute(
            text(
                """
                INSERT IGNORE INTO aircraft (aircraft_no, aircraft_model, service_status)
                VALUES ('APITEST-AC', 'API Test Aircraft', 'in_service')
                """
            )
        )
        conn.execute(
            text(
                """
                INSERT IGNORE INTO aircraft (aircraft_no, aircraft_model, service_status)
                VALUES ('APITEST-AC-RETIRED', 'API Test Retired Aircraft', 'retired')
                """
            )
        )
        conn.execute(
            text(
                """
                INSERT IGNORE INTO component_model (
                  model_code, model_name, category, design_life_hours,
                  maintenance_interval_hours, description
                )
                VALUES ('APITEST-MODEL', 'API Test Model', 'mechanical', 1000, 100, 'API test model')
                """
            )
        )
        conn.execute(
            text(
                """
                INSERT IGNORE INTO component_model (
                  model_code, model_name, category, design_life_hours,
                  maintenance_interval_hours, description
                )
                VALUES (
                  'APITEST-MODEL-OTHER', 'API Test Other Model', 'mechanical',
                  1200, 120, 'API test model used for replacement mismatch checks'
                )
                """
            )
        )
        component_numbers = [
            "APITEST-WRITE-INSTALL",
            "APITEST-WRITE-REPLACE-OLD",
            "APITEST-WRITE-REPLACE-NEW",
            "APITEST-WRITE-MAINT",
            "APITEST-WRITE-CANCEL",
            "APITEST-WRITE-RETIRE",
            "APITEST-IRREP-COMPONENT",
            "APITEST-CONFLICT-DUPLICATE",
            "APITEST-CONFLICT-POS-A",
            "APITEST-CONFLICT-POS-B",
            "APITEST-CONFLICT-RETIRED",
            "APITEST-REPLACE-MISMATCH-OLD",
            "APITEST-RETIRE-INSTALLED",
            "APITEST-RETIRE-REPEATED",
            "APITEST-RETIRE-UNDER-MAINT",
            "APITEST-FLIGHT-COMPONENT",
            "APITEST-CANCEL-INPROGRESS",
            "APITEST-CANCEL-COMPLETED",
            "APITEST-CANCEL-REPEATED",
            "APITEST-CANCEL-EMPTY",
        ]
        for component_no in component_numbers:
            conn.execute(
                text(
                    """
                    INSERT IGNORE INTO component (
                      component_no, model_id, batch_no, manufacture_date, inbound_at, current_status
                    )
                    SELECT :component_no, model_id, 'APITEST-BATCH', '2026-01-01',
                           '2026-01-02 00:00:00', 'available'
                    FROM component_model
                    WHERE model_code = 'APITEST-MODEL'
                    """
                ),
                {"component_no": component_no},
            )
        conn.execute(
            text(
                """
                INSERT IGNORE INTO component (
                  component_no, model_id, batch_no, manufacture_date, inbound_at, current_status
                )
                SELECT 'APITEST-REPLACE-MISMATCH-NEW', model_id, 'APITEST-BATCH',
                       '2026-01-01', '2026-01-02 00:00:00', 'available'
                FROM component_model
                WHERE model_code = 'APITEST-MODEL-OTHER'
                """
            )
        )
