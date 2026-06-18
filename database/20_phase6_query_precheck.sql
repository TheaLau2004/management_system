-- Phase 6 complex query precheck.
-- Read-only checks for aviation_maintenance_stage4_test only.
-- Execution requirement:
-- Run with the MySQL client's default stop-on-error behavior.
-- Do not use mysql --force or any continue-on-error option.
-- If the target-database guard fails, stop immediately and do not execute later statements.
-- Execute 21_phase6_query_fixture.sql only after all preconditions are OK.

SELECT DATABASE() AS current_database;
SELECT VERSION() AS mysql_version;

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

SELECT
  CASE WHEN COUNT(*) = 9 THEN 'OK' ELSE 'PRECONDITION_FAILED' END AS core_table_check,
  COUNT(*) AS existing_count
FROM information_schema.tables
WHERE table_schema = DATABASE()
  AND table_name IN (
    'aircraft',
    'component_model',
    'component',
    'installation_record',
    'maintenance_record',
    'maintenance_release_record',
    'flight_log',
    'retirement_record',
    'operator_user'
  );

SELECT
  CASE WHEN COUNT(*) = 42 THEN 'OK' ELSE 'PRECONDITION_FAILED' END AS required_column_check,
  COUNT(*) AS existing_count
FROM information_schema.columns
WHERE table_schema = DATABASE()
  AND CONCAT(table_name, '.', column_name) IN (
    'aircraft.aircraft_id', 'aircraft.aircraft_no', 'aircraft.aircraft_model', 'aircraft.service_status',
    'component_model.model_id', 'component_model.model_code', 'component_model.model_name', 'component_model.category',
    'component_model.design_life_hours', 'component_model.maintenance_interval_hours',
    'component.component_id', 'component.component_no', 'component.model_id', 'component.batch_no',
    'component.inbound_at', 'component.current_status',
    'installation_record.installation_id', 'installation_record.component_id', 'installation_record.aircraft_id',
    'installation_record.position_code', 'installation_record.installed_at', 'installation_record.removed_at',
    'installation_record.installed_by', 'installation_record.removed_by',
    'maintenance_record.maintenance_id', 'maintenance_record.component_id', 'maintenance_record.maintenance_type',
    'maintenance_record.status', 'maintenance_record.result', 'maintenance_record.created_at',
    'maintenance_record.sent_at', 'maintenance_record.started_at', 'maintenance_record.completed_at',
    'maintenance_record.responsible_by',
    'maintenance_release_record.release_id', 'maintenance_release_record.component_id', 'maintenance_release_record.released_at',
    'flight_log.flight_id', 'flight_log.aircraft_id', 'flight_log.takeoff_time', 'flight_log.landing_time',
    'retirement_record.retirement_id'
  );

SELECT 'phase4 generated columns' AS check_name,
       CASE WHEN COUNT(*) = 4 THEN 'OK' ELSE 'PRECONDITION_FAILED' END AS check_result,
       COUNT(*) AS existing_count
FROM information_schema.columns
WHERE table_schema = DATABASE()
  AND table_name IN ('installation_record', 'maintenance_record')
  AND column_name IN (
    'active_component_id',
    'active_aircraft_id',
    'active_position_code',
    'active_maintenance_component_id'
  );

SELECT 'phase4 triggers' AS check_name,
       CASE WHEN COUNT(*) = 17 THEN 'OK' ELSE 'PRECONDITION_FAILED' END AS check_result,
       COUNT(*) AS existing_count
FROM information_schema.triggers
WHERE trigger_schema = DATABASE()
  AND trigger_name LIKE 'trg_phase4_%';

SELECT 'phase4 lifecycle procedures' AS check_name,
       CASE WHEN COUNT(*) = 10 THEN 'OK' ELSE 'PRECONDITION_FAILED' END AS check_result,
       COUNT(*) AS existing_count
