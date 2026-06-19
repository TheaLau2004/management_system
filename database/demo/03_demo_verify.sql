-- 阶段 8.2.7：demo 库只读验收。
-- 本文件只执行 USE、WITH 和 SELECT，不修改任何数据或数据库对象。
-- 预期所有 exact_check 的 check_status 均为 OK，所有 anomaly_count 均为 0。

USE aviation_maintenance_demo;

SELECT DATABASE() AS current_database,
       CASE WHEN DATABASE() = 'aviation_maintenance_demo'
            THEN 'ALLOWED_TARGET' ELSE 'STOP_WRONG_DATABASE' END AS target_database_check;

-- 基础数量与对象数量。
SELECT 'aircraft_count' AS check_name, 3 AS expected_value,
       COUNT(*) AS actual_value,
       IF(COUNT(*) = 3, 'OK', 'MISMATCH') AS check_status
FROM aircraft
UNION ALL
SELECT 'component_model_count', 5, COUNT(*), IF(COUNT(*) = 5, 'OK', 'MISMATCH')
FROM component_model
UNION ALL
SELECT 'operator_count', 6, COUNT(*), IF(COUNT(*) = 6, 'OK', 'MISMATCH')
FROM operator_user
UNION ALL
SELECT 'component_count', 13, COUNT(*), IF(COUNT(*) = 13, 'OK', 'MISMATCH')
FROM component
UNION ALL
SELECT 'installation_count', 17, COUNT(*), IF(COUNT(*) = 17, 'OK', 'MISMATCH')
FROM installation_record
UNION ALL
SELECT 'flight_count', 14, COUNT(*), IF(COUNT(*) = 14, 'OK', 'MISMATCH')
FROM flight_log
UNION ALL
SELECT 'maintenance_count', 11, COUNT(*), IF(COUNT(*) = 11, 'OK', 'MISMATCH')
FROM maintenance_record
UNION ALL
SELECT 'release_count', 1, COUNT(*), IF(COUNT(*) = 1, 'OK', 'MISMATCH')
FROM maintenance_release_record
UNION ALL
SELECT 'retirement_count', 3, COUNT(*), IF(COUNT(*) = 3, 'OK', 'MISMATCH')
FROM retirement_record;

SELECT 'core_table_count' AS object_check,
       COUNT(*) AS actual_count
FROM information_schema.tables
WHERE table_schema = 'aviation_maintenance_demo'
  AND table_name IN (
    'aircraft', 'component_model', 'operator_user', 'component',
    'installation_record', 'maintenance_record', 'maintenance_release_record',
    'flight_log', 'retirement_record'
  )
UNION ALL
SELECT 'trigger_count', COUNT(*)
FROM information_schema.triggers
WHERE trigger_schema = 'aviation_maintenance_demo'
UNION ALL
SELECT 'procedure_count', COUNT(*)
FROM information_schema.routines
WHERE routine_schema = 'aviation_maintenance_demo'
  AND routine_type = 'PROCEDURE';

-- 五种部件状态均应存在；精确分布为 2/5/2/1/3。
SELECT current_status, COUNT(*) AS component_count
FROM component
GROUP BY current_status
ORDER BY FIELD(
  current_status,
  'available', 'installed', 'maintenance_pending', 'under_maintenance', 'retired'
);

SELECT 'available_count' AS check_name, 2 AS expected_value, COUNT(*) AS actual_value,
       IF(COUNT(*) = 2, 'OK', 'MISMATCH') AS check_status
FROM component WHERE current_status = 'available'
UNION ALL
SELECT 'installed_count', 5, COUNT(*), IF(COUNT(*) = 5, 'OK', 'MISMATCH')
FROM component WHERE current_status = 'installed'
UNION ALL
SELECT 'maintenance_pending_count', 2, COUNT(*), IF(COUNT(*) = 2, 'OK', 'MISMATCH')
FROM component WHERE current_status = 'maintenance_pending'
UNION ALL
SELECT 'under_maintenance_count', 1, COUNT(*), IF(COUNT(*) = 1, 'OK', 'MISMATCH')
FROM component WHERE current_status = 'under_maintenance'
UNION ALL
SELECT 'retired_component_count', 3, COUNT(*), IF(COUNT(*) = 3, 'OK', 'MISMATCH')
FROM component WHERE current_status = 'retired';

