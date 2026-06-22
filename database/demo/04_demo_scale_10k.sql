-- Phase 8.6: deterministic 10k-level demo scale dataset.
-- Run after database/demo/02_demo_seed.sql.
-- This script never deletes or updates the original DEMO-* quick-fill samples.
-- Generated rows use the DEMO-SCALE-* prefix and are synthetic course-project data.
-- Run with the MySQL client's default stop-on-error behavior. Do not use --force.

USE aviation_maintenance_demo;

-- 0. Target and prerequisite guards.
SELECT DATABASE() AS current_database;
SET @scale_target_ok = DATABASE() = 'aviation_maintenance_demo';
SET @scale_base_seed_ok =
  EXISTS (SELECT 1 FROM aircraft WHERE aircraft_no = 'DEMO-AC-01')
  AND EXISTS (SELECT 1 FROM component WHERE component_no = 'DEMO-C-HYD-001')
  AND EXISTS (SELECT 1 FROM operator_user WHERE operator_no = 'OP-DEMO-001');

SET @scale_guard_sql = IF(
  @scale_target_ok AND @scale_base_seed_ok,
  'SELECT ''TARGET_AND_BASE_SEED_OK'' AS scale_guard_result',
  'SELECT * FROM phase86_stop_wrong_target_or_missing_base_seed'
);
PREPARE scale_guard_stmt FROM @scale_guard_sql;
EXECUTE scale_guard_stmt;
DEALLOCATE PREPARE scale_guard_stmt;

-- 1. Idempotence guard. A complete prior run is accepted and skipped; partial data stops the script.
SET @scale_aircraft_existing = (
  SELECT COUNT(*) FROM aircraft WHERE aircraft_no LIKE 'DEMO-SCALE-AC-%'
);
SET @scale_model_existing = (
  SELECT COUNT(*) FROM component_model WHERE model_code LIKE 'DEMO-SCALE-MODEL-%'
);
SET @scale_operator_existing = (
  SELECT COUNT(*) FROM operator_user WHERE operator_no LIKE 'DEMO-SCALE-OP-%'
);
SET @scale_component_existing = (
  SELECT COUNT(*) FROM component WHERE component_no LIKE 'DEMO-SCALE-C-%'
);
SET @scale_installation_existing = (
  SELECT COUNT(*)
  FROM installation_record ir
  JOIN component c ON c.component_id = ir.component_id
  WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
);
SET @scale_maintenance_existing = (
  SELECT COUNT(*)
  FROM maintenance_record mr
  JOIN component c ON c.component_id = mr.component_id
  WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
);
SET @scale_retirement_existing = (
  SELECT COUNT(*)
  FROM retirement_record rr
  JOIN component c ON c.component_id = rr.component_id
  WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
);
SET @scale_flight_existing = (
  SELECT COUNT(*) FROM flight_log WHERE mission_no LIKE 'DEMO-SCALE-FLT-%'
);

SET @scale_existing_total =
  @scale_aircraft_existing + @scale_model_existing + @scale_operator_existing
  + @scale_component_existing + @scale_installation_existing
  + @scale_maintenance_existing + @scale_retirement_existing + @scale_flight_existing;

SET @scale_existing_complete =
  @scale_aircraft_existing = 30
  AND @scale_model_existing = 40
  AND @scale_operator_existing = 20
  AND @scale_component_existing = 1500
  AND @scale_installation_existing = 2500
  AND @scale_maintenance_existing = 1500
  AND @scale_retirement_existing = 300
  AND @scale_flight_existing = 4500;

SET @scale_guard_sql = IF(
  @scale_existing_total = 0 OR @scale_existing_complete,
  'SELECT ''SCALE_DATA_EMPTY_OR_COMPLETE'' AS idempotence_guard_result',
  'SELECT * FROM phase86_partial_scale_data_requires_demo_rebuild'
);
PREPARE scale_guard_stmt FROM @scale_guard_sql;
EXECUTE scale_guard_stmt;
DEALLOCATE PREPARE scale_guard_stmt;
SET @scale_should_insert = IF(@scale_existing_total = 0, 1, 0);

