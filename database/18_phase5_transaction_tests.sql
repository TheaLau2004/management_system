-- Phase 5 transaction tests.
-- Safe sections in this file prepare P5TEST fixture and execute TX01, TX03, TX05, TX06, TX07 success cases.
-- Expected-failure calls for TX02, TX04, TX08 are documented as comments and must be executed separately.
-- Execution requirement:
-- Run with the MySQL client's default stop-on-error behavior.
-- Do not use mysql --force or any continue-on-error option.
-- If the target-database guard fails, stop immediately and do not execute later statements.
-- Before running this file, confirm that every structural check in
-- 17_phase5_transaction_precheck.sql is OK and every P5TEST used_count is 0.

SELECT DATABASE() AS current_database;
SELECT
  CASE
    WHEN DATABASE() = 'aviation_maintenance_stage4_test' THEN 'ALLOWED_TARGET'
    ELSE 'STOP_WRONG_DATABASE'
  END AS target_database_check;

SET @phase5_guard_sql = IF(
  DATABASE() = 'aviation_maintenance_stage4_test',
  'SELECT ''ALLOWED_TARGET'' AS phase5_guard_result',
  'SELECT * FROM phase5_stop_wrong_database'
);
PREPARE phase5_guard_stmt FROM @phase5_guard_sql;
EXECUTE phase5_guard_stmt;
DEALLOCATE PREPARE phase5_guard_stmt;
SET @phase5_guard_sql = NULL;

-- P5TEST fixture.
INSERT INTO aircraft (aircraft_id, aircraft_no, aircraft_model, service_status, created_at) VALUES
  (9301, 'P5TEST-AC-01', 'P5 Transaction Test Aircraft A', 'in_service', '2026-07-01 08:00:00'),
  (9302, 'P5TEST-AC-02', 'P5 Transaction Test Aircraft B', 'in_service', '2026-07-01 08:05:00'),
  (9303, 'P5TEST-AC-03', 'P5 Transaction Test Aircraft C', 'in_service', '2026-07-01 08:10:00');

INSERT INTO component_model (
  model_id, model_code, model_name, category,
  design_life_hours, maintenance_interval_hours, description
) VALUES (
  9301, 'P5TEST-MODEL-A', 'P5 Transaction Component Model',
  'mechanical', 1000.00, 100.00, 'Synthetic model for phase 5 transaction tests.'
);

INSERT INTO operator_user (operator_id, operator_no, name, role, is_active, created_at) VALUES
  (9301, 'P5TEST-OP-INSTALL', 'P5 Installer', 'installer', TRUE, '2026-07-01 08:00:00'),
  (9302, 'P5TEST-OP-REMOVE', 'P5 Remover', 'remover', TRUE, '2026-07-01 08:01:00'),
  (9303, 'P5TEST-OP-MAINT', 'P5 Technician', 'technician', TRUE, '2026-07-01 08:02:00'),
  (9304, 'P5TEST-OP-APPROVE', 'P5 Approver', 'approver', TRUE, '2026-07-01 08:03:00'),
  (9309, 'P5TEST-OP-INACTIVE', 'P5 Inactive Operator', 'technician', FALSE, '2026-07-01 08:09:00');