-- DEMO-AC-01 快照装配清单和寿命比例。
WITH current_assembly AS (
  SELECT ir.installation_id, ir.component_id, ir.aircraft_id,
         ir.position_code, ir.installed_at
  FROM installation_record ir
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  WHERE a.aircraft_no = 'DEMO-AC-01'
    AND ir.installed_at <= '2026-08-01 00:00:00'
    AND (ir.removed_at IS NULL OR '2026-08-01 00:00:00' < ir.removed_at)
),
lifetime_flight AS (
  SELECT ir.component_id,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS flight_hours
  FROM installation_record ir
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND fl.landing_time <= '2026-08-01 00:00:00'
  GROUP BY ir.component_id
),
actual_assembly AS (
  SELECT c.component_no, ca.position_code, cm.model_code,
         COALESCE(lf.flight_hours, 0) AS lifetime_flight_hours,
         cm.design_life_hours,
         ROUND(COALESCE(lf.flight_hours, 0) / NULLIF(cm.design_life_hours, 0), 4) AS actual_ratio
  FROM current_assembly ca
  JOIN component c ON c.component_id = ca.component_id
  JOIN component_model cm ON cm.model_id = c.model_id
  LEFT JOIN lifetime_flight lf ON lf.component_id = c.component_id
),
expected_assembly AS (
  SELECT 'DEMO-C-HYD-001' AS component_no, CAST(0.6000 AS DECIMAL(10,4)) AS expected_ratio
  UNION ALL SELECT 'DEMO-C-AVN-001', CAST(0.8000 AS DECIMAL(10,4))
  UNION ALL SELECT 'DEMO-C-LDG-001', CAST(0.4000 AS DECIMAL(10,4))
  UNION ALL SELECT 'DEMO-C-CTRL-001', CAST(0.4000 AS DECIMAL(10,4))
  UNION ALL SELECT 'DEMO-C-FUEL-002', CAST(0.0800 AS DECIMAL(10,4))
)
SELECT ea.component_no, aa.position_code, aa.model_code,
       aa.lifetime_flight_hours, aa.design_life_hours,
       ea.expected_ratio,
       aa.actual_ratio,
       IF(
         aa.actual_ratio IS NOT NULL
         AND ABS(aa.actual_ratio - ea.expected_ratio) < 0.0001,
         'OK',
         'MISMATCH'
       ) AS check_status
FROM expected_assembly ea
LEFT JOIN actual_assembly aa ON aa.component_no = ea.component_no
ORDER BY ea.component_no;

SELECT 'demo_ac01_current_assembly' AS check_name, 5 AS expected_value,
       COUNT(*) AS actual_value,
       IF(COUNT(*) = 5, 'OK', 'MISMATCH') AS check_status
FROM installation_record ir
JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
WHERE a.aircraft_no = 'DEMO-AC-01'
  AND ir.installed_at <= '2026-08-01 00:00:00'
  AND (ir.removed_at IS NULL OR '2026-08-01 00:00:00' < ir.removed_at);