-- MySQL 8.x sequence used by all set-based inserts.
SET @scale_previous_cte_depth = @@SESSION.cte_max_recursion_depth;
SET SESSION cte_max_recursion_depth = 6000;

DROP TEMPORARY TABLE IF EXISTS tmp_demo_scale_seq;
CREATE TEMPORARY TABLE tmp_demo_scale_seq (
  n INT UNSIGNED NOT NULL,
  PRIMARY KEY (n)
) ENGINE=InnoDB;

INSERT INTO tmp_demo_scale_seq (n)
WITH RECURSIVE seq AS (
  SELECT 1 AS n
  UNION ALL
  SELECT n + 1 FROM seq WHERE n < 4500
)
SELECT n FROM seq;

START TRANSACTION;

-- 2. Scale aircraft: 30 in-service aircraft.
INSERT INTO aircraft (aircraft_no, aircraft_model, service_status, created_at)
SELECT CONCAT('DEMO-SCALE-AC-', LPAD(s.n, 3, '0')),
       CONCAT('ScaleFleet A', 200 + MOD(s.n - 1, 3)),
       'in_service',
       TIMESTAMP('2023-01-01 08:00:00') + INTERVAL s.n MINUTE
FROM tmp_demo_scale_seq s
WHERE s.n <= 30 AND @scale_should_insert = 1;

-- 3. Scale component models: 40 models across all five supported categories.
INSERT INTO component_model (
  model_code, model_name, category, design_life_hours,
  maintenance_interval_hours, description
)
SELECT CONCAT('DEMO-SCALE-MODEL-', LPAD(s.n, 3, '0')),
       CONCAT('规模化演示部件型号 ', LPAD(s.n, 3, '0')),
       ELT(MOD(s.n - 1, 5) + 1, 'aerodynamic', 'structural', 'mechanical', 'avionics', 'hydraulic'),
       8000.00 + MOD(s.n, 8) * 1000.00,
       400.00 + MOD(s.n, 6) * 100.00,
       'DEMO-SCALE 确定性合成型号，仅用于课程项目规模与查询验证。'
FROM tmp_demo_scale_seq s
WHERE s.n <= 40 AND @scale_should_insert = 1;

-- Scale-only operators keep responsibility joins independent from OP-DEMO-001..006.
INSERT INTO operator_user (operator_no, name, role, is_active, created_at)
SELECT CONCAT('DEMO-SCALE-OP-', LPAD(s.n, 3, '0')),
       CONCAT('规模化演示操作员 ', LPAD(s.n, 3, '0')),
       ELT(MOD(s.n - 1, 4) + 1, 'line_engineer', 'maintenance_engineer', 'quality_inspector', 'maintenance_manager'),
       TRUE,
       TIMESTAMP('2023-01-01 09:00:00') + INTERVAL s.n MINUTE
FROM tmp_demo_scale_seq s
WHERE s.n <= 20 AND @scale_should_insert = 1;

-- 4. Insert 1,500 components initially as available. Final states are applied after histories exist.
INSERT INTO component (
  component_no, model_id, batch_no, manufacture_date,
  inbound_at, current_status, created_at
)
SELECT CONCAT('DEMO-SCALE-C-', LPAD(s.n, 4, '0')),
       cm.model_id,
       CONCAT('DEMO-SCALE-BATCH-', LPAD(MOD(s.n - 1, 75) + 1, 3, '0')),
       DATE('2022-01-01') + INTERVAL MOD(s.n - 1, 300) DAY,
       TIMESTAMP('2023-01-01 08:00:00') + INTERVAL MOD(s.n - 1, 180) DAY,
       'available',
       TIMESTAMP('2023-01-01 08:00:00') + INTERVAL MOD(s.n - 1, 180) DAY
FROM tmp_demo_scale_seq s
JOIN component_model cm
  ON cm.model_code = CONCAT('DEMO-SCALE-MODEL-', LPAD(MOD(s.n - 1, 40) + 1, 3, '0'))
WHERE s.n <= 1500 AND @scale_should_insert = 1;