FROM information_schema.routines
WHERE routine_schema = DATABASE()
  AND routine_type = 'PROCEDURE'
  AND routine_name IN (
    'sp_install_component',
    'sp_remove_component',
    'sp_replace_component',
    'sp_create_maintenance_order',
    'sp_start_maintenance',
    'sp_complete_maintenance',
    'sp_cancel_maintenance',
    'sp_complete_irreparable_and_retire',
    'sp_release_maintenance_pending',
    'sp_retire_component'
  );

SELECT 'QTEST reserved aircraft range is free' AS check_name, COUNT(*) AS used_count
FROM aircraft
WHERE aircraft_id BETWEEN 9401 AND 9410 OR aircraft_no LIKE 'QTEST-%';

SELECT 'QTEST reserved model range is free' AS check_name, COUNT(*) AS used_count
FROM component_model
WHERE model_id BETWEEN 9401 AND 9410 OR model_code LIKE 'QTEST-%';

SELECT 'QTEST reserved operator range is free' AS check_name, COUNT(*) AS used_count
FROM operator_user
WHERE operator_id BETWEEN 9401 AND 9410 OR operator_no LIKE 'QTEST-%';

SELECT 'QTEST reserved component range is free' AS check_name, COUNT(*) AS used_count
FROM component
WHERE component_id BETWEEN 9401 AND 9450 OR component_no LIKE 'QTEST-%';

SELECT 'QTEST reserved installation data is free' AS check_name, COUNT(*) AS used_count
FROM installation_record
WHERE position_code LIKE 'QTEST-%';

SELECT 'QTEST reserved maintenance data is free' AS check_name, COUNT(*) AS used_count
FROM maintenance_record
WHERE fault_description LIKE 'QTEST%';

SELECT 'QTEST reserved release data is free' AS check_name, COUNT(*) AS used_count
FROM maintenance_release_record
WHERE release_reason LIKE 'QTEST%' OR check_conclusion LIKE 'QTEST%';

SELECT 'QTEST reserved flight data is free' AS check_name, COUNT(*) AS used_count
FROM flight_log
WHERE mission_no LIKE 'QTEST-%';

SELECT 'QTEST reserved retirement data is free' AS check_name, COUNT(*) AS used_count
FROM retirement_record
WHERE reason LIKE 'QTEST%';

SELECT 'phase6 views status' AS check_name,
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'PRECONDITION_FAILED' END AS check_result,
       COUNT(*) AS existing_view_count
FROM information_schema.views
WHERE table_schema = DATABASE()
  AND table_name LIKE 'v_phase6_%';

SELECT 'no separated project data tables' AS check_name,
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'PRECONDITION_FAILED' END AS check_result,
       COUNT(*) AS existing_count
FROM information_schema.tables
WHERE table_schema = DATABASE()
  AND table_name IN (
    'airfoil',
    'airfoil_coordinate',
    'airfoil_polar_condition',
    'airfoil_polar_point',
    'component_model_airfoil',
    'naca_import_batch'
  );