-- 主生命周期事件数、飞行小时和寿命比例。
WITH target AS (
  SELECT component_id FROM component WHERE component_no = 'DEMO-C-HYD-001'
),
event_count AS (
  SELECT 1 AS event_count
  UNION ALL SELECT COUNT(*) FROM installation_record WHERE component_id = (SELECT component_id FROM target)
  UNION ALL SELECT COUNT(*) FROM installation_record WHERE component_id = (SELECT component_id FROM target) AND removed_at IS NOT NULL
  UNION ALL SELECT COUNT(*) FROM maintenance_record WHERE component_id = (SELECT component_id FROM target)
  UNION ALL SELECT COUNT(*) FROM maintenance_record WHERE component_id = (SELECT component_id FROM target) AND started_at IS NOT NULL
  UNION ALL SELECT COUNT(*) FROM maintenance_record WHERE component_id = (SELECT component_id FROM target) AND completed_at IS NOT NULL
  UNION ALL SELECT COUNT(*) FROM maintenance_release_record WHERE component_id = (SELECT component_id FROM target)
  UNION ALL SELECT COUNT(*) FROM retirement_record WHERE component_id = (SELECT component_id FROM target)
),
eligible_flights AS (
  SELECT DISTINCT fl.flight_id,
         TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time) / 60.0 AS flight_hours
  FROM target t
  JOIN installation_record ir ON ir.component_id = t.component_id
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND fl.landing_time <= '2026-08-01 00:00:00'
),
metrics AS (
  SELECT (SELECT SUM(event_count) FROM event_count) AS lifecycle_event_count,
         (SELECT SUM(flight_hours) FROM eligible_flights) AS flight_hours,
         cm.design_life_hours,
         ROUND(
           (SELECT SUM(flight_hours) FROM eligible_flights)
           / NULLIF(cm.design_life_hours, 0),
           4
         ) AS life_usage_ratio
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE c.component_no = 'DEMO-C-HYD-001'
)
SELECT 'hyd001_lifecycle_event_minimum' AS check_name,
       CAST(10.0000 AS DECIMAL(12,4)) AS expected_value,
       CAST(lifecycle_event_count AS DECIMAL(12,4)) AS actual_value,
       IF(lifecycle_event_count >= 10, 'OK', 'MISMATCH') AS check_status
FROM metrics
UNION ALL
SELECT 'hyd001_flight_hours',
       CAST(96.0000 AS DECIMAL(12,4)),
       CAST(flight_hours AS DECIMAL(12,4)),
       IF(ABS(flight_hours - 96.0) < 0.01, 'OK', 'MISMATCH')
FROM metrics
UNION ALL
SELECT 'hyd001_life_usage_ratio',
       CAST(0.6000 AS DECIMAL(12,4)),
       CAST(life_usage_ratio AS DECIMAL(12,4)),
       IF(ABS(life_usage_ratio - 0.6000) < 0.0001, 'OK', 'MISMATCH')
FROM metrics;

-- 维修状态与结果分布。
SELECT status, COALESCE(result, '(null)') AS result, COUNT(*) AS work_order_count
FROM maintenance_record
GROUP BY status, result
ORDER BY status, result;

SELECT cm.model_code,
       SUM(mr.status = 'completed') AS completed_count,
       SUM(mr.result = 'repaired') AS repaired_count,
       SUM(mr.result = 'needs_rework') AS needs_rework_count,
       SUM(mr.result = 'irreparable') AS irreparable_count
FROM component_model cm
JOIN component c ON c.model_id = cm.model_id
LEFT JOIN maintenance_record mr ON mr.component_id = c.component_id
GROUP BY cm.model_id, cm.model_code
ORDER BY cm.model_code;

-- backlog 预期固定为 open、in_progress、missing_order 各一项。
WITH active_work AS (
  SELECT component_id, status
  FROM maintenance_record
  WHERE status IN ('open', 'in_progress')
),
backlog AS (
  SELECT c.component_no, 'missing_order' AS backlog_type
  FROM component c
  WHERE c.current_status = 'maintenance_pending'
    AND NOT EXISTS (
      SELECT 1 FROM active_work aw WHERE aw.component_id = c.component_id
    )
  UNION ALL
  SELECT c.component_no, aw.status
  FROM active_work aw
  JOIN component c ON c.component_id = aw.component_id
)
SELECT component_no, backlog_type
FROM backlog
ORDER BY component_no;

WITH active_work AS (
  SELECT component_id, status
  FROM maintenance_record
  WHERE status IN ('open', 'in_progress')
),
backlog AS (
  SELECT c.component_id
  FROM component c
  WHERE c.current_status = 'maintenance_pending'
    AND NOT EXISTS (
      SELECT 1 FROM active_work aw WHERE aw.component_id = c.component_id
    )
  UNION ALL
  SELECT component_id FROM active_work
)
SELECT 'backlog_count' AS check_name, 3 AS expected_value, COUNT(*) AS actual_value,
       IF(COUNT(*) = 3, 'OK', 'MISMATCH') AS check_status
FROM backlog;

