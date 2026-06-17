-- 阶段 4：最终结构与一致性验收脚本。
-- 不自动选择正式库。执行前由人工选择：
--   USE aviation_maintenance_stage4_test;
--   USE aviation_maintenance;

SELECT DATABASE() AS current_database;
SELECT VERSION() AS mysql_version;

SELECT CASE
  WHEN DATABASE() IN (
    'aviation_maintenance_stage4_test',
    'aviation_maintenance'
  ) THEN 'ALLOWED_TARGET'
  ELSE 'STOP_WRONG_DATABASE'
END AS target_database_check;

-- 1. 生成列与索引。
SHOW COLUMNS FROM installation_record LIKE 'active_component_id';
SHOW COLUMNS FROM installation_record LIKE 'active_aircraft_id';
SHOW COLUMNS FROM installation_record LIKE 'active_position_code';
SHOW COLUMNS FROM maintenance_record LIKE 'active_maintenance_component_id';

SHOW INDEX FROM installation_record WHERE Key_name IN (
  'uk_installation_active_component',
  'uk_installation_active_aircraft_position',
  'idx_installation_component_period',
  'idx_installation_aircraft_position_period'
);

SHOW INDEX FROM maintenance_record WHERE Key_name = 'uk_maintenance_active_component';

-- 2. 触发器与过程。
SHOW TRIGGERS WHERE `Trigger` LIKE 'trg_phase4_%';