DROP TEMPORARY TABLE IF EXISTS tmp_demo_scale_component;
CREATE TEMPORARY TABLE tmp_demo_scale_component AS
SELECT s.n, c.component_id
FROM tmp_demo_scale_seq s
JOIN component c ON c.component_no = CONCAT('DEMO-SCALE-C-', LPAD(s.n, 4, '0'))
WHERE s.n <= 1500;
ALTER TABLE tmp_demo_scale_component ADD PRIMARY KEY (n), ADD UNIQUE KEY (component_id);

DROP TEMPORARY TABLE IF EXISTS tmp_demo_scale_aircraft;
CREATE TEMPORARY TABLE tmp_demo_scale_aircraft AS
SELECT s.n, a.aircraft_id
FROM tmp_demo_scale_seq s
JOIN aircraft a ON a.aircraft_no = CONCAT('DEMO-SCALE-AC-', LPAD(s.n, 3, '0'))
WHERE s.n <= 30;
ALTER TABLE tmp_demo_scale_aircraft ADD PRIMARY KEY (n), ADD UNIQUE KEY (aircraft_id);

DROP TEMPORARY TABLE IF EXISTS tmp_demo_scale_operator;
CREATE TEMPORARY TABLE tmp_demo_scale_operator AS
SELECT s.n, ou.operator_id
FROM tmp_demo_scale_seq s
JOIN operator_user ou ON ou.operator_no = CONCAT('DEMO-SCALE-OP-', LPAD(s.n, 3, '0'))
WHERE s.n <= 20;
ALTER TABLE tmp_demo_scale_operator ADD PRIMARY KEY (n), ADD UNIQUE KEY (operator_id);

DROP TEMPORARY TABLE IF EXISTS tmp_demo_scale_operator_in;
CREATE TEMPORARY TABLE tmp_demo_scale_operator_in AS
SELECT n, operator_id
FROM tmp_demo_scale_operator;
ALTER TABLE tmp_demo_scale_operator_in ADD PRIMARY KEY (n), ADD UNIQUE KEY (operator_id);

DROP TEMPORARY TABLE IF EXISTS tmp_demo_scale_operator_out;
CREATE TEMPORARY TABLE tmp_demo_scale_operator_out AS
SELECT n, operator_id
FROM tmp_demo_scale_operator;
ALTER TABLE tmp_demo_scale_operator_out ADD PRIMARY KEY (n), ADD UNIQUE KEY (operator_id);

-- 5. First closed installation for every component (1,500 rows).
INSERT INTO installation_record (
  component_id, aircraft_id, position_code, installed_at, removed_at,
  install_reason, remove_reason, installed_by, removed_by
)
SELECT sc.component_id,
       sa.aircraft_id,
       CONCAT('DEMO-SCALE-POS-', LPAD(sc.n, 4, '0')),
       TIMESTAMP('2024-01-02 08:00:00') + INTERVAL MOD(sc.n - 1, 20) DAY,
       TIMESTAMP('2024-05-31 18:00:00') + INTERVAL MOD(sc.n - 1, 20) DAY,
       'DEMO-SCALE 首次装机，形成确定性历史安装区间。',
       'DEMO-SCALE 周期检查拆卸，形成完整关闭记录。',
       op_in.operator_id,
       op_out.operator_id
FROM tmp_demo_scale_component sc
JOIN tmp_demo_scale_aircraft sa ON sa.n = MOD(sc.n - 1, 30) + 1
JOIN tmp_demo_scale_operator_in op_in ON op_in.n = MOD(sc.n - 1, 20) + 1
JOIN tmp_demo_scale_operator_out op_out ON op_out.n = MOD(sc.n, 20) + 1
WHERE @scale_should_insert = 1;

