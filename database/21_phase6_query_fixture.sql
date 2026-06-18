-- Phase 6 deterministic QTEST fixture.
-- Scope: aviation_maintenance_stage4_test only.
-- The fixture is synthetic, deterministic, and designed only for query correctness.
-- Run with default stop-on-error behavior. Do not use mysql --force.
-- Failure handling:
-- Base inserts and later lifecycle procedure calls are not wrapped in one single
-- transaction across the whole file. If this script fails midway, partial QTEST
-- data may remain. Do not rerun this fixture directly. Rebuild
-- aviation_maintenance_stage4_test and execute the full chain again from the
-- beginning.

SELECT DATABASE() AS current_database;
SELECT
  CASE
    WHEN DATABASE() = 'aviation_maintenance_stage4_test' THEN 'ALLOWED_TARGET'
    ELSE 'STOP_WRONG_DATABASE'
  END AS target_database_check;

SET @phase6_guard_sql = IF(
  DATABASE() = 'aviation_maintenance_stage4_test',
  'SELECT ''ALLOWED_TARGET'' AS phase6_guard_result',
  'SELECT * FROM phase6_stop_wrong_database'
);
PREPARE phase6_guard_stmt FROM @phase6_guard_sql;
EXECUTE phase6_guard_stmt;
DEALLOCATE PREPARE phase6_guard_stmt;
SET @phase6_guard_sql = NULL;

SET @phase6_fixture_occupied = (
  SELECT
    (SELECT COUNT(*) FROM aircraft WHERE aircraft_id BETWEEN 9401 AND 9410 OR aircraft_no LIKE 'QTEST-%')
    + (SELECT COUNT(*) FROM component_model WHERE model_id BETWEEN 9401 AND 9410 OR model_code LIKE 'QTEST-%')
    + (SELECT COUNT(*) FROM operator_user WHERE operator_id BETWEEN 9401 AND 9410 OR operator_no LIKE 'QTEST-%')
    + (SELECT COUNT(*) FROM component WHERE component_id BETWEEN 9401 AND 9450 OR component_no LIKE 'QTEST-%')
    + (SELECT COUNT(*) FROM installation_record WHERE position_code LIKE 'QTEST-%')
    + (SELECT COUNT(*) FROM maintenance_record WHERE fault_description LIKE 'QTEST%')
    + (SELECT COUNT(*) FROM maintenance_release_record WHERE release_reason LIKE 'QTEST%' OR check_conclusion LIKE 'QTEST%')
    + (SELECT COUNT(*) FROM flight_log WHERE mission_no LIKE 'QTEST-%')
    + (SELECT COUNT(*) FROM retirement_record WHERE reason LIKE 'QTEST%')
);

SET @phase6_fixture_sql = IF(
  @phase6_fixture_occupied = 0,
  'SELECT ''QTEST_RANGE_FREE'' AS phase6_fixture_guard',
  'SELECT * FROM phase6_qtest_range_occupied'
);
PREPARE phase6_fixture_stmt FROM @phase6_fixture_sql;
EXECUTE phase6_fixture_stmt;
DEALLOCATE PREPARE phase6_fixture_stmt;
SET @phase6_fixture_occupied = NULL;
SET @phase6_fixture_sql = NULL;

START TRANSACTION;

INSERT INTO aircraft (aircraft_id, aircraft_no, aircraft_model, service_status, created_at) VALUES
  (9401, 'QTEST-AC-A', 'QTEST Aircraft A', 'in_service', '2026-01-01 08:00:00'),
  (9402, 'QTEST-AC-B', 'QTEST Aircraft B', 'in_service', '2026-01-01 08:10:00'),
  (9403, 'QTEST-AC-C', 'QTEST Aircraft C', 'grounded', '2026-01-01 08:20:00');

INSERT INTO component_model (
  model_id, model_code, model_name, category,
  design_life_hours, maintenance_interval_hours, description
) VALUES
  (9401, 'QTEST-MODEL-M1', 'QTEST Multi-service Actuator', 'mechanical', 2000.00, 200.00, 'Synthetic model M1 for query tests.'),
  (9402, 'QTEST-MODEL-M2', 'QTEST Hydraulic Module', 'hydraulic', 1500.00, 300.00, 'Synthetic model M2 for query tests.'),
  (9403, 'QTEST-MODEL-M3', 'QTEST Retirement-prone Module', 'mechanical', 1.00, 100.00, 'Synthetic model M3 with small design life for retirement query tests.');

