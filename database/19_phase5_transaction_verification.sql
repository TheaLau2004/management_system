-- Phase 5 transaction verification.
-- Expected result: every automatic anomaly_count = 0.
-- All target checks verify existence, exact quantity, and critical fields.
-- Execution requirement:
-- Run with the MySQL client's default stop-on-error behavior.
-- Do not use mysql --force or any continue-on-error option.
-- If the target-database guard fails, stop immediately and do not execute later statements.
-- Run this file only after TX01-TX08 have been executed and their expected-failure
-- calls have been recorded separately.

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

-- Fixture existence and quantity.
SELECT 'P5TEST aircraft count' AS check_name,
       CASE WHEN COUNT(*) = 3 THEN 0 ELSE 1 END AS anomaly_count
FROM aircraft
WHERE aircraft_id BETWEEN 9301 AND 9303
  AND aircraft_no LIKE 'P5TEST-%';

SELECT 'P5TEST model count' AS check_name,
       CASE WHEN COUNT(*) = 1 THEN 0 ELSE 1 END AS anomaly_count
FROM component_model
WHERE model_id = 9301
  AND model_code = 'P5TEST-MODEL-A';

SELECT 'P5TEST operator count' AS check_name,
       CASE WHEN COUNT(*) = 5 THEN 0 ELSE 1 END AS anomaly_count
FROM operator_user
WHERE operator_id IN (9301, 9302, 9303, 9304, 9309)
  AND operator_no LIKE 'P5TEST-%';

SELECT 'P5TEST component count' AS check_name,
       CASE WHEN COUNT(*) = 11 THEN 0 ELSE 1 END AS anomaly_count
FROM component
WHERE component_id BETWEEN 9301 AND 9311
  AND component_no LIKE 'P5TEST-%';

SELECT 'P5TEST installation target count' AS check_name,
       CASE WHEN COUNT(*) = 5 THEN 0 ELSE 1 END AS anomaly_count
FROM installation_record
WHERE position_code IN (
  'P5TEST-TX01-POS',
  'P5TEST-TX02-POS',
  'P5TEST-TX02-NEW-OWN-POS',
  'P5TEST-TX04-POS'
);

SELECT 'P5TEST maintenance target count' AS check_name,
       CASE WHEN COUNT(*) = 4 THEN 0 ELSE 1 END AS anomaly_count
FROM maintenance_record
WHERE component_id IN (9308, 9309, 9310, 9311)
  AND fault_description LIKE 'P5TEST TX%';

SELECT 'P5TEST retirement target count' AS check_name,
       CASE WHEN COUNT(*) = 2 THEN 0 ELSE 1 END AS anomaly_count
FROM retirement_record
WHERE component_id IN (9306, 9308)
  AND reason LIKE 'P5TEST TX%';

-- TX01: replacement success invariants.
SELECT 'TX01 old installation closed with complete removal fields' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            ir.removed_at = '2026-07-04 08:00:00'
            AND ir.removed_by = 9302
            AND ir.remove_reason = 'P5TEST TX01 replacement removal'
            AND c.current_status = 'maintenance_pending'
          ) = 1
         THEN 0 ELSE 1
       END AS anomaly_count
FROM installation_record ir
JOIN component c ON c.component_id = ir.component_id
WHERE ir.component_id = 9301
  AND ir.position_code = 'P5TEST-TX01-POS';

SELECT 'TX01 new installation active and new component installed' AS check_name,
       CASE
         WHEN (SELECT COUNT(*) FROM component WHERE component_id = 9302 AND current_status = 'installed') = 1
          AND (
            SELECT COUNT(*)
            FROM installation_record
            WHERE component_id = 9302
              AND aircraft_id = 9301
              AND position_code = 'P5TEST-TX01-POS'
              AND installed_at = '2026-07-04 08:00:00'
              AND install_reason = 'P5TEST TX01 replacement install'
              AND installed_by = 9301
              AND removed_at IS NULL
          ) = 1
         THEN 0 ELSE 1
       END AS anomaly_count;

SELECT 'TX01 aircraft position has exactly one active installation' AS check_name,
       CASE WHEN COUNT(*) = 1 THEN 0 ELSE 1 END AS anomaly_count
FROM installation_record
WHERE aircraft_id = 9301
  AND position_code = 'P5TEST-TX01-POS'
  AND removed_at IS NULL;

-- TX02: replacement failure no-side-effect invariants.
SELECT 'TX02 old installation still active after failed replace' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            ir.removed_at IS NULL
            AND ir.removed_by IS NULL
            AND ir.remove_reason IS NULL
            AND ir.installed_at = '2026-07-02 09:00:00'
            AND ir.install_reason = 'P5TEST TX02 old install'
            AND c.current_status = 'installed'
          ) = 1
         THEN 0 ELSE 1
       END AS anomaly_count
