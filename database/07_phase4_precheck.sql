-- 阶段 4 Step A：只读预检查脚本。
-- 不创建对象，不修改数据，不选择固定业务库。
-- 执行前由人工选择目标库：
--   USE aviation_maintenance_stage4_test;
--   USE aviation_maintenance;

SELECT DATABASE() AS target_database;
SELECT VERSION() AS mysql_version;

SELECT CASE
  WHEN DATABASE() IN (
    'aviation_maintenance_stage4_test',
    'aviation_maintenance'
  ) THEN 'ALLOWED_TARGET'
  ELSE 'STOP_WRONG_DATABASE'
END AS target_database_check;

SELECT CASE
  WHEN DATABASE() = 'aviation_maintenance_stage4_test'
  THEN 'TEST_TARGET_OK'
  ELSE 'STOP_NOT_STAGE4_TEST_DATABASE'
END AS step_b_test_target_check;

-- Step B 测试阶段必须看到 step_b_test_target_check = TEST_TARGET_OK 才能继续执行 08-16。
-- 正式库迁移属于单独部署动作，必须另行人工确认，不得因为 target_database_check = ALLOWED_TARGET 就直接执行测试脚本。

-- 1. 阶段 3 核心表确认。
SELECT required.table_name,
       CASE WHEN actual.table_name IS NULL THEN 'MISSING' ELSE 'OK' END AS check_result
FROM (
  SELECT 'aircraft' AS table_name UNION ALL
  SELECT 'component_model' UNION ALL
  SELECT 'component' UNION ALL
  SELECT 'operator_user' UNION ALL
  SELECT 'installation_record' UNION ALL
  SELECT 'maintenance_record' UNION ALL
  SELECT 'maintenance_release_record' UNION ALL
  SELECT 'flight_log' UNION ALL
  SELECT 'retirement_record'
) AS required
LEFT JOIN information_schema.tables AS actual
  ON actual.table_schema = DATABASE()
 AND actual.table_name = required.table_name
ORDER BY required.table_name;

-- 2. 阶段 4 生成列确认。若已有对象，Step B 必须停止并人工 SHOW CREATE 比对。
SELECT expected.table_name,
       expected.column_name,
       CASE WHEN actual.column_name IS NULL THEN 'MISSING' ELSE 'EXISTS_STOP_AND_REVIEW' END AS check_result,
       actual.generation_expression
FROM (
  SELECT 'installation_record' AS table_name, 'active_component_id' AS column_name UNION ALL
  SELECT 'installation_record', 'active_aircraft_id' UNION ALL
  SELECT 'installation_record', 'active_position_code' UNION ALL
  SELECT 'maintenance_record', 'active_maintenance_component_id'
) AS expected
LEFT JOIN information_schema.columns AS actual
  ON actual.table_schema = DATABASE()
 AND actual.table_name = expected.table_name
 AND actual.column_name = expected.column_name
ORDER BY expected.table_name, expected.column_name;

-- 3. 阶段 4 索引确认。
SELECT expected.table_name,
       expected.index_name,
       CASE WHEN actual.index_name IS NULL THEN 'MISSING' ELSE 'EXISTS_STOP_AND_REVIEW' END AS check_result
FROM (
  SELECT 'installation_record' AS table_name, 'uk_installation_active_component' AS index_name UNION ALL
  SELECT 'installation_record', 'uk_installation_active_aircraft_position' UNION ALL
  SELECT 'installation_record', 'idx_installation_component_period' UNION ALL
  SELECT 'installation_record', 'idx_installation_aircraft_position_period' UNION ALL
  SELECT 'maintenance_record', 'uk_maintenance_active_component'
) AS expected
LEFT JOIN (
  SELECT DISTINCT table_name, index_name
  FROM information_schema.statistics
  WHERE table_schema = DATABASE()
) AS actual
  ON actual.table_name = expected.table_name
 AND actual.index_name = expected.index_name
ORDER BY expected.table_name, expected.index_name;

-- 4. 阶段 4 触发器确认。任何 EXISTS 都表示不能盲目继续执行安装脚本。
SELECT expected.trigger_name,
       CASE WHEN actual.trigger_name IS NULL THEN 'MISSING' ELSE 'EXISTS_STOP_AND_REVIEW' END AS check_result,
       actual.event_object_table,
       actual.action_timing,
       actual.event_manipulation