INSERT INTO operator_user (operator_id, operator_no, name, role, is_active, created_at) VALUES
  (9401, 'QTEST-OP-INSTALL', 'QTEST Installer', 'installer', TRUE, '2026-01-01 08:00:00'),
  (9402, 'QTEST-OP-REMOVE', 'QTEST Remover', 'remover', TRUE, '2026-01-01 08:01:00'),
  (9403, 'QTEST-OP-MAINT', 'QTEST Technician', 'technician', TRUE, '2026-01-01 08:02:00'),
  (9404, 'QTEST-OP-APPROVE', 'QTEST Approver', 'approver', TRUE, '2026-01-01 08:03:00'),
  (9405, 'QTEST-OP-RELEASE', 'QTEST Release Inspector', 'multi_role', TRUE, '2026-01-01 08:04:00'),
  (9406, 'QTEST-OP-HISTORICAL', 'QTEST Historical Operator', 'installer', TRUE, '2026-01-01 08:05:00');

INSERT INTO component (
  component_id, component_no, model_id, batch_no,
  manufacture_date, inbound_at, current_status, created_at
) VALUES
  (9401, 'QTEST-C-M1-MULTI', 9401, 'QTEST-BATCH-M1-A', '2025-12-01', '2026-01-02 09:00:00', 'available', '2026-01-02 09:00:00'),
  (9402, 'QTEST-C-M1-INTERVAL', 9401, 'QTEST-BATCH-M1-B', '2025-12-02', '2026-01-02 09:10:00', 'available', '2026-01-02 09:10:00'),
  (9403, 'QTEST-C-M1-REWORK', 9401, 'QTEST-BATCH-M1-C', '2025-12-03', '2026-01-02 09:20:00', 'maintenance_pending', '2026-01-02 09:20:00'),
  (9404, 'QTEST-C-M2-ACTIVE', 9402, 'QTEST-BATCH-M2-A', '2025-12-04', '2026-01-02 09:30:00', 'available', '2026-01-02 09:30:00'),
  (9405, 'QTEST-C-M2-NEVER', 9402, 'QTEST-BATCH-M2-B', '2025-12-05', '2026-01-02 09:40:00', 'available', '2026-01-02 09:40:00'),
  (9406, 'QTEST-C-M3-IRREP', 9403, 'QTEST-BATCH-M3-A', '2025-12-06', '2026-01-03 09:00:00', 'maintenance_pending', '2026-01-03 09:00:00'),
  (9407, 'QTEST-C-M3-NORMAL-RET', 9403, 'QTEST-BATCH-M3-B', '2025-12-07', '2026-01-04 09:00:00', 'available', '2026-01-04 09:00:00'),
  (9408, 'QTEST-C-M2-OPEN', 9402, 'QTEST-BATCH-M2-C', '2025-12-08', '2026-01-05 09:00:00', 'maintenance_pending', '2026-01-05 09:00:00'),
  (9409, 'QTEST-C-M2-INPROG', 9402, 'QTEST-BATCH-M2-D', '2025-12-09', '2026-01-06 09:00:00', 'maintenance_pending', '2026-01-06 09:00:00'),
  (9410, 'QTEST-C-M2-CANCELREL', 9402, 'QTEST-BATCH-M2-E', '2025-12-10', '2026-01-07 09:00:00', 'maintenance_pending', '2026-01-07 09:00:00'),
  (9411, 'QTEST-C-M1-B-ACTIVE', 9401, 'QTEST-BATCH-M1-D', '2025-12-11', '2026-01-08 09:00:00', 'available', '2026-01-08 09:00:00');

COMMIT;

CALL sp_install_component(9401, 9401, 'QTEST-A-TAIL', '2026-01-10 08:00:00', 'QTEST first installation for lifecycle timeline', 9401, @q_i_9401_a1);
CALL sp_remove_component(@q_i_9401_a1, '2026-02-10 12:00:00', 'QTEST remove for corrective maintenance', 9402, 'maintenance_pending');
CALL sp_create_maintenance_order(9401, 'corrective', 'QTEST M1 multi repaired work order', '2026-02-11 08:00:00', '2026-02-11 09:00:00', 9403, @q_m_9401_1);
CALL sp_start_maintenance(@q_m_9401_1, '2026-02-12 09:00:00', 9403);
CALL sp_complete_maintenance(@q_m_9401_1, '2026-02-15 09:00:00', 9403, 'repaired');
CALL sp_install_component(9401, 9402, 'QTEST-B-ENG', '2026-03-01 08:00:00', 'QTEST transfer to aircraft B', 9401, @q_i_9401_b1);
CALL sp_remove_component(@q_i_9401_b1, '2026-04-01 08:00:00', 'QTEST transfer out from aircraft B', 9402, 'available');
CALL sp_install_component(9401, 9401, 'QTEST-A-TAIL', '2026-05-01 08:00:00', 'QTEST current active installation', 9401, @q_i_9401_a2);