-- A second closed interval for components 1..400 demonstrates repeated history and aircraft transfer.
INSERT INTO installation_record (
  component_id, aircraft_id, position_code, installed_at, removed_at,
  install_reason, remove_reason, installed_by, removed_by
)
SELECT sc.component_id,
       sa.aircraft_id,
       CONCAT('DEMO-SCALE-POS-', LPAD(sc.n, 4, '0')),
       TIMESTAMP('2024-07-01 08:00:00') + INTERVAL MOD(sc.n - 1, 20) DAY,
       TIMESTAMP('2024-11-30 18:00:00') + INTERVAL MOD(sc.n - 1, 20) DAY,
       'DEMO-SCALE 跨飞机转装，验证多次安装历史。',
       'DEMO-SCALE 年度维护拆卸，关闭第二段安装区间。',
       op_in.operator_id,
       op_out.operator_id
FROM tmp_demo_scale_component sc
JOIN tmp_demo_scale_aircraft sa ON sa.n = MOD(sc.n, 30) + 1
JOIN tmp_demo_scale_operator_in op_in ON op_in.n = MOD(sc.n + 1, 20) + 1
JOIN tmp_demo_scale_operator_out op_out ON op_out.n = MOD(sc.n + 2, 20) + 1
WHERE sc.n <= 400 AND @scale_should_insert = 1;

-- 6. Prepare 1,450 components for first maintenance-order insertion.
SET @phase4_inside_lifecycle_procedure = 1;
UPDATE component c
JOIN tmp_demo_scale_component sc ON sc.component_id = c.component_id
SET c.current_status = 'maintenance_pending'
WHERE sc.n <= 1450 AND @scale_should_insert = 1;

-- Every new order enters through the same open-state shape required by the insert trigger.
INSERT INTO maintenance_record (
  component_id, maintenance_type, fault_description, status, result,
  created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
)
SELECT sc.component_id,
       ELT(MOD(sc.n - 1, 5) + 1, 'scheduled', 'corrective', 'inspection', 'overhaul', 'rework'),
       CONCAT('DEMO-SCALE 确定性维修工单，部件序号 ', LPAD(sc.n, 4, '0'), '。'),
       'open', NULL,
       TIMESTAMP('2024-12-21 08:00:00') + INTERVAL MOD(sc.n - 1, 48) HOUR,
       TIMESTAMP('2024-12-21 09:00:00') + INTERVAL MOD(sc.n - 1, 48) HOUR,
       NULL, NULL, NULL,
       op.operator_id
FROM tmp_demo_scale_component sc
JOIN tmp_demo_scale_operator op ON op.n = MOD(sc.n - 1, 20) + 1
WHERE sc.n <= 1450 AND @scale_should_insert = 1;

-- 300 cancelled: 601..800 become available; 1001..1100 remain maintenance_pending.
UPDATE maintenance_record mr
JOIN tmp_demo_scale_component sc ON sc.component_id = mr.component_id
SET mr.status = 'cancelled',
    mr.cancel_reason = 'DEMO-SCALE 检查复核后取消当前工单。'
WHERE (sc.n BETWEEN 601 AND 800 OR sc.n BETWEEN 1001 AND 1100)
  AND mr.status = 'open'
  AND @scale_should_insert = 1;

-- 100 in-progress orders for components 1101..1200.
UPDATE maintenance_record mr
JOIN tmp_demo_scale_component sc ON sc.component_id = mr.component_id
SET mr.status = 'in_progress',
    mr.started_at = mr.sent_at + INTERVAL 1 HOUR
WHERE sc.n BETWEEN 1101 AND 1200
  AND mr.status = 'open'
  AND @scale_should_insert = 1;

-- Start all first orders that will become completed.
UPDATE maintenance_record mr
JOIN tmp_demo_scale_component sc ON sc.component_id = mr.component_id
SET mr.status = 'in_progress',
    mr.started_at = mr.sent_at + INTERVAL 1 HOUR
WHERE (
    sc.n BETWEEN 1 AND 600
    OR sc.n BETWEEN 801 AND 900
    OR sc.n BETWEEN 1201 AND 1450
  )
  AND mr.status = 'open'
  AND @scale_should_insert = 1;

