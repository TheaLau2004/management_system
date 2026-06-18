from __future__ import annotations


def test_lifecycle_q01_q03_q04(client):
    response = client.get("/api/v1/components/QTEST-C-M1-MULTI/lifecycle")
    assert response.status_code == 200
    data = response.json()["data"]
    assert data["component"]["database_current_status"] == "installed"
    assert data["current_location"]["aircraft_no"] == "QTEST-AC-A"
    assert data["current_location"]["position_code"] == "QTEST-A-TAIL"
    assert len(data["events"]) == 9
    assert "MAINTENANCE_CANCELLED" not in {event["event_type"] for event in data["events"]}
    assert data["usage_summary"]["installation_count"] == 3
    assert data["usage_summary"]["closed_installation_hours"] == 1492
    assert data["usage_summary"]["active_installation_hours"] == 2200
    assert data["usage_summary"]["total_installation_hours"] == 3692
    assert float(data["usage_summary"]["flight_hours"]) == 11.5


def test_lifecycle_historical_as_of_snapshot(client):
    response = client.get(
        "/api/v1/components/QTEST-C-M1-MULTI/lifecycle",
        params={"as_of_time": "2026-03-15T08:00:00"},
    )
    assert response.status_code == 200
    data = response.json()["data"]
    assert data["location_as_of"]["aircraft_no"] == "QTEST-AC-B"
    assert data["location_as_of"]["position_code"] == "QTEST-B-ENG"
    event_times = [event["event_time"] for event in data["events"]]
    assert all(event_time <= "2026-03-15T08:00:00" for event_time in event_times)
    assert "2026-05-01T08:00:00" not in event_times
    summary = data["usage_summary"]
    assert summary["installation_count"] == 2
    assert summary["closed_installation_hours"] == 748
    assert summary["active_installation_hours"] == 336
    assert summary["total_installation_hours"] == 1084
    assert summary["closed_installation_hours"] + summary["active_installation_hours"] == summary["total_installation_hours"]
    assert summary["active_installation_hours"] >= 0


def test_cancelled_order_not_timeline_event(client):
    response = client.get("/api/v1/components/QTEST-C-M2-CANCELREL/lifecycle")
    assert response.status_code == 200
    data = response.json()["data"]
    statuses = {order["database_current_status"] for order in data["maintenance_orders"]}
    assert "cancelled" in statuses
    assert "MAINTENANCE_CANCELLED" not in {event["event_type"] for event in data["events"]}
    assert "MAINTENANCE_RELEASED" in {event["event_type"] for event in data["events"]}


def test_aircraft_assembly_q02(client):
    response = client.get("/api/v1/aircraft/QTEST-AC-A/assembly")
    assert response.status_code == 200
    rows = response.json()["data"]["assembly"]
    assert len(rows) == 2
    positions = {row["position_code"] for row in rows}
    assert positions == {"QTEST-A-LEFT", "QTEST-A-TAIL"}


def test_aircraft_assembly_historical_and_half_open_boundary(client):
    historical = client.get(
        "/api/v1/aircraft/QTEST-AC-B/assembly",
        params={"as_of_time": "2026-03-15T00:00:00"},
    )
    assert historical.status_code == 200
    rows = historical.json()["data"]["assembly"]
    assert any(row["component_no"] == "QTEST-C-M1-MULTI" and row["position_code"] == "QTEST-B-ENG" for row in rows)

    boundary = client.get(
        "/api/v1/aircraft/QTEST-AC-B/assembly",
        params={"as_of_time": "2026-04-01T08:00:00"},
    )
    assert boundary.status_code == 200
    boundary_rows = boundary.json()["data"]["assembly"]
    assert all(row["component_no"] != "QTEST-C-M1-MULTI" for row in boundary_rows)


def test_lifecycle_q04_flight_range(client):
    response = client.get(
        "/api/v1/components/QTEST-C-M1-MULTI/lifecycle",
        params={
            "as_of_time": "2026-08-01T00:00:00",
            "flight_start": "2026-01-01T00:00:00",
            "flight_end": "2026-06-01T00:00:00",
        },
    )
    assert response.status_code == 200
    summary = response.json()["data"]["usage_summary"]
    assert summary["flight_count"] == 5
    assert float(summary["flight_hours"]) == 8.5