CALL sp_install_component(9402, 9401, 'QTEST-A-LEFT', '2026-01-11 08:00:00', 'QTEST first A left installation', 9401, @q_i_9402_a1);
CALL sp_remove_component(@q_i_9402_a1, '2026-01-20 12:00:00', 'QTEST remove for interval repair 1', 9402, 'maintenance_pending');
CALL sp_create_maintenance_order(9402, 'scheduled', 'QTEST M1 interval repaired work order 1', '2026-02-01 08:00:00', '2026-02-01 08:30:00', 9403, @q_m_9402_1);
CALL sp_start_maintenance(@q_m_9402_1, '2026-02-01 09:00:00', 9403);
CALL sp_complete_maintenance(@q_m_9402_1, '2026-02-02 09:00:00', 9403, 'repaired');
CALL sp_install_component(9402, 9403, 'QTEST-C-AUX', '2026-02-10 08:00:00', 'QTEST aircraft C closed installation', 9401, @q_i_9402_c1);
CALL sp_remove_component(@q_i_9402_c1, '2026-02-20 08:00:00', 'QTEST remove for interval repair 2', 9402, 'maintenance_pending');
CALL sp_create_maintenance_order(9402, 'inspection', 'QTEST M1 interval repaired work order 2', '2026-03-01 08:00:00', '2026-03-01 08:30:00', 9403, @q_m_9402_2);
CALL sp_start_maintenance(@q_m_9402_2, '2026-03-01 09:00:00', 9403);
CALL sp_complete_maintenance(@q_m_9402_2, '2026-03-03 09:00:00', 9403, 'repaired');

CALL sp_create_maintenance_order(9403, 'rework', 'QTEST M1 needs_rework work order', '2026-02-16 08:00:00', '2026-02-16 09:00:00', 9403, @q_m_9403_1);
CALL sp_start_maintenance(@q_m_9403_1, '2026-02-17 08:00:00', 9403);
CALL sp_complete_maintenance(@q_m_9403_1, '2026-02-18 08:00:00', 9403, 'needs_rework');

CALL sp_install_component(9404, 9401, 'QTEST-A-LEFT', '2026-04-01 08:00:00', 'QTEST current replacement on A left', 9401, @q_i_9404_a1);
CALL sp_install_component(9411, 9402, 'QTEST-B-ENG', '2026-05-01 08:00:00', 'QTEST current replacement on B engine', 9406, @q_i_9411_b1);

CALL sp_create_maintenance_order(9406, 'corrective', 'QTEST M3 irreparable work order', '2026-04-01 08:00:00', '2026-04-01 09:00:00', 9403, @q_m_9406_1);
CALL sp_start_maintenance(@q_m_9406_1, '2026-04-05 09:00:00', 9403);
CALL sp_complete_irreparable_and_retire(@q_m_9406_1, '2026-04-06 09:00:00', '2026-04-06 09:30:00', 'QTEST irreparable retirement', 9404, 'QTEST same transaction irreparable retirement', @q_r_9406);

CALL sp_install_component(9407, 9403, 'QTEST-C-NOSE', '2026-02-01 08:00:00', 'QTEST normal retirement installation', 9401, @q_i_9407_c1);
CALL sp_remove_component(@q_i_9407_c1, '2026-03-01 08:00:00', 'QTEST remove before normal retirement', 9402, 'available');
CALL sp_retire_component(9407, '2026-06-01 09:00:00', 'QTEST normal service retirement', 9404, NULL, 'QTEST normal retirement for analysis', @q_r_9407);

CALL sp_create_maintenance_order(9408, 'corrective', 'QTEST M2 open backlog work order', '2026-07-20 08:00:00', '2026-07-20 08:30:00', 9403, @q_m_9408_1);

CALL sp_create_maintenance_order(9409, 'overhaul', 'QTEST M2 in_progress backlog work order', '2026-07-24 08:00:00', '2026-07-24 09:00:00', 9403, @q_m_9409_1);
CALL sp_start_maintenance(@q_m_9409_1, '2026-07-25 08:00:00', 9403);

