-- Phase 5 transaction precheck.
-- Scope: read-only checks for aviation_maintenance_stage4_test only.
-- Execution requirement:
-- Run with the MySQL client's default stop-on-error behavior.
-- Do not use mysql --force or any continue-on-error option.
-- If the target-database guard fails, stop immediately and do not execute later statements.

SELECT DATABASE() AS current_database;
SELECT VERSION() AS mysql_version;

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

SELECT
  CASE
    WHEN COUNT(*) = 9 THEN 'OK'
    ELSE 'MISSING_OBJECTS'
  END AS core_table_check,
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
    'retirement_record',
    'flight_log',
    'operator_user'
  );

SELECT table_name,
       CASE WHEN COUNT(*) = 1 THEN 'OK' ELSE 'MISSING' END AS check_result
FROM information_schema.tables
WHERE table_schema = DATABASE()
  AND table_name IN (
    'aircraft',
    'component_model',
    'component',
    'installation_record',
    'maintenance_record',
    'maintenance_release_record',
    'retirement_record',
    'flight_log',
    'operator_user'
  )
GROUP BY table_name
ORDER BY table_name;

SELECT
  CASE
    WHEN COUNT(*) = 4
     AND SUM(routine_type = 'PROCEDURE') = 4
     AND SUM(security_type = 'DEFINER') = 4
    THEN 'OK'
    ELSE 'MISSING_OR_INVALID'
  END AS transaction_routine_check,
  COUNT(*) AS existing_count
FROM information_schema.routines
WHERE routine_schema = DATABASE()
  AND routine_name IN (
    'sp_replace_component',
    'sp_retire_component',
    'sp_complete_irreparable_and_retire',
    'sp_complete_maintenance'
  );

SELECT routine_name,
       CASE WHEN COUNT(*) = 1 THEN 'OK' ELSE 'MISSING' END AS check_result,
       MAX(routine_type) AS routine_type,
       MAX(security_type) AS security_type
FROM information_schema.routines
WHERE routine_schema = DATABASE()
  AND routine_name IN (
    'sp_replace_component',
    'sp_retire_component',
    'sp_complete_irreparable_and_retire',
    'sp_complete_maintenance'
  )
GROUP BY routine_name
ORDER BY routine_name;

SELECT 'P5TEST reserved aircraft range is free' AS check_name,
       COUNT(*) AS used_count
FROM aircraft
WHERE aircraft_id BETWEEN 9301 AND 9309
   OR aircraft_no LIKE 'P5TEST-%';

SELECT 'P5TEST reserved component model range is free' AS check_name,
       COUNT(*) AS used_count
FROM component_model
WHERE model_id BETWEEN 9301 AND 9309
   OR model_code LIKE 'P5TEST-%';

SELECT 'P5TEST reserved operator range is free' AS check_name,
       COUNT(*) AS used_count
FROM operator_user
WHERE operator_id BETWEEN 9301 AND 9309
   OR operator_no LIKE 'P5TEST-%';

SELECT 'P5TEST reserved component range is free' AS check_name,
       COUNT(*) AS used_count
FROM component
WHERE component_id BETWEEN 9301 AND 9350
   OR component_no LIKE 'P5TEST-%';

SELECT 'P5TEST reserved installation range is free' AS check_name,
       COUNT(*) AS used_count
FROM installation_record
WHERE installation_id BETWEEN 9301 AND 9399
   OR position_code LIKE 'P5TEST-%';

SELECT 'P5TEST reserved maintenance range is free' AS check_name,
       COUNT(*) AS used_count
FROM maintenance_record
WHERE maintenance_id BETWEEN 9301 AND 9399
   OR fault_description LIKE 'P5TEST-%';

SELECT 'P5TEST reserved retirement range is free' AS check_name,
       COUNT(*) AS used_count
FROM retirement_record
WHERE retirement_id BETWEEN 9301 AND 9399
   OR reason LIKE 'P5TEST-%';

SELECT 'core phase4 generated columns' AS check_name,
       CASE WHEN COUNT(*) = 4 THEN 'OK' ELSE 'MISSING_OR_INVALID' END AS check_result,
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

SELECT 'core phase4 triggers' AS check_name,
       CASE WHEN COUNT(*) = 17 THEN 'OK' ELSE 'MISSING_OR_INVALID' END AS check_result,
       COUNT(*) AS existing_count
FROM information_schema.triggers
WHERE trigger_schema = DATABASE()
  AND trigger_name LIKE 'trg_phase4_%';