-- 退役来源和飞行使用情况。
WITH retirement_flight AS (
  SELECT rr.retirement_id, rr.component_id,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS flight_hours
  FROM retirement_record rr
  LEFT JOIN installation_record ir ON ir.component_id = rr.component_id
  LEFT JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND fl.landing_time <= rr.retired_at
  GROUP BY rr.retirement_id, rr.component_id
)
SELECT c.component_no, rr.retired_at, rr.reason,
       rr.source_maintenance_id, rf.flight_hours
FROM retirement_record rr
JOIN component c ON c.component_id = rr.component_id
JOIN retirement_flight rf ON rf.retirement_id = rr.retirement_id
ORDER BY rr.retired_at;

-- 前缀与一致性异常：所有 anomaly_count 预期为 0。
SELECT 'non_demo_business_code' AS anomaly_name,
       (
         (SELECT COUNT(*) FROM aircraft WHERE aircraft_no NOT LIKE 'DEMO-%')
         + (SELECT COUNT(*) FROM component_model WHERE model_code NOT LIKE 'DEMO-%')
         + (SELECT COUNT(*) FROM component WHERE component_no NOT LIKE 'DEMO-%')
         + (SELECT COUNT(*) FROM operator_user WHERE operator_no NOT LIKE 'OP-DEMO-%')
         + (SELECT COUNT(*) FROM flight_log WHERE mission_no NOT LIKE 'DEMO-%')
       ) AS anomaly_count
UNION ALL
SELECT 'forbidden_test_prefix',
       (
         (SELECT COUNT(*) FROM aircraft WHERE aircraft_no REGEXP '^(APITEST|P4TEST|QTEST)')
         + (SELECT COUNT(*) FROM component_model WHERE model_code REGEXP '^(APITEST|P4TEST|QTEST)')
         + (SELECT COUNT(*) FROM component WHERE component_no REGEXP '^(APITEST|P4TEST|QTEST)')
         + (SELECT COUNT(*) FROM operator_user WHERE operator_no REGEXP '^(APITEST|P4TEST|QTEST)')
         + (SELECT COUNT(*) FROM flight_log WHERE mission_no REGEXP '^(APITEST|P4TEST|QTEST)')
       )
UNION ALL
SELECT 'installed_without_active_installation', COUNT(*)
FROM component c
WHERE c.current_status = 'installed'
  AND NOT EXISTS (
    SELECT 1 FROM installation_record ir
    WHERE ir.component_id = c.component_id AND ir.removed_at IS NULL
  )
UNION ALL
SELECT 'active_installation_status_mismatch', COUNT(*)
FROM installation_record ir
JOIN component c ON c.component_id = ir.component_id
WHERE ir.removed_at IS NULL AND c.current_status <> 'installed'
UNION ALL
SELECT 'retired_without_retirement_record', COUNT(*)
FROM component c
WHERE c.current_status = 'retired'
  AND NOT EXISTS (
    SELECT 1 FROM retirement_record rr WHERE rr.component_id = c.component_id
  )
UNION ALL
SELECT 'retirement_record_status_mismatch', COUNT(*)
FROM retirement_record rr
JOIN component c ON c.component_id = rr.component_id
WHERE c.current_status <> 'retired'
UNION ALL
SELECT 'retired_with_active_maintenance', COUNT(*)
FROM component c
JOIN maintenance_record mr ON mr.component_id = c.component_id
WHERE c.current_status = 'retired' AND mr.status IN ('open', 'in_progress')
UNION ALL
SELECT 'irreparable_retirement_source_invalid', COUNT(*)
FROM retirement_record rr
JOIN maintenance_record mr ON mr.maintenance_id = rr.source_maintenance_id
WHERE mr.component_id <> rr.component_id
   OR mr.status <> 'completed'
   OR mr.result <> 'irreparable'
UNION ALL
SELECT 'flight_partial_installation_overlap', COUNT(*)
FROM flight_log fl
JOIN installation_record ir
  ON ir.aircraft_id = fl.aircraft_id
 AND ir.installed_at < fl.landing_time
 AND fl.takeoff_time < COALESCE(ir.removed_at, '9999-12-31 23:59:59')
WHERE NOT (
  ir.installed_at <= fl.takeoff_time
  AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
);
