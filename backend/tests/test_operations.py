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


def _retire(client, component_no: str, retired_at: str, reason: str = "API test normal retirement"):
    return client.post(
        "/api/v1/operations/retire",
        json={
            "component_no": component_no,
            "retired_at": retired_at,
            "reason": reason,
            "operator_no": "APITEST-OP",
        },
    )


def _prepare_open_maintenance(client, component_no: str, position_code: str) -> None:
    assert _install(client, component_no, position_code, "2026-07-10T08:00:00").status_code == 200
    assert _remove(client, component_no, "2026-07-11T08:00:00").status_code == 200
    response = client.post(
        "/api/v1/operations/maintenance/create",
        json={
            "component_no": component_no,
            "maintenance_type": "inspection",
            "fault_description": f"API cancellation state test for {component_no}",
            "created_at": "2026-07-11T09:00:00",
            "sent_at": "2026-07-11T10:00:00",
            "responsible_operator_no": "APITEST-OP",
        },
    )
    assert response.status_code == 200


def _maintenance_state(db_engine, component_no: str) -> dict:
    with db_engine.connect() as conn:
        row = conn.execute(
            text(
                """
                SELECT c.current_status AS component_status,
                       mr.maintenance_id, mr.status, mr.result,
                       mr.completed_at, mr.cancel_reason
                FROM component c
                JOIN maintenance_record mr ON mr.component_id = c.component_id
                WHERE c.component_no = :component_no
                ORDER BY mr.maintenance_id DESC
                LIMIT 1
                """
            ),
            {"component_no": component_no},
        ).mappings().one()
    return dict(row)


def test_write_operations_use_stored_procedures_without_touching_qtest(client, apitest_seed, db_engine):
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
    cancel_data = cancel.json()["data"]
    assert cancel_data["maintenance_id"] is not None
    assert cancel_data["old_status"] == "open"
    assert cancel_data["new_status"] == "cancelled"
    assert cancel_data["component_status"] == "maintenance_pending"
    assert not any(key.startswith("cancelled_") for key in cancel_data)
    cancelled_state = _maintenance_state(db_engine, "APITEST-WRITE-CANCEL")
    assert cancelled_state["status"] == "cancelled"
    assert cancelled_state["result"] is None
    assert cancelled_state["completed_at"] is None
    assert cancelled_state["cancel_reason"] == "API test cancel reason"
    assert cancelled_state["component_status"] == "maintenance_pending"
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


def test_cancel_rejects_in_progress_order_without_side_effects(client, apitest_seed, db_engine):
    component_no = "APITEST-CANCEL-INPROGRESS"
    _prepare_open_maintenance(client, component_no, "APITEST-CANCEL-INPROGRESS-POS")
    start = client.post(
        "/api/v1/operations/maintenance/start",
        json={"component_no": component_no, "started_at": "2026-07-11T11:00:00", "operator_no": "APITEST-OP"},
    )
    assert start.status_code == 200
    before = _maintenance_state(db_engine, component_no)

    response = client.post(
        "/api/v1/operations/maintenance/cancel",
        json={"component_no": component_no, "cancel_reason": "must be rejected", "operator_no": "APITEST-OP"},
    )

    assert response.status_code == 409
    assert response.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"
    assert _maintenance_state(db_engine, component_no) == before


def test_cancel_rejects_completed_order_without_side_effects(client, apitest_seed, db_engine):
    component_no = "APITEST-CANCEL-COMPLETED"
    _prepare_open_maintenance(client, component_no, "APITEST-CANCEL-COMPLETED-POS")
    assert client.post(
        "/api/v1/operations/maintenance/start",
        json={"component_no": component_no, "started_at": "2026-07-11T11:00:00", "operator_no": "APITEST-OP"},
    ).status_code == 200
    assert client.post(
        "/api/v1/operations/maintenance/complete",
        json={"component_no": component_no, "completed_at": "2026-07-11T18:00:00", "operator_no": "APITEST-OP", "result": "repaired"},
    ).status_code == 200
    before = _maintenance_state(db_engine, component_no)

    response = client.post(
        "/api/v1/operations/maintenance/cancel",
        json={"component_no": component_no, "cancel_reason": "must be rejected", "operator_no": "APITEST-OP"},
    )

    assert response.status_code == 409
    assert response.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"
    assert _maintenance_state(db_engine, component_no) == before