SET @phase6_precondition_failed = (
  SELECT
    CASE WHEN
      (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name IN ('aircraft','component_model','component','installation_record','maintenance_record','maintenance_release_record','flight_log','retirement_record','operator_user')) = 9
      AND (SELECT COUNT(*) FROM information_schema.columns
           WHERE table_schema = DATABASE()
             AND CONCAT(table_name, '.', column_name) IN (
               'aircraft.aircraft_id', 'aircraft.aircraft_no', 'aircraft.aircraft_model', 'aircraft.service_status',
               'component_model.model_id', 'component_model.model_code', 'component_model.model_name', 'component_model.category',
               'component_model.design_life_hours', 'component_model.maintenance_interval_hours',
               'component.component_id', 'component.component_no', 'component.model_id', 'component.batch_no',
               'component.inbound_at', 'component.current_status',
               'installation_record.installation_id', 'installation_record.component_id', 'installation_record.aircraft_id',
               'installation_record.position_code', 'installation_record.installed_at', 'installation_record.removed_at',
               'installation_record.installed_by', 'installation_record.removed_by',
               'maintenance_record.maintenance_id', 'maintenance_record.component_id', 'maintenance_record.maintenance_type',
               'maintenance_record.status', 'maintenance_record.result', 'maintenance_record.created_at',
               'maintenance_record.sent_at', 'maintenance_record.started_at', 'maintenance_record.completed_at',
               'maintenance_record.responsible_by',
               'maintenance_release_record.release_id', 'maintenance_release_record.component_id', 'maintenance_release_record.released_at',
               'flight_log.flight_id', 'flight_log.aircraft_id', 'flight_log.takeoff_time', 'flight_log.landing_time',
               'retirement_record.retirement_id'
             )) = 42
      AND (SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name IN ('installation_record','maintenance_record') AND column_name IN ('active_component_id','active_aircraft_id','active_position_code','active_maintenance_component_id')) = 4
      AND (SELECT COUNT(*) FROM information_schema.triggers WHERE trigger_schema = DATABASE() AND trigger_name LIKE 'trg_phase4_%') = 17
      AND (SELECT COUNT(*) FROM information_schema.routines WHERE routine_schema = DATABASE() AND routine_type = 'PROCEDURE' AND routine_name IN ('sp_install_component','sp_remove_component','sp_replace_component','sp_create_maintenance_order','sp_start_maintenance','sp_complete_maintenance','sp_cancel_maintenance','sp_complete_irreparable_and_retire','sp_release_maintenance_pending','sp_retire_component')) = 10
      AND (SELECT COUNT(*) FROM aircraft WHERE aircraft_id BETWEEN 9401 AND 9410 OR aircraft_no LIKE 'QTEST-%') = 0
      AND (SELECT COUNT(*) FROM component_model WHERE model_id BETWEEN 9401 AND 9410 OR model_code LIKE 'QTEST-%') = 0
      AND (SELECT COUNT(*) FROM operator_user WHERE operator_id BETWEEN 9401 AND 9410 OR operator_no LIKE 'QTEST-%') = 0
      AND (SELECT COUNT(*) FROM component WHERE component_id BETWEEN 9401 AND 9450 OR component_no LIKE 'QTEST-%') = 0
      AND (SELECT COUNT(*) FROM installation_record WHERE position_code LIKE 'QTEST-%') = 0
      AND (SELECT COUNT(*) FROM maintenance_record WHERE fault_description LIKE 'QTEST%') = 0
      AND (SELECT COUNT(*) FROM maintenance_release_record WHERE release_reason LIKE 'QTEST%' OR check_conclusion LIKE 'QTEST%') = 0
      AND (SELECT COUNT(*) FROM flight_log WHERE mission_no LIKE 'QTEST-%') = 0
      AND (SELECT COUNT(*) FROM retirement_record WHERE reason LIKE 'QTEST%') = 0
      AND (SELECT COUNT(*) FROM information_schema.views WHERE table_schema = DATABASE() AND table_name LIKE 'v_phase6_%') = 0
      AND (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name IN ('airfoil','airfoil_coordinate','airfoil_polar_condition','airfoil_polar_point','component_model_airfoil','naca_import_batch')) = 0
    THEN 0 ELSE 1 END
);

SET @phase6_precondition_sql = IF(
  @phase6_precondition_failed = 0,
  'SELECT ''PHASE6_PRECHECK_OK'' AS phase6_precheck_result',
  'SELECT * FROM phase6_precondition_failed'
);
PREPARE phase6_precondition_stmt FROM @phase6_precondition_sql;
EXECUTE phase6_precondition_stmt;
DEALLOCATE PREPARE phase6_precondition_stmt;
SET @phase6_precondition_failed = NULL;
SET @phase6_precondition_sql = NULL;
