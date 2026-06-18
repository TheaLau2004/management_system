from __future__ import annotations


from sqlalchemy import text


def _install(client, component_no: str, position_code: str, installed_at: str = "2026-02-01T08:00:00"):
    return client.post(
        "/api/v1/operations/install",
        json={
            "component_no": component_no,
            "aircraft_no": "APITEST-AC",
            "position_code": position_code,
            "installed_at": installed_at,
            "install_reason": f"API test install {component_no}",
            "operator_no": "APITEST-OP",
        },
    )


def _remove(client, component_no: str, removed_at: str, next_status: str = "maintenance_pending"):
    return client.post(
        "/api/v1/operations/remove",
        json={
            "component_no": component_no,
            "removed_at": removed_at,
            "remove_reason": f"API test remove {component_no}",
            "operator_no": "APITEST-OP",
            "next_status": next_status,
        },
    )


def test_write_operations_use_stored_procedures_without_touching_qtest(client, apitest_seed):
    op = "APITEST-OP"

    install = _install(client, "APITEST-WRITE-INSTALL", "APITEST-WRITE-POS-1")
    assert install.status_code == 200
    assert install.json()["meta"]["procedure"] == "sp_install_component"

    remove = _remove(client, "APITEST-WRITE-INSTALL", "2026-02-02T08:00:00", "available")
    assert remove.status_code == 200

    old_install = client.post(
        "/api/v1/operations/install",
        json={
            "component_no": "APITEST-WRITE-REPLACE-OLD",
            "aircraft_no": "APITEST-AC",
            "position_code": "APITEST-WRITE-POS-2",
            "installed_at": "2026-02-03T08:00:00",
            "install_reason": "API test old install",
            "operator_no": op,
        },
    )
    assert old_install.status_code == 200
    replace = client.post(
        "/api/v1/operations/replace",
        json={
            "old_component_no": "APITEST-WRITE-REPLACE-OLD",
            "new_component_no": "APITEST-WRITE-REPLACE-NEW",
            "replaced_at": "2026-02-04T08:00:00",
            "remove_reason": "API test replace remove",
            "removed_by": op,
            "old_next_status": "maintenance_pending",
            "new_install_reason": "API test replace install",
            "new_installed_by": op,
        },
    )
    assert replace.status_code == 200
    assert replace.json()["meta"]["procedure"] == "sp_replace_component"

    client.post(
        "/api/v1/operations/install",
        json={
            "component_no": "APITEST-WRITE-MAINT",
            "aircraft_no": "APITEST-AC",
            "position_code": "APITEST-WRITE-POS-3",
            "installed_at": "2026-02-05T08:00:00",
            "install_reason": "API test maint install",
            "operator_no": op,
        },
    )
    client.post(
        "/api/v1/operations/remove",
        json={
            "component_no": "APITEST-WRITE-MAINT",
            "removed_at": "2026-02-06T08:00:00",
            "remove_reason": "API test maint remove",
            "operator_no": op,
            "next_status": "maintenance_pending",
        },
    )
    create = client.post(
        "/api/v1/operations/maintenance/create",
        json={
            "component_no": "APITEST-WRITE-MAINT",
            "maintenance_type": "corrective",
            "fault_description": "API test repair",
            "created_at": "2026-02-06T09:00:00",
            "sent_at": "2026-02-06T10:00:00",
            "responsible_operator_no": op,
        },
    )
    assert create.status_code == 200
    start = client.post(
        "/api/v1/operations/maintenance/start",
        json={"component_no": "APITEST-WRITE-MAINT", "started_at": "2026-02-06T11:00:00", "operator_no": op},
    )
    assert start.status_code == 200
    complete = client.post(
        "/api/v1/operations/maintenance/complete",
        json={
            "component_no": "APITEST-WRITE-MAINT",
            "completed_at": "2026-02-06T20:00:00",
            "operator_no": op,
            "result": "repaired",
        },
    )
    assert complete.status_code == 200
    assert complete.json()["meta"]["procedure"] == "sp_complete_maintenance"

    client.post(
        "/api/v1/operations/install",
        json={
            "component_no": "APITEST-WRITE-CANCEL",
            "aircraft_no": "APITEST-AC",
            "position_code": "APITEST-WRITE-POS-4",
            "installed_at": "2026-02-07T08:00:00",
            "install_reason": "API test cancel install",
            "operator_no": op,
        },
    )
    client.post(
        "/api/v1/operations/remove",
        json={
            "component_no": "APITEST-WRITE-CANCEL",
            "removed_at": "2026-02-08T08:00:00",
            "remove_reason": "API test cancel remove",
            "operator_no": op,
            "next_status": "maintenance_pending",
        },
    )
    client.post(
        "/api/v1/operations/maintenance/create",
        json={
            "component_no": "APITEST-WRITE-CANCEL",
            "maintenance_type": "inspection",
            "fault_description": "API test cancel",
            "created_at": "2026-02-08T09:00:00",
            "sent_at": "2026-02-08T10:00:00",
            "responsible_operator_no": op,
        },
    )
    cancel = client.post(
        "/api/v1/operations/maintenance/cancel",
        json={"component_no": "APITEST-WRITE-CANCEL", "cancel_reason": "API test cancel reason", "operator_no": op},
    )
    assert cancel.status_code == 200
    assert cancel.json()["data"]["cancelled_at_available"] is False
    release = client.post(
        "/api/v1/operations/maintenance/release",
        json={
            "component_no": "APITEST-WRITE-CANCEL",
            "released_at": "2026-02-08T11:00:00",
            "release_reason": "API test release",
            "check_conclusion": "no repair needed",
            "operator_no": op,
        },
    )
    assert release.status_code == 200

    retire = client.post(
        "/api/v1/operations/retire",
        json={
            "component_no": "APITEST-WRITE-RETIRE",
            "retired_at": "2026-02-09T08:00:00",
            "reason": "API test retirement",
            "operator_no": op,
        },
    )
    assert retire.status_code == 200
    assert retire.json()["meta"]["procedure"] == "sp_retire_component"