def test_cancel_rejects_repeated_cancellation_without_side_effects(client, apitest_seed, db_engine):
    component_no = "APITEST-CANCEL-REPEATED"
    _prepare_open_maintenance(client, component_no, "APITEST-CANCEL-REPEATED-POS")
    first = client.post(
        "/api/v1/operations/maintenance/cancel",
        json={"component_no": component_no, "cancel_reason": "first cancellation", "operator_no": "APITEST-OP"},
    )
    assert first.status_code == 200
    before = _maintenance_state(db_engine, component_no)

    repeated = client.post(
        "/api/v1/operations/maintenance/cancel",
        json={"component_no": component_no, "cancel_reason": "second cancellation", "operator_no": "APITEST-OP"},
    )

    assert repeated.status_code == 409
    assert repeated.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"
    assert _maintenance_state(db_engine, component_no) == before


def test_cancel_rejects_blank_reason_before_database_call(client, apitest_seed, db_engine):
    component_no = "APITEST-CANCEL-EMPTY"
    _prepare_open_maintenance(client, component_no, "APITEST-CANCEL-EMPTY-POS")
    before = _maintenance_state(db_engine, component_no)

    response = client.post(
        "/api/v1/operations/maintenance/cancel",
        json={"component_no": component_no, "cancel_reason": "   ", "operator_no": "APITEST-OP"},
    )

    assert response.status_code == 422
    assert response.json()["error_code"] == "REQUEST_VALIDATION_FAILED"
    assert _maintenance_state(db_engine, component_no) == before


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


def test_replace_rejects_different_model_component(client, apitest_seed, db_engine):
    old_component_no = "APITEST-REPLACE-MISMATCH-OLD"
    new_component_no = "APITEST-REPLACE-MISMATCH-NEW"
    position_code = "APITEST-REPLACE-MISMATCH-POS"

    install = _install(client, old_component_no, position_code, "2026-05-01T08:00:00")
    assert install.status_code == 200

    with db_engine.connect() as conn:
        before = conn.execute(
            text(
                """
                SELECT old_c.current_status AS old_status,
                       new_c.current_status AS new_status,
                       old_c.model_id AS old_model_id,
                       new_c.model_id AS new_model_id,
                       ir.installation_id AS old_installation_id,
                       ir.aircraft_id,
                       ir.position_code,
                       ir.installed_at,
                       ir.removed_at,
                       (
                         SELECT COUNT(*)
                         FROM installation_record new_ir
                         WHERE new_ir.component_id = new_c.component_id
                       ) AS new_installation_count,
                       (
                         SELECT COUNT(*)
                         FROM installation_record occupied_ir
                         WHERE occupied_ir.aircraft_id = ir.aircraft_id
                           AND occupied_ir.position_code = ir.position_code
                           AND occupied_ir.removed_at IS NULL
                       ) AS active_position_occupant_count
                FROM component old_c
                JOIN component new_c ON new_c.component_no = :new_component_no
                JOIN installation_record ir
                  ON ir.component_id = old_c.component_id
                 AND ir.removed_at IS NULL
                WHERE old_c.component_no = :old_component_no
                """
            ),
            {
                "old_component_no": old_component_no,
                "new_component_no": new_component_no,
            },
        ).mappings().one()

    assert before["old_model_id"] != before["new_model_id"]
    assert before["old_status"] == "installed"
    assert before["new_status"] == "available"

    replace = client.post(
        "/api/v1/operations/replace",
        json={
            "old_component_no": old_component_no,
            "new_component_no": new_component_no,
            "replaced_at": "2026-05-02T08:00:00",
            "remove_reason": "API test different-model replacement rejection",
            "removed_by": "APITEST-OP",
            "old_next_status": "maintenance_pending",
            "new_install_reason": "This different-model installation must not be created",
            "new_installed_by": "APITEST-OP",
        },
    )

    assert replace.status_code == 409
    assert replace.json()["success"] is False
    assert replace.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"

    with db_engine.connect() as conn:
        after = conn.execute(
            text(
                """
                SELECT old_c.current_status AS old_status,
                       new_c.current_status AS new_status,
                       ir.installation_id AS old_installation_id,
                       ir.aircraft_id,
                       ir.position_code,
                       ir.installed_at,
                       ir.removed_at,
                       (
                         SELECT COUNT(*)
                         FROM installation_record new_ir
                         WHERE new_ir.component_id = new_c.component_id
                       ) AS new_installation_count,
                       (
                         SELECT COUNT(*)
                         FROM installation_record occupied_ir
                         WHERE occupied_ir.aircraft_id = ir.aircraft_id
                           AND occupied_ir.position_code = ir.position_code
                           AND occupied_ir.removed_at IS NULL
                       ) AS active_position_occupant_count
                FROM component old_c
                JOIN component new_c ON new_c.component_no = :new_component_no
                JOIN installation_record ir
                  ON ir.component_id = old_c.component_id
                 AND ir.installation_id = :old_installation_id
                WHERE old_c.component_no = :old_component_no
                """
            ),
            {
                "old_component_no": old_component_no,
                "new_component_no": new_component_no,
                "old_installation_id": before["old_installation_id"],
            },
        ).mappings().one()

    assert after["old_status"] == before["old_status"] == "installed"
    assert after["new_status"] == before["new_status"] == "available"
    assert after["old_installation_id"] == before["old_installation_id"]
    assert after["aircraft_id"] == before["aircraft_id"]
    assert after["position_code"] == before["position_code"] == position_code
    assert after["installed_at"] == before["installed_at"]
    assert after["removed_at"] is None
    assert after["new_installation_count"] == before["new_installation_count"] == 0
    assert after["active_position_occupant_count"] == before["active_position_occupant_count"] == 1