FROM installation_record ir
JOIN component c ON c.component_id = ir.component_id
WHERE ir.component_id = 9303
  AND ir.position_code = 'P5TEST-TX02-POS';

SELECT 'TX02 failed replacement created no competing new installation' AS check_name,
       CASE WHEN COUNT(*) = 0 THEN 0 ELSE 1 END AS anomaly_count
FROM installation_record
WHERE component_id = 9305
  AND position_code = 'P5TEST-TX02-POS';

SELECT 'TX02 existing unavailable new component install unchanged' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            ir.aircraft_id = 9302
            AND ir.position_code = 'P5TEST-TX02-NEW-OWN-POS'
            AND ir.installed_at = '2026-07-02 09:10:00'
            AND ir.removed_at IS NULL
            AND c.current_status = 'installed'
          ) = 1
         THEN 0 ELSE 1
       END AS anomaly_count
FROM installation_record ir
JOIN component c ON c.component_id = ir.component_id
WHERE ir.component_id = 9305
  AND ir.position_code = 'P5TEST-TX02-NEW-OWN-POS';

-- TX03: normal retirement success.
SELECT 'TX03 retired component has one complete retirement record' AS check_name,
       CASE
         WHEN (SELECT COUNT(*) FROM component WHERE component_id = 9306 AND current_status = 'retired') = 1
          AND (
            SELECT COUNT(*)
            FROM retirement_record
            WHERE component_id = 9306
              AND retired_at = '2026-07-04 10:00:00'
              AND reason = 'P5TEST TX03 normal retirement'
              AND approved_by = 9304
              AND source_maintenance_id IS NULL
          ) = 1
         THEN 0 ELSE 1
       END AS anomaly_count;

SELECT 'TX03 retired component has no active installation or maintenance' AS check_name,
       CASE
         WHEN (
           SELECT COUNT(*) FROM installation_record WHERE component_id = 9306 AND removed_at IS NULL
         ) = 0
          AND (
           SELECT COUNT(*) FROM maintenance_record WHERE component_id = 9306 AND status IN ('open', 'in_progress')
         ) = 0
         THEN 0 ELSE 1
       END AS anomaly_count;

-- TX04: installed component retirement failure no-side-effect invariants.
SELECT 'TX04 installed component still installed after failed retire' AS check_name,
       CASE
         WHEN (SELECT COUNT(*) FROM component WHERE component_id = 9307 AND current_status = 'installed') = 1
          AND (
            SELECT COUNT(*)
            FROM installation_record
            WHERE component_id = 9307
              AND aircraft_id = 9303
              AND position_code = 'P5TEST-TX04-POS'
              AND installed_at = '2026-07-02 10:00:00'
              AND install_reason = 'P5TEST TX04 installed component'
              AND installed_by = 9301
              AND removed_at IS NULL
          ) = 1
          AND (SELECT COUNT(*) FROM retirement_record WHERE component_id = 9307) = 0
         THEN 0 ELSE 1
       END AS anomaly_count;

-- TX05: irreparable completion and retirement success.
SELECT 'TX05 maintenance completed irreparable and component retired' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            mr.status = 'completed'
            AND mr.result = 'irreparable'
            AND mr.started_at = '2026-07-03 09:00:00'
            AND mr.completed_at = '2026-07-04 12:00:00'
            AND c.current_status = 'retired'
          ) = 1
         THEN 0 ELSE 1
       END AS anomaly_count
FROM maintenance_record mr
JOIN component c ON c.component_id = mr.component_id
WHERE mr.component_id = 9308
  AND mr.fault_description = 'P5TEST TX05 irreparable work order';

SELECT 'TX05 retirement linked to source maintenance' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            mr.component_id = 9308
            AND mr.status = 'completed'
            AND mr.result = 'irreparable'
            AND rr.retired_at = '2026-07-04 12:10:00'
            AND rr.reason = 'P5TEST TX05 irreparable retirement'
            AND rr.approved_by = 9304
          ) = 1
          AND (SELECT COUNT(*) FROM installation_record WHERE component_id = 9308 AND removed_at IS NULL) = 0
          AND (SELECT COUNT(*) FROM maintenance_record WHERE component_id = 9308 AND status IN ('open', 'in_progress')) = 0
         THEN 0 ELSE 1
       END AS anomaly_count
FROM retirement_record rr
JOIN maintenance_record mr ON mr.maintenance_id = rr.source_maintenance_id
WHERE rr.component_id = 9308;

