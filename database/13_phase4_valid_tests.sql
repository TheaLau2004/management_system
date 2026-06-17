-- 阶段 4：合法业务流程测试。
-- 目标库：aviation_maintenance_stage4_test。
-- 依赖：已执行 database/12_phase4_test_fixture.sql。
-- 本脚本使用固定 P4TEST 数据，不依赖阶段 3 seed 当前状态。

USE aviation_maintenance_stage4_test;

-- 固定测试 ID：
-- aircraft: 9201, 9202
-- active operators: 9201, 9202
-- inactive operator: 9203
-- components: 9201-9250，其中 9206 为 fixture 预置 maintenance_pending。

-- VT01：安装可用部件。
CALL sp_install_component(
  9201, 9201, 'P4TEST-VT-SLOT-A',
  '2026-06-03 08:00:00',
  'VT01 install available component',
  9201,
  @vt01_installation_id
);
SELECT 'VT01 installed' AS test_name, @vt01_installation_id AS installation_id;

-- VT02：拆卸已安装部件，拆卸时间、责任人、原因完整。
CALL sp_remove_component(
  @vt01_installation_id,
  '2026-06-03 12:00:00',
  'VT02 scheduled inspection removal',
  9202,
  'maintenance_pending'
);
SELECT 'VT02 removed to maintenance_pending' AS test_name, current_status
FROM component WHERE component_id = 9201;

-- VT03：独立解除待维修，恢复 available。
CALL sp_release_maintenance_pending(
  9201,
  '2026-06-03 13:00:00',
  'VT03 inspection passed',
  'No maintenance required after removal inspection.',
  9201,
  'release by independent operation',
  @vt03_release_id
);
SELECT 'VT03 released to available' AS test_name, current_status
FROM component WHERE component_id = 9201;

-- VT04：历史闭合后允许重新安装。
CALL sp_install_component(
  9201, 9201, 'P4TEST-VT-SLOT-A',
  '2026-06-04 08:00:00',
  'VT04 reinstall after closed history',
  9201,
  @vt04_installation_id
);
SELECT 'VT04 reinstalled' AS test_name, @vt04_installation_id AS installation_id;

-- VT05：部件更换，旧部件拆卸和新部件安装同事务完成。
CALL sp_replace_component(
  @vt04_installation_id,
  9202,
  '2026-06-04 12:00:00',
  'VT05 replacement removal',
  9202,
  'maintenance_pending',
  'VT05 replacement install',
  9201,
  @vt05_new_installation_id
);
SELECT 'VT05 replacement' AS test_name,
       @vt05_new_installation_id AS new_installation_id;

-- VT06：为待维修旧部件创建 open 维修工单。
CALL sp_create_maintenance_order(
  9201,
  'inspection',
  'VT06 post replacement inspection',
  '2026-06-04 13:00:00',
  '2026-06-04 13:10:00',
  9201,
  @vt06_maintenance_id
);
SELECT 'VT06 open maintenance' AS test_name, @vt06_maintenance_id AS maintenance_id;

-- VT07：open -> in_progress，部件进入 under_maintenance。
CALL sp_start_maintenance(
  @vt06_maintenance_id,
  '2026-06-04 14:00:00',
  9202
);
SELECT 'VT07 started maintenance' AS test_name, c.current_status, m.status
FROM component c
JOIN maintenance_record m ON m.component_id = c.component_id
WHERE m.maintenance_id = @vt06_maintenance_id;

-- VT08：repaired 完成，部件恢复 available。
CALL sp_complete_maintenance(
  @vt06_maintenance_id,
  '2026-06-04 18:00:00',
  9201,
  'repaired'
);
SELECT 'VT08 completed repaired' AS test_name, c.current_status, m.status, m.result
FROM component c
JOIN maintenance_record m ON m.component_id = c.component_id
WHERE m.maintenance_id = @vt06_maintenance_id;

-- VT09：needs_rework 完成后只回到 maintenance_pending，不自动创建返修工单。
CALL sp_remove_component(
  @vt05_new_installation_id,
  '2026-06-05 08:00:00',
  'VT09 abnormal vibration removal',
  9202,
  'maintenance_pending'
);
CALL sp_create_maintenance_order(
  9202,
  'corrective',
  'VT09 first corrective order',
  '2026-06-05 09:00:00',
  '2026-06-05 09:10:00',
  9201,
  @vt09_source_maintenance_id
);
CALL sp_start_maintenance(
  @vt09_source_maintenance_id,
  '2026-06-05 10:00:00',
  9202
);
CALL sp_complete_maintenance(
  @vt09_source_maintenance_id,
  '2026-06-05 16:00:00',
  9201,
  'needs_rework'
);
SELECT 'VT09 needs_rework no auto active maintenance' AS test_name,
       c.current_status,
       COUNT(m.maintenance_id) AS active_maintenance_count
FROM component c
LEFT JOIN maintenance_record m
  ON m.component_id = c.component_id
 AND m.status IN ('open', 'in_progress')
WHERE c.component_id = 9202
GROUP BY c.current_status;
-- Step B 记录要求：这里的 active_maintenance_count 必须为 0，证明 needs_rework 不会自动创建返修工单。