def test_analytics_q05_to_q10(client):
    models = client.get("/api/v1/analytics/maintenance/models").json()["data"]
    m1 = next(row for row in models if row["model_code"] == "QTEST-MODEL-M1")
    m2 = next(row for row in models if row["model_code"] == "QTEST-MODEL-M2")
    m3 = next(row for row in models if row["model_code"] == "QTEST-MODEL-M3")
    assert m1["completed_count"] == 4
    assert float(m1["needs_rework_ratio"]) == 0.25
    assert m2["needs_rework_ratio"] is None
    assert float(m3["irreparable_ratio"]) == 1.0

    intervals = client.get("/api/v1/analytics/maintenance/intervals").json()["data"]
    model_m1 = next(row for row in intervals["by_model"] if row["model_code"] == "QTEST-MODEL-M1")
    assert model_m1["sample_count"] == 1
    assert float(model_m1["average_interval_hours"]) == 696.0

    replacements = client.get("/api/v1/analytics/replacements").json()["data"]
    qtest_position_rows = [
        row for row in replacements["by_position"]
        if row["aircraft_no"].startswith("QTEST-")
    ]
    assert sum(row["replacement_count"] for row in qtest_position_rows) == 3
    incoming_m1 = next(row for row in replacements["by_incoming_model"] if row["model_code"] == "QTEST-MODEL-M1")
    assert incoming_m1["incoming_model_replacement_count"] == 2

    backlog = client.get("/api/v1/maintenance/backlog").json()["data"]
    assert {row["risk_category"] for row in backlog} >= {"missing_order", "overdue", "warning"}
    assert any(row["waiting_since_is_estimate"] for row in backlog)

    retirements = client.get("/api/v1/analytics/retirements").json()["data"]
    m3_total = sum(row["retired_count"] for row in retirements if row["model_code"] == "QTEST-MODEL-M3")
    assert m3_total == 2
    normal = next(row for row in retirements if row["reason"] == "QTEST normal service retirement")
    irreparable = next(row for row in retirements if row["reason"] == "QTEST irreparable retirement")
    assert normal["normal_retirement_count"] == 1
    assert normal["irreparable_retirement_count"] == 0
    assert normal["avg_calendar_service_hours"] == 3552
    assert normal["avg_installation_duration_hours"] == 672
    assert float(normal["avg_flight_usage_hours"]) == 1.0
    assert irreparable["normal_retirement_count"] == 0
    assert irreparable["irreparable_retirement_count"] == 1
    assert irreparable["avg_calendar_service_hours"] == 2232
    assert irreparable["avg_installation_duration_hours"] == 0
    assert float(irreparable["avg_flight_usage_hours"]) == 0.0

    early_retirements = client.get(
        "/api/v1/analytics/retirements",
        params={"as_of_time": "2026-05-01T00:00:00"},
    ).json()["data"]
    assert sum(row["retired_count"] for row in early_retirements if row["model_code"] == "QTEST-MODEL-M3") == 1

    operators = client.get("/api/v1/analytics/operators").json()["data"]
    historical = next(row for row in operators if row["operator_no"] == "QTEST-OP-HISTORICAL")
    assert historical["is_active"] == 0
    assert historical["install_count"] == 1


def test_q10_no_responsibility_latest_time_is_null(client, apitest_seed):
    operators = client.get("/api/v1/analytics/operators").json()["data"]
    no_resp = next(row for row in operators if row["operator_no"] == "APITEST-OP-NORESP")
    assert no_resp["total_responsibility_count"] == 0
    assert no_resp["latest_responsibility_time"] is None


def test_404_and_validation(client):
    assert client.get("/api/v1/components/NO-SUCH/lifecycle").status_code == 404
    assert client.get("/api/v1/aircraft/NO-SUCH/assembly").status_code == 404
    assert client.get(
        "/api/v1/components/QTEST-C-M1-MULTI/lifecycle",
        params={"flight_start": "2026-01-02T00:00:00"},
    ).status_code == 400
    assert client.get(
        "/api/v1/maintenance/backlog",
        params={"warning_threshold_hours": 168, "overdue_threshold_hours": 72},
    ).status_code == 400
    assert client.get("/api/v1/components", params={"page_size": 101}).status_code == 422
    assert client.get("/api/v1/components", params={"current_status": "invalid"}).status_code == 422
    assert client.get("/api/v1/maintenance/orders", params={"result": "invalid"}).status_code == 422