-- Repaired and needs_rework first-order completions.
UPDATE maintenance_record mr
JOIN tmp_demo_scale_component sc ON sc.component_id = mr.component_id
SET mr.status = 'completed',
    mr.completed_at = mr.started_at + INTERVAL (4 + MOD(sc.n, 24)) HOUR,
    mr.result = CASE WHEN sc.n BETWEEN 551 AND 600 THEN 'needs_rework' ELSE 'repaired' END
WHERE (
    sc.n BETWEEN 1 AND 600
    OR sc.n BETWEEN 801 AND 900
    OR sc.n BETWEEN 1301 AND 1450
  )
  AND mr.status = 'in_progress'
  AND @scale_should_insert = 1;

-- Irreparable completion is paired with retirement later in this same transaction.
SET @phase4_inside_irreparable_retirement = 1;
UPDATE maintenance_record mr
JOIN tmp_demo_scale_component sc ON sc.component_id = mr.component_id
SET mr.status = 'completed',
    mr.completed_at = mr.started_at + INTERVAL (8 + MOD(sc.n, 24)) HOUR,
    mr.result = 'irreparable'
WHERE sc.n BETWEEN 1201 AND 1300
  AND mr.status = 'in_progress'
  AND @scale_should_insert = 1;
SET @phase4_inside_irreparable_retirement = 0;

-- needs_rework must be followed by a new rework order; 50 second orders close as repaired.
INSERT INTO maintenance_record (
  component_id, maintenance_type, fault_description, status, result,
  created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
)
SELECT sc.component_id,
       'rework',
       CONCAT('DEMO-SCALE 返修工单，承接部件序号 ', LPAD(sc.n, 4, '0'), ' 的 needs_rework 结果。'),
       'open', NULL,
       first_order.completed_at + INTERVAL 12 HOUR,
       first_order.completed_at + INTERVAL 13 HOUR,
       NULL, NULL, NULL,
       op.operator_id
FROM tmp_demo_scale_component sc
JOIN maintenance_record first_order
  ON first_order.component_id = sc.component_id
 AND first_order.status = 'completed'
 AND first_order.result = 'needs_rework'
JOIN tmp_demo_scale_operator op ON op.n = MOD(sc.n + 5, 20) + 1
WHERE sc.n BETWEEN 551 AND 600 AND @scale_should_insert = 1;

UPDATE maintenance_record mr
JOIN tmp_demo_scale_component sc ON sc.component_id = mr.component_id
SET mr.status = 'in_progress',
    mr.started_at = mr.sent_at + INTERVAL 1 HOUR
WHERE sc.n BETWEEN 551 AND 600
  AND mr.maintenance_type = 'rework'
  AND mr.status = 'open'
  AND @scale_should_insert = 1;

UPDATE maintenance_record mr
JOIN tmp_demo_scale_component sc ON sc.component_id = mr.component_id
SET mr.status = 'completed',
    mr.completed_at = mr.started_at + INTERVAL (6 + MOD(sc.n, 8)) HOUR,
    mr.result = 'repaired'
WHERE sc.n BETWEEN 551 AND 600
  AND mr.maintenance_type = 'rework'
  AND mr.status = 'in_progress'
  AND @scale_should_insert = 1;

-- Apply non-installed final states before retirement and active installation rows are added.
UPDATE component c
JOIN tmp_demo_scale_component sc ON sc.component_id = c.component_id
SET c.current_status = CASE
  WHEN sc.n BETWEEN 901 AND 1100 THEN 'maintenance_pending'
  WHEN sc.n BETWEEN 1101 AND 1200 THEN 'under_maintenance'
  WHEN sc.n BETWEEN 1201 AND 1300 THEN 'maintenance_pending'
  ELSE 'available'
END
WHERE @scale_should_insert = 1;

-- 7. Retire 300 components. First 100 reference their completed irreparable work order.
INSERT INTO retirement_record (
  component_id, source_maintenance_id, retired_at, reason, approved_by, remark
)
SELECT sc.component_id,
       CASE WHEN sc.n BETWEEN 1201 AND 1300 THEN mr.maintenance_id ELSE NULL END,
       TIMESTAMP('2025-01-10 12:00:00') + INTERVAL MOD(sc.n, 3) DAY,
       CASE
         WHEN sc.n BETWEEN 1201 AND 1300 THEN 'DEMO-SCALE 不可修复退役'
         WHEN MOD(sc.n, 2) = 0 THEN 'DEMO-SCALE 计划寿命退役'
         ELSE 'DEMO-SCALE 经济性评估退役'
       END,
       op.operator_id,
       'DEMO-SCALE 合成退役记录，用于退役原因和来源工单统计。'