-- VT10：调用方单独创建 rework 工单；来源工单只写入 fault_description 文本，不新增外键字段。
CALL sp_create_maintenance_order(
  9202,
  'rework',
  CONCAT('VT10 rework created separately after maintenance_id=', @vt09_source_maintenance_id),
  '2026-06-05 16:30:00',
  '2026-06-05 16:40:00',
  9201,
  @vt10_rework_maintenance_id
);
SELECT 'VT10 independent rework order' AS test_name,
       @vt10_rework_maintenance_id AS maintenance_id,
       COUNT(*) AS active_maintenance_count
FROM maintenance_record
WHERE component_id = 9202
  AND status IN ('open', 'in_progress');
-- Step B 记录要求：VT10 之后 active_maintenance_count 才应为 1，证明返修工单由独立业务操作创建。

-- VT11：取消 open 返修工单后，部件仍保持 maintenance_pending。
CALL sp_cancel_maintenance(
  @vt10_rework_maintenance_id,
  'VT11 engineering review replaces rework order',
  9202
);
SELECT 'VT11 cancel keeps maintenance_pending' AS test_name,
       c.current_status,
       COUNT(m.maintenance_id) AS active_maintenance_count
FROM component c
LEFT JOIN maintenance_record m
  ON m.component_id = c.component_id
 AND m.status IN ('open', 'in_progress')
WHERE c.component_id = 9202
GROUP BY c.current_status;

-- VT12：取消后必须通过独立 release 才能恢复 available。
CALL sp_release_maintenance_pending(
  9202,
  '2026-06-05 18:00:00',
  'VT12 engineering review passed',
  'No additional maintenance required after cancelled rework.',
  9201,
  'release after cancelled rework',
  @vt12_release_id
);
SELECT 'VT12 release to available' AS test_name, current_status
FROM component WHERE component_id = 9202;

-- VT13：不可修复维修与退役同事务完成。
CALL sp_install_component(9203, 9202, 'P4TEST-VT-SLOT-B', '2026-06-06 08:00:00', 'VT13 install', 9201, @vt13_install_id);
CALL sp_remove_component(@vt13_install_id, '2026-06-06 12:00:00', 'VT13 severe crack removal', 9202, 'maintenance_pending');
CALL sp_create_maintenance_order(9203, 'corrective', 'VT13 crack repair attempt', '2026-06-06 13:00:00', '2026-06-06 13:10:00', 9201, @vt13_maintenance_id);
CALL sp_start_maintenance(@vt13_maintenance_id, '2026-06-06 14:00:00', 9202);
CALL sp_complete_irreparable_and_retire(
  @vt13_maintenance_id,
  '2026-06-06 18:00:00',
  '2026-06-06 18:10:00',
  'VT13 irreparable crack confirmed',
  9201,
  'retired after irreparable maintenance',
  @vt13_retirement_id
);
SELECT 'VT13 irreparable retirement' AS test_name, current_status
FROM component WHERE component_id = 9203;

-- VT14：available 部件正常主动退役。
CALL sp_retire_component(
  9204,
  '2026-06-07 09:00:00',
  'VT14 normal retirement',
  9201,
  NULL,
  'available component retirement',
  @vt14_retirement_id
);
SELECT 'VT14 normal retirement' AS test_name, current_status
FROM component WHERE component_id = 9204;

-- VT15：maintenance_pending 且存在 open 工单时，主动退役同事务取消工单并写退役。
CALL sp_install_component(9205, 9201, 'P4TEST-VT-SLOT-C', '2026-06-08 08:00:00', 'VT15 install', 9201, @vt15_install_id);
CALL sp_remove_component(@vt15_install_id, '2026-06-08 12:00:00', 'VT15 retirement evaluation', 9202, 'maintenance_pending');
CALL sp_create_maintenance_order(9205, 'inspection', 'VT15 open order before retirement', '2026-06-08 13:00:00', '2026-06-08 13:10:00', 9201, @vt15_open_id);
CALL sp_retire_component(
  9205,
  '2026-06-08 14:00:00',
  'VT15 retirement approved with open order',
  9201,
  'VT15 cancel open order inside retirement transaction',
  'open order cancelled inside retirement',
  @vt15_retirement_id
);
SELECT 'VT15 open order cancelled and retired' AS test_name,
       c.current_status,
       m.status,
       m.cancel_reason
FROM component c
JOIN maintenance_record m ON m.component_id = c.component_id
WHERE c.component_id = 9205
  AND m.maintenance_id = @vt15_open_id;

-- VT16：故意失败的回滚证明。该 CALL 应人工单独执行并观察失败；失败后查询应为 0。
-- CALL sp_install_component(9204, 9201, 'P4TEST-VT-ROLLBACK', '2026-06-09 08:00:00', 'rollback check', 9201, @vt16_should_not_exist);
SELECT 'VT16 rollback residue check' AS test_name, COUNT(*) AS active_installation_count
FROM installation_record
WHERE component_id = 9204
  AND removed_at IS NULL;

-- VT17：关键漂移检查，期望 anomaly_count 均为 0。
SELECT 'VT17 retired with active maintenance' AS check_name, COUNT(*) AS anomaly_count
FROM component c
JOIN maintenance_record m ON m.component_id = c.component_id
WHERE c.current_status = 'retired'
  AND m.status IN ('open', 'in_progress');

SELECT 'VT17 installed without active installation' AS check_name, COUNT(*) AS anomaly_count
FROM component c
LEFT JOIN installation_record ir
  ON ir.component_id = c.component_id
 AND ir.removed_at IS NULL
WHERE c.current_status = 'installed'
  AND ir.installation_id IS NULL;
