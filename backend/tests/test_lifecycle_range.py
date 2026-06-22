from __future__ import annotations

from sqlalchemy import text


RANGE_PATH = "/api/v1/components/QTEST-C-M1-MULTI/timeline-range"


def test_timeline_range_returns_snapshots_events_and_summary(client):
    response = client.get(
        RANGE_PATH,
        params={
            "start_time": "2026-02-01T00:00:00",
            "end_time": "2026-03-15T00:00:00",
        },
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["success"] is True
    data = payload["data"]
    assert data["start_snapshot"]["status"] == "installed"
    assert data["start_snapshot"]["aircraft_no"] == "QTEST-AC-A"
    assert data["end_snapshot"]["status"] == "installed"
    assert data["end_snapshot"]["aircraft_no"] == "QTEST-AC-B"
    assert isinstance(data["events"], list)
    assert data["summary"]["event_count"] == len(data["events"])
    assert data["summary"]["event_count"] >= 1
    assert payload["meta"]["read_only"] is True


def test_timeline_range_flight_events_follow_installation_intervals(client):
    response = client.get(
        RANGE_PATH,
        params={
            "start_time": "2026-01-01T00:00:00",
            "end_time": "2026-06-01T00:00:00",
        },
    )

    assert response.status_code == 200
    data = response.json()["data"]
    flights = [event for event in data["events"] if event["event_type"] == "FLIGHT"]
    assert data["summary"]["flight_count"] == 5
    assert float(data["summary"]["flight_hours"]) == 8.5
    assert len(flights) == 5
    assert all(event["aircraft_no"] in {"QTEST-AC-A", "QTEST-AC-B"} for event in flights)
    assert "QTEST-F-A-GAP" not in {event["related_no"] for event in flights}
    assert "QTEST-F-B-GAP" not in {event["related_no"] for event in flights}


def test_timeline_range_rejects_invalid_time_order(client):
    response = client.get(
        RANGE_PATH,
        params={
            "start_time": "2026-08-01T00:00:00",
            "end_time": "2026-08-01T00:00:00",
        },
    )

    assert response.status_code == 422
    payload = response.json()
    assert payload["success"] is False
    assert payload["error_code"] == "INVALID_TIME_RANGE"


def test_timeline_range_returns_404_for_unknown_component(client):
    response = client.get(
        "/api/v1/components/NO-SUCH-COMPONENT/timeline-range",
        params={
            "start_time": "2026-01-01T00:00:00",
            "end_time": "2026-08-01T00:00:00",
        },
    )

    assert response.status_code == 404
    payload = response.json()
    assert payload["success"] is False
    assert payload["error_code"] == "RESOURCE_NOT_FOUND"


def test_timeline_range_is_read_only(client, db_engine):
    tables = (
        "component",
        "installation_record",
        "maintenance_record",
        "flight_log",
        "retirement_record",
    )

    def counts() -> dict[str, int]:
        with db_engine.connect() as conn:
            return {
                table: int(conn.execute(text(f"SELECT COUNT(*) FROM {table}")).scalar_one())
                for table in tables
            }

    before = counts()
    response = client.get(
        RANGE_PATH,
        params={
            "start_time": "2026-01-01T00:00:00",
            "end_time": "2026-08-01T00:00:00",
        },
    )
    after = counts()

    assert response.status_code == 200
    assert after == before


def test_cancelled_order_does_not_gain_invented_timeline_time(client):
    response = client.get(
        "/api/v1/components/QTEST-C-M2-CANCELREL/timeline-range",
        params={
            "start_time": "2026-07-01T00:00:00",
            "end_time": "2026-08-01T00:00:00",
        },
    )

    assert response.status_code == 200
    data = response.json()["data"]
    event_types = {event["event_type"] for event in data["events"]}
    assert "MAINTENANCE_RELEASED" in event_types
    assert "MAINTENANCE_CANCELLED" not in event_types
    assert "limitations" not in data