FROM (
  SELECT 'trg_phase4_component_bu_guard' AS trigger_name UNION ALL
  SELECT 'trg_phase4_component_bd_no_delete' UNION ALL
  SELECT 'trg_phase4_installation_bi_rules' UNION ALL
  SELECT 'trg_phase4_installation_bu_rules' UNION ALL
  SELECT 'trg_phase4_installation_bd_no_delete' UNION ALL
  SELECT 'trg_phase4_maintenance_bi_rules' UNION ALL
  SELECT 'trg_phase4_maintenance_bu_rules' UNION ALL
  SELECT 'trg_phase4_maintenance_bd_no_delete' UNION ALL
  SELECT 'trg_phase4_release_bi_rules' UNION ALL
  SELECT 'trg_phase4_release_bu_no_update' UNION ALL
  SELECT 'trg_phase4_release_bd_no_delete' UNION ALL
  SELECT 'trg_phase4_retirement_bi_rules' UNION ALL
  SELECT 'trg_phase4_retirement_bu_no_update' UNION ALL
  SELECT 'trg_phase4_retirement_bd_no_delete' UNION ALL
  SELECT 'trg_phase4_flight_bi_rules' UNION ALL
  SELECT 'trg_phase4_flight_bu_guard' UNION ALL
  SELECT 'trg_phase4_flight_bd_no_delete'
) AS expected
LEFT JOIN information_schema.triggers AS actual
  ON actual.trigger_schema = DATABASE()
 AND actual.trigger_name = expected.trigger_name
ORDER BY expected.trigger_name;

-- 5. 阶段 4 过程确认。使用完整过程清单，不用前缀模糊匹配。
SELECT expected.routine_name,
       CASE WHEN actual.routine_name IS NULL THEN 'MISSING' ELSE 'EXISTS_STOP_AND_REVIEW' END AS check_result,
       actual.routine_type,
       actual.security_type
FROM (
  SELECT 'sp_phase4_reset_guards' AS routine_name UNION ALL
  SELECT 'sp_phase4_assert_active_operator' UNION ALL
  SELECT 'sp_install_component' UNION ALL
  SELECT 'sp_remove_component' UNION ALL
  SELECT 'sp_replace_component' UNION ALL
  SELECT 'sp_create_maintenance_order' UNION ALL
  SELECT 'sp_start_maintenance' UNION ALL
  SELECT 'sp_complete_maintenance' UNION ALL
  SELECT 'sp_cancel_maintenance' UNION ALL
  SELECT 'sp_complete_irreparable_and_retire' UNION ALL
  SELECT 'sp_release_maintenance_pending' UNION ALL
  SELECT 'sp_retire_component'
) AS expected
LEFT JOIN information_schema.routines AS actual
  ON actual.routine_schema = DATABASE()
 AND actual.routine_name = expected.routine_name
ORDER BY expected.routine_name;

-- 6. 执行前数据一致性检查，期望返回 0 行或 anomaly_count = 0。
SELECT 'active component installation duplicate' AS check_name, component_id, COUNT(*) AS active_count
FROM installation_record
WHERE removed_at IS NULL
GROUP BY component_id
HAVING COUNT(*) > 1;

SELECT 'active aircraft position duplicate' AS check_name, aircraft_id, position_code, COUNT(*) AS active_count
FROM installation_record
WHERE removed_at IS NULL
GROUP BY aircraft_id, position_code
HAVING COUNT(*) > 1;

SELECT 'component installation interval overlap' AS check_name,
       a.installation_id AS first_installation_id,
       b.installation_id AS second_installation_id,
       a.component_id
FROM installation_record AS a
JOIN installation_record AS b
  ON a.component_id = b.component_id
 AND a.installation_id < b.installation_id
 AND a.installed_at < COALESCE(b.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
 AND b.installed_at < COALESCE(a.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME));

SELECT 'aircraft position interval overlap' AS check_name,
       a.installation_id AS first_installation_id,
       b.installation_id AS second_installation_id,
       a.aircraft_id,
       a.position_code
FROM installation_record AS a
JOIN installation_record AS b
  ON a.aircraft_id = b.aircraft_id
 AND a.position_code = b.position_code
 AND a.installation_id < b.installation_id
 AND a.installed_at < COALESCE(b.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
 AND b.installed_at < COALESCE(a.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME));

SELECT 'active maintenance duplicate' AS check_name, component_id, COUNT(*) AS active_maintenance_count
FROM maintenance_record
WHERE status IN ('open', 'in_progress')
GROUP BY component_id
HAVING COUNT(*) > 1;

SELECT 'retired component with active maintenance' AS check_name, c.component_id, m.maintenance_id, m.status
FROM component AS c
JOIN maintenance_record AS m ON m.component_id = c.component_id
WHERE c.current_status = 'retired'
  AND m.status IN ('open', 'in_progress');

SELECT 'illegal flight partial overlap' AS check_name, ir.installation_id, fl.flight_id
FROM installation_record AS ir
JOIN flight_log AS fl ON fl.aircraft_id = ir.aircraft_id
WHERE ir.installed_at < fl.landing_time
  AND fl.takeoff_time < COALESCE(ir.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
  AND NOT (
    ir.installed_at <= fl.takeoff_time
    AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  );