FROM tmp_demo_scale_component sc
LEFT JOIN maintenance_record mr
  ON mr.component_id = sc.component_id
 AND mr.status = 'completed'
 AND mr.result = 'irreparable'
JOIN tmp_demo_scale_operator op ON op.n = MOD(sc.n - 1, 20) + 1
WHERE sc.n BETWEEN 1201 AND 1500 AND @scale_should_insert = 1;

UPDATE component c
JOIN tmp_demo_scale_component sc ON sc.component_id = c.component_id
SET c.current_status = 'retired'
WHERE sc.n BETWEEN 1201 AND 1500 AND @scale_should_insert = 1;

-- 8. Current installations for components 1..600 (600 rows); total installation rows become 2,500.
INSERT INTO installation_record (
  component_id, aircraft_id, position_code, installed_at, removed_at,
  install_reason, remove_reason, installed_by, removed_by
)
SELECT sc.component_id,
       sa.aircraft_id,
       CONCAT('DEMO-SCALE-POS-', LPAD(sc.n, 4, '0')),
       TIMESTAMP('2025-01-15 08:00:00') + INTERVAL MOD(sc.n - 1, 20) DAY,
       NULL,
       'DEMO-SCALE 维修或检查后恢复装机，形成当前安装记录。',
       NULL,
       op.operator_id,
       NULL
FROM tmp_demo_scale_component sc
JOIN tmp_demo_scale_aircraft sa ON sa.n = MOD(sc.n + 1, 30) + 1
JOIN tmp_demo_scale_operator op ON op.n = MOD(sc.n + 3, 20) + 1
WHERE sc.n <= 600 AND @scale_should_insert = 1;

UPDATE component c
JOIN tmp_demo_scale_component sc ON sc.component_id = c.component_id
SET c.current_status = 'installed'
WHERE sc.n <= 600 AND @scale_should_insert = 1;

-- 9. Flight logs: 1,500 historical flights plus 3,000 current-period flights.
-- Every flight is fully contained by matching installation intervals on its aircraft.
INSERT INTO flight_log (
  aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark
)
SELECT sa.aircraft_id,
       CONCAT('DEMO-SCALE-FLT-', LPAD(s.n, 5, '0')),
       ELT(MOD(s.n - 1, 5) + 1, 'training', 'transport', 'test', 'patrol', 'ferry'),
       CASE
         WHEN s.n <= 1500 THEN
           TIMESTAMP('2024-03-01 08:00:00')
             + INTERVAL FLOOR((s.n - 1) / 30) DAY
             + INTERVAL MOD(FLOOR((s.n - 1) / 30), 3) HOUR
         ELSE
           TIMESTAMP('2025-03-01 08:00:00')
             + INTERVAL FLOOR((s.n - 1501) / 30) DAY
             + INTERVAL MOD(FLOOR((s.n - 1501) / 30), 3) HOUR
       END,
       CASE
         WHEN s.n <= 1500 THEN
           TIMESTAMP('2024-03-01 08:00:00')
             + INTERVAL FLOOR((s.n - 1) / 30) DAY
             + INTERVAL MOD(FLOOR((s.n - 1) / 30), 3) HOUR
             + INTERVAL (60 + MOD(s.n, 5) * 15) MINUTE
         ELSE
           TIMESTAMP('2025-03-01 08:00:00')
             + INTERVAL FLOOR((s.n - 1501) / 30) DAY
             + INTERVAL MOD(FLOOR((s.n - 1501) / 30), 3) HOUR
             + INTERVAL (60 + MOD(s.n, 5) * 15) MINUTE
       END,
       'DEMO-SCALE 确定性合成飞行记录，可通过飞机和安装区间关联部件。'