INSERT INTO component (
  component_id, component_no, model_id, batch_no,
  manufacture_date, inbound_at, current_status, created_at
) VALUES
  (9301, 'P5TEST-CMP-TX01-OLD', 9301, 'P5-BATCH-01', '2026-06-01', '2026-07-01 09:00:00', 'available', '2026-07-01 09:00:00'),
  (9302, 'P5TEST-CMP-TX01-NEW', 9301, 'P5-BATCH-01', '2026-06-01', '2026-07-01 09:01:00', 'available', '2026-07-01 09:01:00'),
  (9303, 'P5TEST-CMP-TX02-OLD', 9301, 'P5-BATCH-02', '2026-06-01', '2026-07-01 09:02:00', 'available', '2026-07-01 09:02:00'),
  (9304, 'P5TEST-CMP-TX02-SPARE', 9301, 'P5-BATCH-02', '2026-06-01', '2026-07-01 09:03:00', 'available', '2026-07-01 09:03:00'),
  (9305, 'P5TEST-CMP-TX02-UNAVAILABLE', 9301, 'P5-BATCH-02', '2026-06-01', '2026-07-01 09:04:00', 'available', '2026-07-01 09:04:00'),
  (9306, 'P5TEST-CMP-TX03-RETIRE', 9301, 'P5-BATCH-03', '2026-06-01', '2026-07-01 09:05:00', 'available', '2026-07-01 09:05:00'),
  (9307, 'P5TEST-CMP-TX04-INSTALLED', 9301, 'P5-BATCH-04', '2026-06-01', '2026-07-01 09:06:00', 'available', '2026-07-01 09:06:00'),
  (9308, 'P5TEST-CMP-TX05-IRREP', 9301, 'P5-BATCH-05', '2026-06-01', '2026-07-01 09:07:00', 'maintenance_pending', '2026-07-01 09:07:00'),
  (9309, 'P5TEST-CMP-TX06-REPAIRED', 9301, 'P5-BATCH-06', '2026-06-01', '2026-07-01 09:08:00', 'maintenance_pending', '2026-07-01 09:08:00'),
  (9310, 'P5TEST-CMP-TX07-REWORK', 9301, 'P5-BATCH-07', '2026-06-01', '2026-07-01 09:09:00', 'maintenance_pending', '2026-07-01 09:09:00'),
  (9311, 'P5TEST-CMP-TX08-FAIL', 9301, 'P5-BATCH-08', '2026-06-01', '2026-07-01 09:10:00', 'maintenance_pending', '2026-07-01 09:10:00');

-- Prepare active installations through controlled procedure.
CALL sp_install_component(9301, 9301, 'P5TEST-TX01-POS', '2026-07-02 08:00:00', 'P5TEST TX01 old install', 9301, @tx01_old_installation_id);
CALL sp_install_component(9303, 9301, 'P5TEST-TX02-POS', '2026-07-02 09:00:00', 'P5TEST TX02 old install', 9301, @tx02_old_installation_id);
CALL sp_install_component(9305, 9302, 'P5TEST-TX02-NEW-OWN-POS', '2026-07-02 09:10:00', 'P5TEST TX02 unavailable new component own install', 9301, @tx02_new_existing_installation_id);
CALL sp_install_component(9307, 9303, 'P5TEST-TX04-POS', '2026-07-02 10:00:00', 'P5TEST TX04 installed component', 9301, @tx04_installation_id);

-- Prepare in-progress maintenance through controlled procedures.
CALL sp_create_maintenance_order(9308, 'corrective', 'P5TEST TX05 irreparable work order', '2026-07-03 08:00:00', '2026-07-03 08:10:00', 9303, @tx05_maintenance_id);
CALL sp_start_maintenance(@tx05_maintenance_id, '2026-07-03 09:00:00', 9303);

CALL sp_create_maintenance_order(9309, 'inspection', 'P5TEST TX06 repaired work order', '2026-07-03 08:20:00', '2026-07-03 08:30:00', 9303, @tx06_maintenance_id);
CALL sp_start_maintenance(@tx06_maintenance_id, '2026-07-03 09:20:00', 9303);

CALL sp_create_maintenance_order(9310, 'corrective', 'P5TEST TX07 needs rework work order', '2026-07-03 08:40:00', '2026-07-03 08:50:00', 9303, @tx07_maintenance_id);
CALL sp_start_maintenance(@tx07_maintenance_id, '2026-07-03 09:40:00', 9303);

CALL sp_create_maintenance_order(9311, 'inspection', 'P5TEST TX08 failure rollback work order', '2026-07-03 09:00:00', '2026-07-03 09:10:00', 9303, @tx08_maintenance_id);
CALL sp_start_maintenance(@tx08_maintenance_id, '2026-07-03 10:00:00', 9303);