def test_retire_rejects_installed_component_without_side_effects(client, apitest_seed, db_engine):
    component_no = "APITEST-RETIRE-INSTALLED"
    position_code = "APITEST-RETIRE-INSTALLED-POS"
    assert _install(client, component_no, position_code, "2026-06-01T08:00:00").status_code == 200

    with db_engine.connect() as conn:
        before = conn.execute(
            text(
                """
                SELECT c.current_status, ir.installation_id, a.aircraft_no,
                       ir.position_code, ir.removed_at,
                       (SELECT COUNT(*) FROM retirement_record rr
                        WHERE rr.component_id = c.component_id) AS retirement_count
                FROM component c
                JOIN installation_record ir
                  ON ir.component_id = c.component_id AND ir.removed_at IS NULL
                JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
                WHERE c.component_no = :component_no
                """
            ),
            {"component_no": component_no},
        ).mappings().one()

    response = _retire(client, component_no, "2026-06-02T08:00:00")
    assert response.status_code == 409
    assert response.json()["success"] is False
    assert response.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"

    with db_engine.connect() as conn:
        after = conn.execute(
            text(
                """
                SELECT c.current_status, ir.installation_id, a.aircraft_no,
                       ir.position_code, ir.removed_at,
                       (SELECT COUNT(*) FROM retirement_record rr
                        WHERE rr.component_id = c.component_id) AS retirement_count
                FROM component c
                JOIN installation_record ir
                  ON ir.component_id = c.component_id AND ir.removed_at IS NULL
                JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
                WHERE c.component_no = :component_no
                """
            ),
            {"component_no": component_no},
        ).mappings().one()

    assert dict(after) == dict(before)
    assert after["current_status"] == "installed"
    assert after["aircraft_no"] == "APITEST-AC"
    assert after["position_code"] == position_code
    assert after["removed_at"] is None
    assert after["retirement_count"] == 0