-- TX06: repaired maintenance completion success.
SELECT 'TX06 repaired completion makes component available and no active maintenance' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            mr.status = 'completed'
            AND mr.result = 'repaired'
            AND mr.started_at = '2026-07-03 09:20:00'
            AND mr.completed_at = '2026-07-04 13:00:00'
            AND c.current_status = 'available'
          ) = 1
          AND (SELECT COUNT(*) FROM maintenance_record WHERE component_id = 9309 AND status IN ('open', 'in_progress')) = 0
         THEN 0 ELSE 1
       END AS anomaly_count
FROM maintenance_record mr
JOIN component c ON c.component_id = mr.component_id
WHERE mr.component_id = 9309
  AND mr.fault_description = 'P5TEST TX06 repaired work order';

-- TX07: needs_rework completion success.
SELECT 'TX07 needs_rework leaves component maintenance_pending without active maintenance' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            mr.status = 'completed'
            AND mr.result = 'needs_rework'
            AND mr.started_at = '2026-07-03 09:40:00'
            AND mr.completed_at = '2026-07-04 14:00:00'
            AND c.current_status = 'maintenance_pending'
          ) = 1
          AND (SELECT COUNT(*) FROM maintenance_record WHERE component_id = 9310 AND status IN ('open', 'in_progress')) = 0
          AND (SELECT COUNT(*) FROM maintenance_record WHERE component_id = 9310 AND maintenance_type = 'rework' AND status IN ('open', 'in_progress')) = 0
         THEN 0 ELSE 1
       END AS anomaly_count
FROM maintenance_record mr
JOIN component c ON c.component_id = mr.component_id
WHERE mr.component_id = 9310
  AND mr.fault_description = 'P5TEST TX07 needs rework work order';

-- TX08: failed maintenance completion no-side-effect invariants.
SELECT 'TX08 failed completion left order in_progress and component under_maintenance' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            mr.status = 'in_progress'
            AND mr.result IS NULL
            AND mr.started_at = '2026-07-03 10:00:00'
            AND mr.completed_at IS NULL
            AND c.current_status = 'under_maintenance'
          ) = 1
          AND (SELECT COUNT(*) FROM maintenance_record WHERE component_id = 9311) = 1
         THEN 0 ELSE 1
       END AS anomaly_count
FROM maintenance_record mr
JOIN component c ON c.component_id = mr.component_id
WHERE mr.component_id = 9311
  AND mr.fault_description = 'P5TEST TX08 failure rollback work order';

SELECT 'TX08 failure left no release or retirement residue' AS check_name,
       CASE
         WHEN (SELECT COUNT(*) FROM maintenance_release_record WHERE component_id = 9311) = 0
          AND (SELECT COUNT(*) FROM retirement_record WHERE component_id = 9311) = 0
         THEN 0 ELSE 1
       END AS anomaly_count;

-- General transaction consistency checks.
SELECT 'P5 active installation component status consistency' AS check_name,
       CASE WHEN COUNT(*) = 0 THEN 0 ELSE 1 END AS anomaly_count
FROM installation_record ir
JOIN component c ON c.component_id = ir.component_id
WHERE ir.position_code LIKE 'P5TEST-%'
  AND ir.removed_at IS NULL
  AND c.current_status <> 'installed';

SELECT 'P5 installed status has active installation' AS check_name,
       CASE WHEN COUNT(*) = 0 THEN 0 ELSE 1 END AS anomaly_count
FROM component c
WHERE c.component_no LIKE 'P5TEST-%'
  AND c.current_status = 'installed'
  AND NOT EXISTS (
    SELECT 1 FROM installation_record ir
    WHERE ir.component_id = c.component_id
      AND ir.removed_at IS NULL
  );

SELECT 'P5 retired components have retirement records' AS check_name,
       CASE WHEN COUNT(*) = 0 THEN 0 ELSE 1 END AS anomaly_count
FROM component c
WHERE c.component_no LIKE 'P5TEST-%'
  AND c.current_status = 'retired'
  AND NOT EXISTS (
    SELECT 1 FROM retirement_record rr
    WHERE rr.component_id = c.component_id
  );

SELECT 'P5 retired components have no active installation or maintenance' AS check_name,
       CASE WHEN COUNT(*) = 0 THEN 0 ELSE 1 END AS anomaly_count
FROM component c
WHERE c.component_no LIKE 'P5TEST-%'
  AND c.current_status = 'retired'
  AND (
    EXISTS (
      SELECT 1 FROM installation_record ir
      WHERE ir.component_id = c.component_id
        AND ir.removed_at IS NULL
    )
    OR EXISTS (
      SELECT 1 FROM maintenance_record mr
      WHERE mr.component_id = c.component_id
        AND mr.status IN ('open', 'in_progress')
    )
  );