SELECT 'P5 fixture prepared' AS test_name,
       @tx01_old_installation_id AS tx01_old_installation_id,
       @tx02_old_installation_id AS tx02_old_installation_id,
       @tx04_installation_id AS tx04_installation_id,
       @tx05_maintenance_id AS tx05_maintenance_id,
       @tx06_maintenance_id AS tx06_maintenance_id,
       @tx07_maintenance_id AS tx07_maintenance_id,
       @tx08_maintenance_id AS tx08_maintenance_id;

-- TX01: replace component success.
CALL sp_replace_component(
  @tx01_old_installation_id,
  9302,
  '2026-07-04 08:00:00',
  'P5TEST TX01 replacement removal',
  9302,
  'maintenance_pending',
  'P5TEST TX01 replacement install',
  9301,
  @tx01_new_installation_id
);

SELECT 'TX01 replace success' AS test_name,
       @tx01_old_installation_id AS old_installation_id,
       @tx01_new_installation_id AS new_installation_id;

-- TX02 expected failure rollback. Execute separately:
-- SELECT installation_id INTO @tx02_old_installation_id
-- FROM installation_record
-- WHERE component_id = 9303 AND position_code = 'P5TEST-TX02-POS' AND removed_at IS NULL;
-- CALL sp_replace_component(
--   @tx02_old_installation_id,
--   9305,
--   '2026-07-04 09:00:00',
--   'P5TEST TX02 should roll back removal',
--   9302,
--   'maintenance_pending',
--   'P5TEST TX02 should not install',
--   9301,
--   @tx02_should_not_exist
-- );

-- TX03: normal retirement success.
CALL sp_retire_component(
  9306,
  '2026-07-04 10:00:00',
  'P5TEST TX03 normal retirement',
  9304,
  NULL,
  'P5TEST TX03 transaction success',
  @tx03_retirement_id
);

SELECT 'TX03 retire success' AS test_name,
       @tx03_retirement_id AS retirement_id;

-- TX04 expected failure rollback. Execute separately:
-- CALL sp_retire_component(
--   9307,
--   '2026-07-04 11:00:00',
--   'P5TEST TX04 installed component should not retire',
--   9304,
--   NULL,
--   'P5TEST TX04 expected rollback',
--   @tx04_should_not_exist
-- );

-- TX05: irreparable completion and retirement success.
CALL sp_complete_irreparable_and_retire(
  @tx05_maintenance_id,
  '2026-07-04 12:00:00',
  '2026-07-04 12:10:00',
  'P5TEST TX05 irreparable retirement',
  9304,
  'P5TEST TX05 same transaction maintenance completion and retirement',
  @tx05_retirement_id
);

SELECT 'TX05 irreparable and retire success' AS test_name,
       @tx05_maintenance_id AS maintenance_id,
       @tx05_retirement_id AS retirement_id;

-- TX06: repaired completion success.
CALL sp_complete_maintenance(
  @tx06_maintenance_id,
  '2026-07-04 13:00:00',
  9303,
  'repaired'
);

SELECT 'TX06 repaired complete success' AS test_name,
       @tx06_maintenance_id AS maintenance_id;

-- TX07: needs_rework completion success.
CALL sp_complete_maintenance(
  @tx07_maintenance_id,
  '2026-07-04 14:00:00',
  9303,
  'needs_rework'
);

SELECT 'TX07 needs_rework complete success' AS test_name,
       @tx07_maintenance_id AS maintenance_id;

-- TX08 expected failure rollback. Execute separately:
-- SELECT maintenance_id INTO @tx08_maintenance_id
-- FROM maintenance_record
-- WHERE component_id = 9311 AND status = 'in_progress';
-- CALL sp_complete_maintenance(
--   @tx08_maintenance_id,
--   '2026-07-03 10:00:00',
--   9303,
--   'repaired'
-- );

SELECT 'phase5 executable success sections complete' AS test_name;