def test_retire_rejects_repeated_retirement_without_side_effects(client, apitest_seed, db_engine):
    component_no = "APITEST-RETIRE-REPEATED"
    first = _retire(client, component_no, "2026-06-03T08:00:00", "API test first retirement")
    assert first.status_code == 200

    with db_engine.connect() as conn:
        before = conn.execute(
            text(
                """
                SELECT c.current_status,
                       COUNT(rr.retirement_id) AS retirement_count,
                       MAX(rr.retirement_id) AS retirement_id
                FROM component c
                LEFT JOIN retirement_record rr ON rr.component_id = c.component_id
                WHERE c.component_no = :component_no
                GROUP BY c.component_id, c.current_status
                """
            ),
            {"component_no": component_no},
        ).mappings().one()

    response = _retire(client, component_no, "2026-06-04T08:00:00", "API test repeated retirement")
    assert response.status_code == 409
    assert response.json()["success"] is False
    assert response.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"

    with db_engine.connect() as conn:
        after = conn.execute(
            text(
                """
                SELECT c.current_status,
                       COUNT(rr.retirement_id) AS retirement_count,
                       MAX(rr.retirement_id) AS retirement_id
                FROM component c
                LEFT JOIN retirement_record rr ON rr.component_id = c.component_id
                WHERE c.component_no = :component_no
                GROUP BY c.component_id, c.current_status
                """
            ),
            {"component_no": component_no},
        ).mappings().one()

    assert dict(after) == dict(before)
    assert after["current_status"] == "retired"
    assert after["retirement_count"] == 1


def test_retire_rejects_under_maintenance_component_without_side_effects(client, apitest_seed, db_engine):
    component_no = "APITEST-RETIRE-UNDER-MAINT"
    assert _install(client, component_no, "APITEST-RETIRE-MAINT-POS", "2026-06-05T08:00:00").status_code == 200
    assert _remove(client, component_no, "2026-06-06T08:00:00").status_code == 200
    create = client.post(
        "/api/v1/operations/maintenance/create",
        json={
            "component_no": component_no,
            "maintenance_type": "corrective",
            "fault_description": "API test retirement conflict during maintenance",
            "created_at": "2026-06-06T09:00:00",
            "sent_at": "2026-06-06T10:00:00",
            "responsible_operator_no": "APITEST-OP",
        },
    )
    assert create.status_code == 200
    start = client.post(
        "/api/v1/operations/maintenance/start",
        json={
            "component_no": component_no,
            "started_at": "2026-06-06T11:00:00",
            "operator_no": "APITEST-OP",
        },
    )
    assert start.status_code == 200

    with db_engine.connect() as conn:
        before = conn.execute(
            text(
                """
                SELECT c.current_status, mr.maintenance_id, mr.status AS maintenance_status,
                       (SELECT COUNT(*) FROM retirement_record rr
                        WHERE rr.component_id = c.component_id) AS retirement_count
                FROM component c
                JOIN maintenance_record mr
                  ON mr.component_id = c.component_id AND mr.status = 'in_progress'
                WHERE c.component_no = :component_no
                """
            ),
            {"component_no": component_no},
        ).mappings().one()

    response = _retire(client, component_no, "2026-06-07T08:00:00")
    assert response.status_code == 409
    assert response.json()["success"] is False
    assert response.json()["error_code"] == "DATABASE_BUSINESS_CONFLICT"

    with db_engine.connect() as conn:
        after = conn.execute(
            text(
                """
                SELECT c.current_status, mr.maintenance_id, mr.status AS maintenance_status,
                       (SELECT COUNT(*) FROM retirement_record rr
                        WHERE rr.component_id = c.component_id) AS retirement_count
                FROM component c
                JOIN maintenance_record mr
                  ON mr.component_id = c.component_id AND mr.status = 'in_progress'
                WHERE c.component_no = :component_no
                """
            ),
            {"component_no": component_no},
        ).mappings().one()

    assert dict(after) == dict(before)
    assert after["current_status"] == "under_maintenance"
    assert after["maintenance_status"] == "in_progress"
    assert after["retirement_count"] == 0