FROM tmp_demo_scale_seq s
JOIN tmp_demo_scale_aircraft sa ON sa.n = MOD(s.n - 1, 30) + 1
WHERE s.n <= 4500 AND @scale_should_insert = 1;

CALL sp_phase4_reset_guards();
COMMIT;
SET SESSION cte_max_recursion_depth = @scale_previous_cte_depth;

-- 10. Generated-scale and total-table counts.
SELECT 'aircraft' AS entity_name, COUNT(*) AS total_count FROM aircraft
UNION ALL SELECT 'component_model', COUNT(*) FROM component_model
UNION ALL SELECT 'operator_user', COUNT(*) FROM operator_user
UNION ALL SELECT 'component', COUNT(*) FROM component
UNION ALL SELECT 'installation_record', COUNT(*) FROM installation_record
UNION ALL SELECT 'maintenance_record', COUNT(*) FROM maintenance_record
UNION ALL SELECT 'retirement_record', COUNT(*) FROM retirement_record
UNION ALL SELECT 'flight_log', COUNT(*) FROM flight_log;

SELECT 'scale_aircraft' AS entity_name, COUNT(*) AS scale_count
FROM aircraft WHERE aircraft_no LIKE 'DEMO-SCALE-AC-%'
UNION ALL
SELECT 'scale_component_model', COUNT(*)
FROM component_model WHERE model_code LIKE 'DEMO-SCALE-MODEL-%'
UNION ALL
SELECT 'scale_operator_user', COUNT(*)
FROM operator_user WHERE operator_no LIKE 'DEMO-SCALE-OP-%'
UNION ALL
SELECT 'scale_component', COUNT(*)
FROM component WHERE component_no LIKE 'DEMO-SCALE-C-%'
UNION ALL
SELECT 'scale_installation_record', COUNT(*)
FROM installation_record ir JOIN component c ON c.component_id = ir.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
UNION ALL
SELECT 'scale_maintenance_record', COUNT(*)
FROM maintenance_record mr JOIN component c ON c.component_id = mr.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
UNION ALL
SELECT 'scale_retirement_record', COUNT(*)
FROM retirement_record rr JOIN component c ON c.component_id = rr.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
UNION ALL
SELECT 'scale_flight_log', COUNT(*)
FROM flight_log WHERE mission_no LIKE 'DEMO-SCALE-FLT-%';

SELECT current_status, COUNT(*) AS component_count
FROM component
WHERE component_no LIKE 'DEMO-SCALE-C-%'
GROUP BY current_status
ORDER BY current_status;

SELECT status, result, COUNT(*) AS maintenance_count
FROM maintenance_record mr
JOIN component c ON c.component_id = mr.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
GROUP BY status, result
ORDER BY status, result;

-- 11. Conflict checks. Every query must return an empty result set.
SELECT component_id, COUNT(*) AS active_count
FROM installation_record
WHERE removed_at IS NULL
GROUP BY component_id
HAVING COUNT(*) > 1;

SELECT aircraft_id, position_code, COUNT(*) AS active_count
FROM installation_record
WHERE removed_at IS NULL
GROUP BY aircraft_id, position_code
HAVING COUNT(*) > 1;

SELECT c.component_no
FROM component c
JOIN retirement_record rr ON rr.component_id = c.component_id
JOIN installation_record ir ON ir.component_id = c.component_id
WHERE ir.removed_at IS NULL;

SELECT flight_id, mission_no, takeoff_time, landing_time
FROM flight_log
WHERE landing_time <= takeoff_time;

SELECT installation_id, installed_at, removed_at
FROM installation_record
WHERE removed_at IS NOT NULL AND removed_at <= installed_at;

SELECT maintenance_id, started_at, completed_at
FROM maintenance_record
WHERE completed_at IS NOT NULL
  AND started_at IS NOT NULL
  AND completed_at <= started_at;

-- State-consistency checks. Every query must return an empty result set.
SELECT c.component_no
FROM component c
WHERE c.current_status = 'installed'
  AND NOT EXISTS (
    SELECT 1 FROM installation_record ir
    WHERE ir.component_id = c.component_id AND ir.removed_at IS NULL
  );

