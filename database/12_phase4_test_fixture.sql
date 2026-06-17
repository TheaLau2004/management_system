-- 阶段 4 Step B：独立测试夹具。
-- 目标库：aviation_maintenance_stage4_test。
-- 仅用于阶段 4 测试库，不得在正式库 aviation_maintenance 执行。
-- 执行前要求：已在空测试库中重建阶段 3 核心结构，并已执行阶段 4 对象脚本。
-- 本脚本使用固定 ID 9201-9250 与业务编号 P4TEST；不使用 upsert，不覆盖已有数据。
-- 9201-9210：合法流程、边界和并发测试基础池，其中 9206 预置为 maintenance_pending。
-- 9211-9220：权限测试和只读账号测试目标池。
-- 9221-9230：安装、拆卸、更换类非法测试目标池。
-- 9231-9240：维修工单、解除待维修和退役类非法测试目标池。
-- 9241-9250：直接 DML、历史不可变和飞行边界类非法测试目标池。

USE aviation_maintenance_stage4_test;

-- 人工预检查：这些查询必须全部返回 0，才允许执行下面的事务。
SELECT COUNT(*) AS p4test_aircraft_count
FROM aircraft
WHERE aircraft_id BETWEEN 9201 AND 9250 OR aircraft_no LIKE 'P4TEST-%';

SELECT COUNT(*) AS p4test_model_count
FROM component_model
WHERE model_id BETWEEN 9201 AND 9250 OR model_code LIKE 'P4TEST-%';

SELECT COUNT(*) AS p4test_operator_count
FROM operator_user
WHERE operator_id BETWEEN 9201 AND 9250 OR operator_no LIKE 'P4TEST-%';

SELECT COUNT(*) AS p4test_component_count
FROM component
WHERE component_id BETWEEN 9201 AND 9250 OR component_no LIKE 'P4TEST-%';

START TRANSACTION;

INSERT INTO aircraft (aircraft_id, aircraft_no, aircraft_model, service_status, created_at) VALUES
  (9201, 'P4TEST-AC-01', 'P4TEST-UAV-A', 'in_service', '2026-06-01 08:00:00'),
  (9202, 'P4TEST-AC-02', 'P4TEST-UAV-B', 'grounded', '2026-06-01 08:05:00');

INSERT INTO component_model (
  model_id, model_code, model_name, category,
  design_life_hours, maintenance_interval_hours, description
) VALUES (
  9201, 'P4TEST-MODEL-AERO', 'Phase 4 Test Aero Component',
  'aerodynamic', 1000.00, 200.00,
  'Synthetic fixture model used only for Phase 4 database rule tests.'
);

INSERT INTO operator_user (operator_id, operator_no, name, role, is_active, created_at) VALUES
  (9201, 'P4TEST-OP-ACTIVE-01', 'Phase4 Active Operator A', 'multi_role', TRUE, '2026-06-01 08:10:00'),
  (9202, 'P4TEST-OP-ACTIVE-02', 'Phase4 Active Operator B', 'multi_role', TRUE, '2026-06-01 08:15:00'),
  (9203, 'P4TEST-OP-INACTIVE-01', 'Phase4 Inactive Operator', 'multi_role', FALSE, '2026-06-01 08:20:00');