CALL sp_create_maintenance_order(9410, 'inspection', 'QTEST M2 cancelled and released work order', '2026-07-10 08:00:00', '2026-07-10 09:00:00', 9403, @q_m_9410_1);
CALL sp_cancel_maintenance(@q_m_9410_1, 'QTEST fault not reproduced', 9403);
CALL sp_release_maintenance_pending(9410, '2026-07-11 09:00:00', 'QTEST release after cancelled inspection', 'QTEST component cleared by deterministic inspection', 9405, 'QTEST release event for operator statistics', @q_rel_9410);

UPDATE operator_user
SET is_active = FALSE
WHERE operator_id = 9406;

INSERT INTO flight_log (aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark) VALUES
  (9401, 'QTEST-F-A-BEFORE', 'training', '2026-01-05 10:00:00', '2026-01-05 11:00:00', 'Before QTEST component installation.'),
  (9401, 'QTEST-F-A-IN-1', 'training', '2026-01-15 10:00:00', '2026-01-15 12:00:00', 'Inside first A interval.'),
  (9401, 'QTEST-F-A-BOUND', 'test', '2026-01-20 10:00:00', '2026-01-20 12:00:00', 'Boundary flight ending exactly at one removal time.'),
  (9401, 'QTEST-F-A-IN-2', 'test', '2026-02-10 08:00:00', '2026-02-10 10:00:00', 'Inside first A interval before removal.'),
  (9401, 'QTEST-F-A-GAP', 'training', '2026-02-11 10:00:00', '2026-02-11 11:00:00', 'After first removal and before current install.'),
  (9401, 'QTEST-F-A-ACTIVE-1', 'training', '2026-05-10 10:00:00', '2026-05-10 11:00:00', 'Inside active A interval.'),
  (9401, 'QTEST-F-A-ACTIVE-2', 'transport', '2026-07-01 10:00:00', '2026-07-01 13:00:00', 'Inside active A interval.'),
  (9402, 'QTEST-F-B-IN', 'transport', '2026-03-10 09:00:00', '2026-03-10 10:30:00', 'Inside B interval for QTEST-C-M1-MULTI.'),
  (9402, 'QTEST-F-B-GAP', 'training', '2026-04-15 09:00:00', '2026-04-15 10:00:00', 'Between B engine installations.'),
  (9402, 'QTEST-F-B-ACTIVE', 'transport', '2026-06-10 09:00:00', '2026-06-10 11:00:00', 'Inside current B engine interval.'),
  (9403, 'QTEST-F-C-IN', 'test', '2026-02-15 09:00:00', '2026-02-15 10:00:00', 'Inside closed C intervals.'),
  (9403, 'QTEST-F-C-GAP', 'training', '2026-04-10 09:00:00', '2026-04-10 10:00:00', 'After all C installations.');

SELECT 'QTEST fixture prepared' AS fixture_status,
       @q_i_9401_a1 AS q_i_9401_a1,
       @q_i_9401_b1 AS q_i_9401_b1,
       @q_i_9401_a2 AS q_i_9401_a2,
       @q_m_9401_1 AS q_m_9401_1,
       @q_r_9406 AS q_r_9406,
       @q_r_9407 AS q_r_9407;

SELECT 'aircraft' AS table_name, COUNT(*) AS qtest_rows FROM aircraft WHERE aircraft_no LIKE 'QTEST-%'
UNION ALL SELECT 'component_model', COUNT(*) FROM component_model WHERE model_code LIKE 'QTEST-%'
UNION ALL SELECT 'operator_user', COUNT(*) FROM operator_user WHERE operator_no LIKE 'QTEST-%'
UNION ALL SELECT 'component', COUNT(*) FROM component WHERE component_no LIKE 'QTEST-%'
UNION ALL SELECT 'installation_record', COUNT(*) FROM installation_record WHERE position_code LIKE 'QTEST-%'
UNION ALL SELECT 'maintenance_record', COUNT(*) FROM maintenance_record WHERE fault_description LIKE 'QTEST%'
UNION ALL SELECT 'maintenance_release_record', COUNT(*) FROM maintenance_release_record WHERE release_reason LIKE 'QTEST%'
UNION ALL SELECT 'flight_log', COUNT(*) FROM flight_log WHERE mission_no LIKE 'QTEST-%'
UNION ALL SELECT 'retirement_record', COUNT(*) FROM retirement_record WHERE reason LIKE 'QTEST%';