SELECT c.component_no
FROM component c
WHERE c.current_status = 'available'
  AND EXISTS (
    SELECT 1 FROM installation_record ir
    WHERE ir.component_id = c.component_id AND ir.removed_at IS NULL
  );

SELECT c.component_no
FROM component c
WHERE c.current_status = 'available'
  AND EXISTS (
    SELECT 1 FROM maintenance_record mr
    WHERE mr.component_id = c.component_id AND mr.status IN ('open', 'in_progress')
  );

SELECT c.component_no
FROM component c
WHERE c.current_status = 'under_maintenance'
  AND NOT EXISTS (
    SELECT 1 FROM maintenance_record mr
    WHERE mr.component_id = c.component_id AND mr.status = 'in_progress'
  );

SELECT c.component_no, mr.maintenance_id, mr.status
FROM component c
JOIN maintenance_record mr ON mr.component_id = c.component_id
WHERE mr.status = 'open'
  AND c.current_status <> 'maintenance_pending';

SELECT c.component_no, mr.maintenance_id, mr.status
FROM component c
JOIN maintenance_record mr ON mr.component_id = c.component_id
WHERE mr.status = 'in_progress'
  AND c.current_status <> 'under_maintenance';

SELECT c.component_no, ir.installation_id
FROM component c
JOIN installation_record ir ON ir.component_id = c.component_id
WHERE ir.removed_at IS NULL
  AND c.current_status <> 'installed';

SELECT c.component_no
FROM component c
WHERE c.current_status = 'retired'
  AND NOT EXISTS (
    SELECT 1 FROM retirement_record rr WHERE rr.component_id = c.component_id
  );

SELECT c.component_no
FROM component c
WHERE c.current_status = 'retired'
  AND EXISTS (
    SELECT 1 FROM maintenance_record mr
    WHERE mr.component_id = c.component_id AND mr.status IN ('open', 'in_progress')
  );

-- Explicit expected-count verdicts for the scale rows.
SELECT 'scale_aircraft_count' AS check_name, 30 AS expected_value, COUNT(*) AS actual_value,
       IF(COUNT(*) = 30, 'OK', 'MISMATCH') AS check_status
FROM aircraft WHERE aircraft_no LIKE 'DEMO-SCALE-AC-%'
UNION ALL
SELECT 'scale_model_count', 40, COUNT(*), IF(COUNT(*) = 40, 'OK', 'MISMATCH')
FROM component_model WHERE model_code LIKE 'DEMO-SCALE-MODEL-%'
UNION ALL
SELECT 'scale_component_count', 1500, COUNT(*), IF(COUNT(*) = 1500, 'OK', 'MISMATCH')
FROM component WHERE component_no LIKE 'DEMO-SCALE-C-%'
UNION ALL
SELECT 'scale_installation_count', 2500, COUNT(*), IF(COUNT(*) = 2500, 'OK', 'MISMATCH')
FROM installation_record ir JOIN component c ON c.component_id = ir.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
UNION ALL
SELECT 'scale_maintenance_count', 1500, COUNT(*), IF(COUNT(*) = 1500, 'OK', 'MISMATCH')
FROM maintenance_record mr JOIN component c ON c.component_id = mr.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
UNION ALL
SELECT 'scale_retirement_count', 300, COUNT(*), IF(COUNT(*) = 300, 'OK', 'MISMATCH')
FROM retirement_record rr JOIN component c ON c.component_id = rr.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
UNION ALL
SELECT 'scale_flight_count', 4500, COUNT(*), IF(COUNT(*) = 4500, 'OK', 'MISMATCH')
FROM flight_log WHERE mission_no LIKE 'DEMO-SCALE-FLT-%';

CALL sp_phase4_reset_guards();
SET @scale_guard_sql = NULL;
SET @scale_target_ok = NULL;
SET @scale_base_seed_ok = NULL;
SET @scale_should_insert = NULL;
SET @scale_previous_cte_depth = NULL;