INSERT INTO component (
  component_id, component_no, model_id, batch_no,
  manufacture_date, inbound_at, current_status, created_at
) VALUES
  (9201, 'P4TEST-CMP-01', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:00:00', 'available', '2026-06-01 09:00:00'),
  (9202, 'P4TEST-CMP-02', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:01:00', 'available', '2026-06-01 09:01:00'),
  (9203, 'P4TEST-CMP-03', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:02:00', 'available', '2026-06-01 09:02:00'),
  (9204, 'P4TEST-CMP-04', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:03:00', 'available', '2026-06-01 09:03:00'),
  (9205, 'P4TEST-CMP-05', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:04:00', 'available', '2026-06-01 09:04:00'),
  (9206, 'P4TEST-CMP-06', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:05:00', 'available', '2026-06-01 09:05:00'),
  (9207, 'P4TEST-CMP-07', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:06:00', 'available', '2026-06-01 09:06:00'),
  (9208, 'P4TEST-CMP-08', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:07:00', 'available', '2026-06-01 09:07:00'),
  (9209, 'P4TEST-CMP-09', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:08:00', 'available', '2026-06-01 09:08:00'),
  (9210, 'P4TEST-CMP-10', 9201, 'P4TEST-BATCH-01', '2026-05-01', '2026-06-01 09:09:00', 'available', '2026-06-01 09:09:00'),
  (9211, 'P4TEST-CMP-11', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:10:00', 'available', '2026-06-01 09:10:00'),
  (9212, 'P4TEST-CMP-12', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:11:00', 'available', '2026-06-01 09:11:00'),
  (9213, 'P4TEST-CMP-13', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:12:00', 'available', '2026-06-01 09:12:00'),
  (9214, 'P4TEST-CMP-14', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:13:00', 'available', '2026-06-01 09:13:00'),
  (9215, 'P4TEST-CMP-15', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:14:00', 'available', '2026-06-01 09:14:00'),
  (9216, 'P4TEST-CMP-16', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:15:00', 'available', '2026-06-01 09:15:00'),
  (9217, 'P4TEST-CMP-17', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:16:00', 'available', '2026-06-01 09:16:00'),
  (9218, 'P4TEST-CMP-18', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:17:00', 'available', '2026-06-01 09:17:00'),
  (9219, 'P4TEST-CMP-19', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:18:00', 'available', '2026-06-01 09:18:00'),
  (9220, 'P4TEST-CMP-20', 9201, 'P4TEST-BATCH-02', '2026-05-01', '2026-06-01 09:19:00', 'available', '2026-06-01 09:19:00'),
  (9221, 'P4TEST-CMP-21', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:20:00', 'available', '2026-06-01 09:20:00'),
  (9222, 'P4TEST-CMP-22', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:21:00', 'available', '2026-06-01 09:21:00'),
  (9223, 'P4TEST-CMP-23', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:22:00', 'available', '2026-06-01 09:22:00'),
  (9224, 'P4TEST-CMP-24', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:23:00', 'available', '2026-06-01 09:23:00'),
  (9225, 'P4TEST-CMP-25', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:24:00', 'available', '2026-06-01 09:24:00'),
  (9226, 'P4TEST-CMP-26', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:25:00', 'available', '2026-06-01 09:25:00'),
  (9227, 'P4TEST-CMP-27', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:26:00', 'available', '2026-06-01 09:26:00'),
  (9228, 'P4TEST-CMP-28', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:27:00', 'available', '2026-06-01 09:27:00'),
  (9229, 'P4TEST-CMP-29', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:28:00', 'available', '2026-06-01 09:28:00'),
  (9230, 'P4TEST-CMP-30', 9201, 'P4TEST-BATCH-03', '2026-05-01', '2026-06-01 09:29:00', 'available', '2026-06-01 09:29:00'),
  (9231, 'P4TEST-CMP-31', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:30:00', 'available', '2026-06-01 09:30:00'),
  (9232, 'P4TEST-CMP-32', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:31:00', 'available', '2026-06-01 09:31:00'),
  (9233, 'P4TEST-CMP-33', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:32:00', 'available', '2026-06-01 09:32:00'),
  (9234, 'P4TEST-CMP-34', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:33:00', 'available', '2026-06-01 09:33:00'),
  (9235, 'P4TEST-CMP-35', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:34:00', 'available', '2026-06-01 09:34:00'),
  (9236, 'P4TEST-CMP-36', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:35:00', 'available', '2026-06-01 09:35:00'),
  (9237, 'P4TEST-CMP-37', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:36:00', 'available', '2026-06-01 09:36:00'),
  (9238, 'P4TEST-CMP-38', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:37:00', 'available', '2026-06-01 09:37:00'),
  (9239, 'P4TEST-CMP-39', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:38:00', 'available', '2026-06-01 09:38:00'),
  (9240, 'P4TEST-CMP-40', 9201, 'P4TEST-BATCH-04', '2026-05-01', '2026-06-01 09:39:00', 'available', '2026-06-01 09:39:00'),
  (9241, 'P4TEST-CMP-41', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:40:00', 'available', '2026-06-01 09:40:00'),
  (9242, 'P4TEST-CMP-42', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:41:00', 'available', '2026-06-01 09:41:00'),
  (9243, 'P4TEST-CMP-43', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:42:00', 'available', '2026-06-01 09:42:00'),
  (9244, 'P4TEST-CMP-44', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:43:00', 'available', '2026-06-01 09:43:00'),
  (9245, 'P4TEST-CMP-45', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:44:00', 'available', '2026-06-01 09:44:00'),
  (9246, 'P4TEST-CMP-46', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:45:00', 'available', '2026-06-01 09:45:00'),
  (9247, 'P4TEST-CMP-47', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:46:00', 'available', '2026-06-01 09:46:00'),
  (9248, 'P4TEST-CMP-48', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:47:00', 'available', '2026-06-01 09:47:00'),
  (9249, 'P4TEST-CMP-49', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:48:00', 'available', '2026-06-01 09:48:00'),
  (9250, 'P4TEST-CMP-50', 9201, 'P4TEST-BATCH-05', '2026-05-01', '2026-06-01 09:49:00', 'available', '2026-06-01 09:49:00');

COMMIT;

-- 9206 用于待维修场景：通过正式业务过程安装再拆卸，形成一致的 maintenance_pending 基线。
CALL sp_install_component(
  9206, 9201, 'P4TEST-FIXTURE-PENDING',
  '2026-06-02 08:00:00',
  'fixture installation before pending state',
  9201,
  @p4test_fixture_installation_id
);

CALL sp_remove_component(
  @p4test_fixture_installation_id,
  '2026-06-02 12:00:00',
  'fixture removal for maintenance pending state',
  9202,
  'maintenance_pending'
);

START TRANSACTION;
INSERT INTO flight_log (
  flight_id, aircraft_id, mission_no, mission_type,
  takeoff_time, landing_time, remark
) VALUES (
  9201, 9201, 'P4TEST-FLIGHT-BOUNDARY-01', 'test',
  '2026-06-02 09:00:00', '2026-06-02 10:00:00',
  'Flight fully covered by fixture installation interval.'
);

COMMIT;

-- 夹具验收：期望 available_count >= 5，pending_count = 1，inactive_operator_count = 1。
SELECT COUNT(*) AS available_count
FROM component
WHERE component_no LIKE 'P4TEST-CMP-%'
  AND current_status = 'available';

SELECT COUNT(*) AS pending_count
FROM component
WHERE component_no LIKE 'P4TEST-CMP-%'
  AND current_status = 'maintenance_pending';

SELECT COUNT(*) AS inactive_operator_count
FROM operator_user
WHERE operator_no LIKE 'P4TEST-OP-INACTIVE-%'
  AND is_active = 0;