def test_irreparable_completion_retires_in_one_database_transaction(client, apitest_seed, db_engine):
    op = "APITEST-OP"
    assert _install(client, "APITEST-IRREP-COMPONENT", "APITEST-IRREP-POS", "2026-03-01T08:00:00").status_code == 200
    assert _remove(client, "APITEST-IRREP-COMPONENT", "2026-03-02T08:00:00").status_code == 200
    create = client.post(
        "/api/v1/operations/maintenance/create",
        json={
            "component_no": "APITEST-IRREP-COMPONENT",
            "maintenance_type": "corrective",
            "fault_description": "API test irreparable",
            "created_at": "2026-03-02T09:00:00",
            "sent_at": "2026-03-02T10:00:00",
            "responsible_operator_no": op,
        },
    )
    assert create.status_code == 200
    start = client.post(
        "/api/v1/operations/maintenance/start",
        json={"component_no": "APITEST-IRREP-COMPONENT", "started_at": "2026-03-02T11:00:00", "operator_no": op},
    )
    assert start.status_code == 200
    complete = client.post(
        "/api/v1/operations/maintenance/complete",
        json={
            "component_no": "APITEST-IRREP-COMPONENT",
            "completed_at": "2026-03-03T11:00:00",
            "operator_no": op,
            "result": "irreparable",
            "retirement_reason": "API test irreparable retirement",
            "retired_at": "2026-03-03T12:00:00",
        },
    )
    assert complete.status_code == 200
    body = complete.json()
    assert body["meta"]["procedure"] == "sp_complete_irreparable_and_retire"
    assert body["data"]["maintenance_id"] is not None
    assert body["data"]["retirement_id"] is not None

    with db_engine.connect() as conn:
        row = conn.execute(
            text(
                """
                SELECT c.current_status, mr.status AS maintenance_status, mr.result,
                       rr.retirement_id, rr.source_maintenance_id,
                       EXISTS (
                         SELECT 1 FROM installation_record ir
                         WHERE ir.component_id = c.component_id AND ir.removed_at IS NULL
                       ) AS has_active_installation
                FROM component c
                JOIN maintenance_record mr ON mr.component_id = c.component_id
                JOIN retirement_record rr ON rr.component_id = c.component_id
                WHERE c.component_no = 'APITEST-IRREP-COMPONENT'
                """
            )
        ).mappings().one()
    assert row["current_status"] == "retired"
    assert row["maintenance_status"] == "completed"
    assert row["result"] == "irreparable"
    assert row["source_maintenance_id"] == body["data"]["maintenance_id"]
    assert row["has_active_installation"] == 0


def test_business_conflicts_return_409(client, apitest_seed):
    first = _install(client, "APITEST-CONFLICT-DUPLICATE", "APITEST-CONFLICT-POS-DUP", "2026-04-01T08:00:00")
    assert first.status_code == 200

    duplicate_component = _install(client, "APITEST-CONFLICT-DUPLICATE", "APITEST-CONFLICT-POS-DUP-OTHER", "2026-04-02T08:00:00")
    assert duplicate_component.status_code == 409
    assert duplicate_component.json()["success"] is False
    assert duplicate_component.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"

    pos_a = _install(client, "APITEST-CONFLICT-POS-A", "APITEST-CONFLICT-POS-SAME", "2026-04-03T08:00:00")
    assert pos_a.status_code == 200
    occupied_position = _install(client, "APITEST-CONFLICT-POS-B", "APITEST-CONFLICT-POS-SAME", "2026-04-03T09:00:00")
    assert occupied_position.status_code == 409
    assert occupied_position.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"

    retire = client.post(
        "/api/v1/operations/retire",
        json={
            "component_no": "APITEST-CONFLICT-RETIRED",
            "retired_at": "2026-04-03T08:00:00",
            "reason": "API test retirement before reinstall",
            "operator_no": "APITEST-OP",
        },
    )
    assert retire.status_code == 200
    reinstall = _install(client, "APITEST-CONFLICT-RETIRED", "APITEST-CONFLICT-POS-RETIRED", "2026-04-04T08:00:00")
    assert reinstall.status_code == 409
    assert reinstall.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"
