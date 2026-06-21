from __future__ import annotations

from sqlalchemy import text


def _create_flight(
    client,
    mission_no: str,
    aircraft_no: str = "APITEST-AC",
    takeoff_time: str = "2026-07-02T08:00:00",
    landing_time: str = "2026-07-02T10:30:00",
):
    return client.post(
        "/api/v1/flights",
        json={
            "aircraft_no": aircraft_no,
            "mission_no": mission_no,
            "mission_type": "training",
            "takeoff_time": takeoff_time,
            "landing_time": landing_time,
            "remark": f"API test flight {mission_no}",
        },
    )


def _flight_count(db_engine, mission_no: str) -> int:
    with db_engine.connect() as conn:
        return int(
            conn.execute(
                text("SELECT COUNT(*) FROM flight_log WHERE mission_no = :mission_no"),
                {"mission_no": mission_no},
            ).scalar_one()
        )


def test_create_flight_log_and_associate_installed_component(client, apitest_seed, db_engine):
    install = client.post(
        "/api/v1/operations/install",
        json={
            "component_no": "APITEST-FLIGHT-COMPONENT",
            "aircraft_no": "APITEST-AC",
            "position_code": "APITEST-FLIGHT-POS",
            "installed_at": "2026-07-01T08:00:00",
            "install_reason": "API test component installation before flight",
            "operator_no": "APITEST-OP",
        },
    )
    assert install.status_code == 200

    response = _create_flight(client, "APITEST-FLT-VALID")
    assert response.status_code == 200
    body = response.json()
    assert body["success"] is True
    assert body["meta"]["procedure"] == "sp_create_flight_log"
    assert body["data"]["flight_id"] is not None
    assert body["data"]["flight_hours"] == 2.5
    assert "APITEST-FLIGHT-COMPONENT" in body["data"]["affected_components"]
    assert body["data"]["affected_component_count"] >= 1
    assert _flight_count(db_engine, "APITEST-FLT-VALID") == 1

    listing = client.get("/api/v1/flights", params={"mission_no": "APITEST-FLT-VALID"})
    assert listing.status_code == 200
    assert listing.json()["meta"]["total"] == 1
    assert listing.json()["data"][0]["flight_hours"] == 2.5


def test_create_flight_log_rejects_invalid_time_without_side_effects(client, apitest_seed, db_engine):
    mission_no = "APITEST-FLT-INVALID-TIME"
    assert _flight_count(db_engine, mission_no) == 0
    response = _create_flight(
        client,
        mission_no,
        takeoff_time="2026-07-03T12:00:00",
        landing_time="2026-07-03T11:00:00",
    )
    assert response.status_code == 409
    assert response.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"
    assert _flight_count(db_engine, mission_no) == 0


def test_create_flight_log_rejects_missing_aircraft_without_side_effects(client, apitest_seed, db_engine):
    mission_no = "APITEST-FLT-NOT-FOUND"
    response = _create_flight(client, mission_no, aircraft_no="APITEST-AC-NOT-FOUND")
    assert response.status_code == 404
    assert response.json()["error_code"] == "RESOURCE_NOT_FOUND"
    assert _flight_count(db_engine, mission_no) == 0


def test_create_flight_log_rejects_retired_aircraft_without_side_effects(client, apitest_seed, db_engine):
    mission_no = "APITEST-FLT-RETIRED"
    response = _create_flight(client, mission_no, aircraft_no="APITEST-AC-RETIRED")
    assert response.status_code == 409
    assert response.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"
    assert _flight_count(db_engine, mission_no) == 0


def test_create_flight_log_rejects_duplicate_mission_number(client, apitest_seed, db_engine):
    mission_no = "APITEST-FLT-DUPLICATE"
    first = _create_flight(
        client,
        mission_no,
        takeoff_time="2026-07-04T08:00:00",
        landing_time="2026-07-04T09:00:00",
    )
    assert first.status_code == 200
    second = _create_flight(
        client,
        mission_no,
        takeoff_time="2026-07-05T08:00:00",
        landing_time="2026-07-05T09:00:00",
    )
    assert second.status_code == 409
    assert second.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"
    assert _flight_count(db_engine, mission_no) == 1