SHOW PROCEDURE STATUS
WHERE Db = DATABASE()
  AND Name IN (
    'sp_phase4_reset_guards',
    'sp_phase4_assert_active_operator',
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

SHOW CREATE PROCEDURE sp_complete_maintenance;
SHOW CREATE PROCEDURE sp_create_maintenance_order;
SHOW CREATE TRIGGER trg_phase4_maintenance_bi_rules;
SHOW CREATE TRIGGER trg_phase4_installation_bu_rules;
SHOW CREATE TRIGGER trg_phase4_maintenance_bu_rules;
SHOW CREATE TRIGGER trg_phase4_flight_bi_rules;

-- 3. 授权确认。若 Step B 已创建账号，由人工执行并记录：
-- 测试库账号：
-- SHOW GRANTS FOR 'aviation_app_stage4_test'@'localhost';
-- SHOW GRANTS FOR 'aviation_readonly_stage4_test'@'localhost';
-- 正式库账号：
-- SHOW GRANTS FOR 'aviation_app'@'localhost';
-- SHOW GRANTS FOR 'aviation_readonly'@'localhost';

-- 4. 当前安装一致性，期望 anomaly_count = 0。
SELECT 'A01 component has more than one active installation' AS check_name,
       COUNT(*) AS anomaly_count
FROM (
  SELECT component_id
  FROM installation_record
  WHERE removed_at IS NULL
  GROUP BY component_id
  HAVING COUNT(*) > 1
) AS x;

SELECT 'A02 aircraft position has more than one active component' AS check_name,
       COUNT(*) AS anomaly_count
FROM (
  SELECT aircraft_id, position_code
  FROM installation_record
  WHERE removed_at IS NULL
  GROUP BY aircraft_id, position_code
  HAVING COUNT(*) > 1
) AS x;

SELECT 'A03 installed status without active installation' AS check_name,
       COUNT(*) AS anomaly_count
FROM component c
LEFT JOIN installation_record ir
  ON ir.component_id = c.component_id
 AND ir.removed_at IS NULL
WHERE c.current_status = 'installed'
  AND ir.installation_id IS NULL;

SELECT 'A04 active installation but component not installed' AS check_name,
       COUNT(*) AS anomaly_count
FROM installation_record ir
JOIN component c ON c.component_id = ir.component_id
WHERE ir.removed_at IS NULL
  AND c.current_status <> 'installed';

SELECT 'A05 closed installation missing removal fields' AS check_name,
       COUNT(*) AS anomaly_count
FROM installation_record
WHERE removed_at IS NOT NULL
  AND (
    removed_by IS NULL
    OR remove_reason IS NULL
    OR TRIM(remove_reason) = ''
    OR removed_at <= installed_at
  );

SELECT 'A06 active installation identity field anomaly' AS check_name,
       COUNT(*) AS anomaly_count
FROM installation_record
WHERE removed_at IS NULL
  AND (
    component_id IS NULL
    OR aircraft_id IS NULL
    OR position_code IS NULL
    OR TRIM(position_code) = ''
    OR installed_at IS NULL
    OR installed_by IS NULL
  );

-- 5. 安装历史区间，期望 anomaly_count = 0。
SELECT 'B01 same component overlapping installation intervals' AS check_name,
       COUNT(*) AS anomaly_count
FROM installation_record a
JOIN installation_record b
  ON a.component_id = b.component_id
 AND a.installation_id < b.installation_id
 AND a.installed_at < COALESCE(b.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
 AND b.installed_at < COALESCE(a.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME));

SELECT 'B02 same aircraft position overlapping installation intervals' AS check_name,
       COUNT(*) AS anomaly_count
FROM installation_record a
JOIN installation_record b
  ON a.aircraft_id = b.aircraft_id
 AND a.position_code = b.position_code
 AND a.installation_id < b.installation_id
 AND a.installed_at < COALESCE(b.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
 AND b.installed_at < COALESCE(a.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME));

-- 6. 维修状态一致性。
SELECT 'C01 component has more than one active maintenance order' AS check_name,
       COUNT(*) AS anomaly_count
FROM (
  SELECT component_id
  FROM maintenance_record
  WHERE status IN ('open', 'in_progress')
  GROUP BY component_id
  HAVING COUNT(*) > 1
) AS x;

SELECT 'C02 under_maintenance without in_progress order' AS check_name,
       COUNT(*) AS anomaly_count
FROM component c
LEFT JOIN maintenance_record m
  ON m.component_id = c.component_id
 AND m.status = 'in_progress'
WHERE c.current_status = 'under_maintenance'
  AND m.maintenance_id IS NULL;

SELECT 'C03 in_progress order but component not under_maintenance' AS check_name,
       COUNT(*) AS anomaly_count
FROM maintenance_record m
JOIN component c ON c.component_id = m.component_id
WHERE m.status = 'in_progress'
  AND c.current_status <> 'under_maintenance';

SELECT 'C04 completed maintenance missing result or positive duration' AS check_name,
       COUNT(*) AS anomaly_count
FROM maintenance_record
WHERE status = 'completed'
  AND (
    result IS NULL
    OR completed_at IS NULL
    OR started_at IS NULL
    OR completed_at <= started_at
  );

SELECT 'C05 cancelled maintenance missing reason' AS check_name,
       COUNT(*) AS anomaly_count
FROM maintenance_record
WHERE status = 'cancelled'
  AND (
    cancel_reason IS NULL
    OR TRIM(cancel_reason) = ''
  );

SELECT 'C06 needs_rework no-auto-create immediate assertion' AS check_name,
       'Use VT09 in database/13_phase4_valid_tests.sql: immediately after sp_complete_maintenance(..., needs_rework), active maintenance count for the component must be 0.' AS manual_check;

SELECT 'C07 needs_rework rework created only by separate operation' AS check_name,
       'Use VT10 in database/13_phase4_valid_tests.sql: only after a separate sp_create_maintenance_order(..., rework, ...) call may active maintenance count become 1.' AS manual_check;

SELECT 'C08 maintenance_pending without active maintenance is manual review only' AS check_name,
       COUNT(*) AS review_count
FROM component c
LEFT JOIN maintenance_record m
  ON m.component_id = c.component_id
 AND m.status IN ('open', 'in_progress')
WHERE c.current_status = 'maintenance_pending'
  AND m.maintenance_id IS NULL;

-- C08 不是自动异常：已拆卸待建工单、取消 open 工单后待 release，均可能合法。
-- 不再使用 completed_at = created_at 这类历史模式判断 needs_rework 是否自动建单。
-- 历史数据无法可靠区分“自动创建”和“人工随后创建且时间相同”的 rework 工单。
-- 结构性证据以 SHOW CREATE PROCEDURE sp_complete_maintenance 为准：过程体内不应出现 INSERT INTO maintenance_record。

SELECT 'C09 open maintenance carries terminal fields' AS check_name,
       COUNT(*) AS anomaly_count
FROM maintenance_record
WHERE status = 'open'
  AND (
    result IS NOT NULL
    OR started_at IS NOT NULL
    OR completed_at IS NOT NULL
    OR cancel_reason IS NOT NULL
  );

SELECT 'C10 terminal maintenance field consistency' AS check_name,
       COUNT(*) AS anomaly_count
FROM maintenance_record
WHERE status IN ('in_progress', 'completed', 'cancelled')
  AND maintenance_id NOT IN (
    SELECT maintenance_id
    FROM maintenance_record
    WHERE status = 'in_progress'
      AND started_at IS NOT NULL
    UNION ALL
    SELECT maintenance_id
    FROM maintenance_record
    WHERE status = 'completed'
      AND started_at IS NOT NULL
      AND completed_at IS NOT NULL
      AND result IS NOT NULL
    UNION ALL
    SELECT maintenance_id
    FROM maintenance_record
    WHERE status = 'cancelled'
      AND cancel_reason IS NOT NULL
  );

-- C10 只能审计当前 status 与 started_at、completed_at、result、cancel_reason 等终态字段组合是否一致。
-- 因为 maintenance_record 不保存每一次状态变化历史，事后查询不能证明维修记录最初一定从 open 状态创建。
-- “新工单必须从干净 open 开始”的证据来自：
-- 1. SHOW CREATE TRIGGER trg_phase4_maintenance_bi_rules；
-- 2. SHOW CREATE PROCEDURE sp_create_maintenance_order；
-- 3. IT57-IT61 直接非法插入测试的真实拒绝结果。

SELECT 'C11 new work orders should be created as open by trigger/procedure' AS check_name,
       'Verify trg_phase4_maintenance_bi_rules, sp_create_maintenance_order SHOW CREATE output, and IT57-IT61 invalid test results' AS manual_check;

-- 7. 解除待维修时间一致性。
-- Release 只审计同一待维修周期内的事件。部件 release 后允许再次安装、
-- 再次拆卸和再次维修，因此下一次安装之后的未来生命周期事件不能反向
-- 判定早期 release 记录异常。
SELECT 'R01 release earlier than latest removal' AS check_name,
       COUNT(*) AS anomaly_count
FROM maintenance_release_record rel
WHERE EXISTS (
  SELECT 1
  FROM installation_record ir
  WHERE ir.component_id = rel.component_id
    AND ir.removed_at IS NOT NULL
    AND ir.removed_at > rel.released_at
    AND ir.removed_at < COALESCE(
      (
        SELECT MIN(next_ir.installed_at)
        FROM installation_record next_ir
        WHERE next_ir.component_id = rel.component_id
          AND next_ir.installed_at > rel.released_at
      ),
      CAST('9999-12-31 23:59:59' AS DATETIME)
    )
);

SELECT 'R02 release earlier than latest completed maintenance' AS check_name,
       COUNT(*) AS anomaly_count
FROM maintenance_release_record rel
WHERE EXISTS (
  SELECT 1
  FROM maintenance_record mr
  WHERE mr.component_id = rel.component_id
    AND mr.status = 'completed'
    AND mr.completed_at IS NOT NULL
    AND mr.completed_at > rel.released_at
    AND mr.completed_at < COALESCE(
      (
        SELECT MIN(next_ir.installed_at)
        FROM installation_record next_ir
        WHERE next_ir.component_id = rel.component_id
          AND next_ir.installed_at > rel.released_at
      ),
      CAST('9999-12-31 23:59:59' AS DATETIME)
    )
);

SELECT 'R03 release earlier than latest cancelled maintenance sent_at' AS check_name,
       COUNT(*) AS anomaly_count
FROM maintenance_release_record rel
WHERE EXISTS (
  SELECT 1
  FROM maintenance_record mr
  WHERE mr.component_id = rel.component_id
    AND mr.status = 'cancelled'
    AND mr.sent_at > rel.released_at
    AND mr.sent_at < COALESCE(
      (
        SELECT MIN(next_ir.installed_at)
        FROM installation_record next_ir
        WHERE next_ir.component_id = rel.component_id
          AND next_ir.installed_at > rel.released_at
      ),
      CAST('9999-12-31 23:59:59' AS DATETIME)
    )
);

-- 8. 退役一致性，期望 anomaly_count = 0。
SELECT 'D01 retired component without retirement record' AS check_name,
       COUNT(*) AS anomaly_count
FROM component c
LEFT JOIN retirement_record r ON r.component_id = c.component_id
WHERE c.current_status = 'retired'
  AND r.retirement_id IS NULL;

SELECT 'D02 retirement record but component not retired' AS check_name,
       COUNT(*) AS anomaly_count
FROM retirement_record r
JOIN component c ON c.component_id = r.component_id
WHERE c.current_status <> 'retired';

SELECT 'D03 retired component with active maintenance' AS check_name,
       COUNT(*) AS anomaly_count
FROM component c
JOIN maintenance_record m ON m.component_id = c.component_id
WHERE c.current_status = 'retired'
  AND m.status IN ('open', 'in_progress');

SELECT 'D04 retired component with active installation' AS check_name,
       COUNT(*) AS anomaly_count
FROM component c
JOIN installation_record ir ON ir.component_id = c.component_id
WHERE c.current_status = 'retired'
  AND ir.removed_at IS NULL;

-- 9. 飞行边界与局部重叠，期望 anomaly_count = 0。
SELECT 'E01 installation starts during flight interval' AS check_name,
       COUNT(*) AS anomaly_count
FROM installation_record ir
JOIN flight_log fl ON fl.aircraft_id = ir.aircraft_id
WHERE fl.takeoff_time <= ir.installed_at
  AND ir.installed_at < fl.landing_time;

SELECT 'E02 removal occurs during flight interval' AS check_name,
       COUNT(*) AS anomaly_count
FROM installation_record ir
JOIN flight_log fl ON fl.aircraft_id = ir.aircraft_id
WHERE ir.removed_at IS NOT NULL
  AND fl.takeoff_time <= ir.removed_at
  AND ir.removed_at < fl.landing_time;

SELECT 'E03 invalid flight time' AS check_name,
       COUNT(*) AS anomaly_count
FROM flight_log
WHERE landing_time <= takeoff_time;

SELECT 'E04 illegal flight partial overlap' AS check_name,
       COUNT(*) AS anomaly_count
FROM installation_record ir
JOIN flight_log fl ON fl.aircraft_id = ir.aircraft_id
WHERE ir.installed_at < fl.landing_time
  AND fl.takeoff_time < COALESCE(ir.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
  AND NOT (
    ir.installed_at <= fl.takeoff_time
    AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  );

-- 10. 并发测试最终一致性摘要。测试库执行 C01-C04 后记录这些结果。
SELECT 'CONC01 P4TEST-C01 active installation count' AS check_name,
       COUNT(*) AS active_installation_count
FROM installation_record
WHERE component_id = 9207
  AND removed_at IS NULL;

SELECT 'CONC02 P4TEST-C02 position active count' AS check_name,
       COUNT(*) AS active_position_count
FROM installation_record
WHERE aircraft_id = 9202
  AND position_code = 'P4TEST-C02-POS'
  AND removed_at IS NULL;

SELECT 'CONC03 P4TEST-C03 active maintenance count' AS check_name,
       COUNT(*) AS active_maintenance_count
FROM maintenance_record
WHERE component_id = 9206
  AND status IN ('open', 'in_progress');

SELECT 'CONC04 P4TEST-C04 component state' AS check_name,
       c.component_id,
       c.current_status,
       COUNT(DISTINCT ir.installation_id) AS active_installation_count,
       COUNT(DISTINCT rr.retirement_id) AS retirement_count
FROM component AS c
LEFT JOIN installation_record AS ir
  ON ir.component_id = c.component_id
 AND ir.removed_at IS NULL
LEFT JOIN retirement_record AS rr
  ON rr.component_id = c.component_id
WHERE c.component_id = 9210
GROUP BY c.component_id, c.current_status;
