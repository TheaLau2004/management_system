-- 阶段 4：非法操作测试清单。
-- 目标库：aviation_maintenance_stage4_test。
-- 依赖：database/12_phase4_test_fixture.sql。
-- 使用方式：不要整段执行；每个 ITxx 按“准备块 -> 前置查询 -> 非法 SQL -> 残留检查”单独执行并记录错误。
-- 约束：非法测试不得设置 @phase4_inside_lifecycle_procedure 等内部变量。
-- 说明：凡涉及 AUTO_INCREMENT 主键的目标记录，均通过 OUT 参数或固定业务字段查询获得，不猜测自增值。
-- 隔离：详见 database/14_phase4_invalid_test_plan.md。每个测试组必须重建 aviation_maintenance_stage4_test。
-- 前置条件：非法 SQL 执行前必须先确认目标记录存在且状态符合预期；若前置查询 0 行、变量 NULL 或状态不符，
--           记录为 PRECONDITION_FAILED，不能记为通过。

USE aviation_maintenance_stage4_test;

-- ---------------------------------------------------------------------------
-- A. 权限绕过类：测试库使用 aviation_app_stage4_test 或 aviation_readonly_stage4_test。
-- 正式库账号 aviation_app / aviation_readonly 只在最终部署验收中检查。
-- ---------------------------------------------------------------------------

-- IT01 | account=aviation_app_stage4_test | SQL=INSERT installation_record | layer=permission | expected=INSERT denied | rollback=yes | residue=active install count unchanged
-- Precondition on target account:
-- SELECT component_id, current_status FROM component WHERE component_id = 9211;
-- INSERT INTO installation_record(component_id, aircraft_id, position_code, installed_at, install_reason, installed_by)
-- VALUES (9211, 9201, 'P4TEST-IT01', '2026-06-20 08:00:00', 'IT01 direct insert', 9201);

-- IT02 | account=aviation_app_stage4_test | SQL=UPDATE component | layer=permission | expected=UPDATE denied | rollback=yes | residue=current_status unchanged
-- Precondition on target account:
-- SELECT component_id, current_status FROM component WHERE component_id = 9212;
-- UPDATE component SET current_status = 'retired' WHERE component_id = 9212;

-- IT03 | account=aviation_app_stage4_test | SQL=DELETE installation_record | layer=permission | expected=DELETE denied | rollback=yes | residue=fixture history row remains
-- Precondition on target account:
-- SELECT installation_id, component_id, removed_at
-- FROM installation_record
-- WHERE component_id = 9206
--   AND position_code = 'P4TEST-FIXTURE-PENDING'
--   AND removed_at IS NOT NULL
-- ORDER BY installation_id DESC
-- LIMIT 1;
-- DELETE FROM installation_record
-- WHERE installation_id = (
--   SELECT installation_id
--   FROM (
--     SELECT installation_id
--     FROM installation_record
--     WHERE component_id = 9206
--       AND position_code = 'P4TEST-FIXTURE-PENDING'
--     ORDER BY installation_id DESC
--     LIMIT 1
--   ) AS target_installation
-- );

-- IT04 | account=aviation_app_stage4_test | SQL=INSERT maintenance_record | layer=permission | expected=INSERT denied | rollback=yes | residue=active maintenance unchanged
-- INSERT INTO maintenance_record(component_id, maintenance_type, fault_description, status, created_at, sent_at, responsible_by)
-- VALUES (9206, 'inspection', 'IT04 bypass', 'open', '2026-06-20 09:00:00', '2026-06-20 09:10:00', 9201);

-- IT05 | account=aviation_app_stage4_test | SQL=UPDATE maintenance_record | layer=permission | expected=UPDATE denied | rollback=yes | residue=maintenance status unchanged
-- Preparation as DBA/app before switching to aviation_app_stage4_test:
-- CALL sp_create_maintenance_order(9206, 'inspection', 'P4TEST-IT05-PERMISSION-TARGET', '2026-06-20 09:00:00', '2026-06-20 09:10:00', 9201, @p4test_permission_target_id);
-- Precondition on target account:
-- SELECT maintenance_id, component_id, status, fault_description
-- FROM maintenance_record
-- WHERE fault_description = 'P4TEST-IT05-PERMISSION-TARGET'
--   AND status = 'open';
-- UPDATE maintenance_record SET status = 'completed'
-- WHERE fault_description = 'P4TEST-IT05-PERMISSION-TARGET'
--   AND status = 'open';

-- IT06 | account=aviation_app_stage4_test | SQL=INSERT retirement_record | layer=permission | expected=INSERT denied | rollback=yes | residue=no retirement row
-- Precondition on target account:
-- SELECT component_id, current_status FROM component WHERE component_id = 9213;
-- INSERT INTO retirement_record(component_id, retired_at, reason, approved_by)
-- VALUES (9213, '2026-06-20 10:00:00', 'IT06 bypass retire', 9201);

-- IT07 | account=aviation_app_stage4_test | SQL=CALL internal helper | layer=permission | expected=EXECUTE denied | rollback=no | residue=none
-- CALL sp_phase4_reset_guards();

-- IT08 | account=aviation_readonly_stage4_test | SQL=CALL write procedure | layer=permission | expected=EXECUTE denied | rollback=yes | residue=no install
-- Precondition on target account:
-- SELECT component_id, current_status FROM component WHERE component_id = 9214;
-- CALL sp_install_component(9214, 9201, 'P4TEST-IT08', '2026-06-20 08:00:00', 'readonly call', 9201, @it08_install_id);

-- IT09 | account=aviation_readonly_stage4_test | SQL=UPDATE component | layer=permission | expected=UPDATE denied | rollback=yes | residue=status unchanged
-- Precondition on target account:
-- SELECT component_id, current_status FROM component WHERE component_id = 9215;
-- UPDATE component SET current_status = current_status WHERE component_id = 9215;

-- IT10 | account=aviation_app_stage4_test | SQL=CREATE TRIGGER | layer=permission | expected=CREATE/TRIGGER denied | rollback=no | residue=no trigger created
-- CREATE TRIGGER trg_should_fail BEFORE INSERT ON component FOR EACH ROW SET @x = 1;

-- ---------------------------------------------------------------------------
-- B. 过程入口规则：使用具备 EXECUTE 的测试账号执行，预期过程回滚。
-- 每个需要特定状态的测试均先使用准备块创建真实目标记录。
-- ---------------------------------------------------------------------------

-- Group B1：IT11-IT17。执行前重建 aviation_maintenance_stage4_test；本子组不提交额外 active 安装准备数据。
-- IT11 | account=aviation_app_stage4_test | SQL=CALL sp_install_component | layer=procedure | expected=target record not found/component not available | rollback=yes | residue=no installation
-- CALL sp_install_component(999999999, 9201, 'P4TEST-IT11', '2026-06-20 08:00:00', 'missing component', 9201, @it11_install_id);

-- IT12 | account=aviation_app_stage4_test | SQL=CALL sp_install_component | layer=procedure | expected=target record not found/aircraft not installable | rollback=yes | residue=no installation
-- CALL sp_install_component(9207, 999999999, 'P4TEST-IT12', '2026-06-20 08:00:00', 'missing aircraft', 9201, @it12_install_id);

-- IT13 | account=aviation_app_stage4_test | SQL=CALL sp_install_component | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=no installation
-- CALL sp_install_component(9207, 9201, 'P4TEST-IT13', '2026-06-20 08:00:00', 'inactive installer', 9203, @it13_install_id);

-- IT14 | account=aviation_app_stage4_test | SQL=CALL sp_install_component | layer=procedure | expected=position_code is required | rollback=yes | residue=no installation
-- CALL sp_install_component(9207, 9201, '', '2026-06-20 08:00:00', 'empty position', 9201, @it14_install_id);

-- IT15 | account=aviation_app_stage4_test | SQL=CALL sp_install_component | layer=procedure | expected=install_reason is required | rollback=yes | residue=no installation
-- CALL sp_install_component(9207, 9201, 'P4TEST-IT15', '2026-06-20 08:00:00', '', 9201, @it15_install_id);

-- IT16 | account=aviation_app_stage4_test | SQL=CALL sp_install_component | layer=procedure | expected=component is not available | rollback=yes | residue=no installation
-- CALL sp_install_component(9206, 9201, 'P4TEST-IT16', '2026-06-20 08:00:00', 'pending component install', 9201, @it16_install_id);

-- IT17 | account=aviation_app_stage4_test | SQL=CALL sp_remove_component | layer=procedure | expected=target record not found | rollback=yes | residue=no status change
-- CALL sp_remove_component(999999999, '2026-06-20 09:00:00', 'missing install', 9201, 'maintenance_pending');

-- Group B2：IT18-IT21。执行前重建测试库；每条测试使用独立组件 9221-9224。
-- 准备阶段会提交 active 安装；目标非法拆卸失败后，该 active 安装会残留，因此本子组内不得复用组件。
-- IT18 | account=aviation_app_stage4_test | SQL=CALL sp_remove_component | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=install still active
-- Group/Subgroup: B2, dedicated component=9221, residue=active installation remains after failed remove.
-- Preparation:
-- CALL sp_install_component(9221, 9201, 'P4TEST-IT18-ACTIVE', '2026-06-20 08:00:00', 'IT18 active install', 9201, @it18_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9221 AND ir.installation_id = @it18_installation_id AND ir.removed_at IS NULL;
-- CALL sp_remove_component(@it18_installation_id, '2026-06-20 09:00:00', 'inactive remover', 9203, 'maintenance_pending');

-- IT19 | account=aviation_app_stage4_test | SQL=CALL sp_remove_component | layer=procedure | expected=remove_reason is required | rollback=yes | residue=install still active
-- Group/Subgroup: B2, dedicated component=9222, residue=active installation remains after failed remove.
-- Preparation:
-- CALL sp_install_component(9222, 9201, 'P4TEST-IT19-ACTIVE', '2026-06-20 08:00:00', 'IT19 active install', 9201, @it19_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9222 AND ir.installation_id = @it19_installation_id AND ir.removed_at IS NULL;
-- CALL sp_remove_component(@it19_installation_id, '2026-06-20 09:00:00', '', 9201, 'maintenance_pending');

-- IT20 | account=aviation_app_stage4_test | SQL=CALL sp_remove_component | layer=procedure | expected=next status must be available or maintenance_pending | rollback=yes | residue=install still active
-- Group/Subgroup: B2, dedicated component=9223, residue=active installation remains after failed remove.
-- Preparation:
-- CALL sp_install_component(9223, 9201, 'P4TEST-IT20-ACTIVE', '2026-06-20 08:00:00', 'IT20 active install', 9201, @it20_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9223 AND ir.installation_id = @it20_installation_id AND ir.removed_at IS NULL;
-- CALL sp_remove_component(@it20_installation_id, '2026-06-20 09:00:00', 'bad next status', 9201, 'retired');

-- IT21 | account=aviation_app_stage4_test | SQL=CALL sp_remove_component | layer=procedure/trigger | expected=removed_at must be strictly later | rollback=yes | residue=install still active
-- Group/Subgroup: B2, dedicated component=9224, residue=active installation remains after failed remove.
-- Preparation:
-- CALL sp_install_component(9224, 9201, 'P4TEST-IT21-ACTIVE', '2026-06-20 08:00:00', 'IT21 active install', 9201, @it21_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9224 AND ir.installation_id = @it21_installation_id AND ir.removed_at IS NULL;
-- CALL sp_remove_component(@it21_installation_id, '2026-06-20 08:00:00', 'zero duration', 9201, 'maintenance_pending');

-- Group C1：IT22-IT28。执行前重建测试库；IT27 使用专用组件 9231 并通过正式安装/拆卸构造 maintenance_pending。
-- IT22 | account=aviation_app_stage4_test | SQL=CALL sp_create_maintenance_order | layer=procedure | expected=component is not maintenance_pending | rollback=yes | residue=no order
-- CALL sp_create_maintenance_order(9207, 'inspection', 'available cannot maintain', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it22_maintenance_id);

-- IT23 | account=aviation_app_stage4_test | SQL=CALL sp_create_maintenance_order | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=no order
-- CALL sp_create_maintenance_order(9206, 'inspection', 'inactive responsible', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9203, @it23_maintenance_id);

-- IT24 | account=aviation_app_stage4_test | SQL=CALL sp_create_maintenance_order | layer=procedure | expected=invalid maintenance_type | rollback=yes | residue=no order
-- CALL sp_create_maintenance_order(9206, 'invalid_type', 'bad type', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it24_maintenance_id);

-- IT25 | account=aviation_app_stage4_test | SQL=CALL sp_create_maintenance_order | layer=procedure | expected=fault_description is required | rollback=yes | residue=no order
-- CALL sp_create_maintenance_order(9206, 'inspection', '', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it25_maintenance_id);

-- IT26 | account=aviation_app_stage4_test | SQL=CALL sp_start_maintenance | layer=procedure | expected=maintenance order not found | rollback=yes | residue=no status change
-- CALL sp_start_maintenance(999999999, '2026-06-20 11:00:00', 9201);

-- IT27 | account=aviation_app_stage4_test | SQL=CALL sp_start_maintenance | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=open remains open
-- Group/Subgroup: C1, dedicated component=9231, residue=open maintenance remains after failed start.
-- Preparation:
-- CALL sp_install_component(9231, 9201, 'P4TEST-IT27-PREP', '2026-06-20 08:00:00', 'IT27 prepare installation', 9201, @it27_prepare_installation_id);
-- CALL sp_remove_component(@it27_prepare_installation_id, '2026-06-20 09:00:00', 'IT27 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9231, 'inspection', 'P4TEST-IT27-OPEN-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it27_open_maintenance_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9231 AND m.maintenance_id = @it27_open_maintenance_id AND c.current_status = 'maintenance_pending' AND m.status = 'open';
-- CALL sp_start_maintenance(@it27_open_maintenance_id, '2026-06-20 11:00:00', 9203);

-- IT28 | account=aviation_app_stage4_test | SQL=CALL sp_complete_maintenance | layer=procedure | expected=maintenance order not found | rollback=yes | residue=no status change
-- CALL sp_complete_maintenance(999999999, '2026-06-20 12:00:00', 9201, 'repaired');

-- Group C2：IT29-IT33。执行前重建测试库；每条测试使用独立组件 9232-9235。
-- IT29 | account=aviation_app_stage4_test | SQL=CALL sp_complete_maintenance | layer=procedure | expected=result must be repaired or needs_rework | rollback=yes | residue=in_progress remains
-- Group/Subgroup: C2, dedicated component=9232, residue=in_progress maintenance remains after failed complete.
-- Preparation:
-- CALL sp_install_component(9232, 9201, 'P4TEST-IT29-PREP', '2026-06-20 08:00:00', 'IT29 prepare installation', 9201, @it29_prepare_installation_id);
-- CALL sp_remove_component(@it29_prepare_installation_id, '2026-06-20 09:00:00', 'IT29 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9232, 'inspection', 'P4TEST-IT29-INPROGRESS-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it29_maintenance_id);
-- CALL sp_start_maintenance(@it29_maintenance_id, '2026-06-20 11:00:00', 9201);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9232 AND m.maintenance_id = @it29_maintenance_id AND c.current_status = 'under_maintenance' AND m.status = 'in_progress';
-- CALL sp_complete_maintenance(@it29_maintenance_id, '2026-06-20 12:00:00', 9201, 'irreparable');

-- IT30 | account=aviation_app_stage4_test | SQL=CALL sp_complete_maintenance | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=in_progress remains
-- Group/Subgroup: C2, dedicated component=9233, residue=in_progress maintenance remains after failed complete.
-- Preparation:
-- CALL sp_install_component(9233, 9201, 'P4TEST-IT30-PREP', '2026-06-20 08:00:00', 'IT30 prepare installation', 9201, @it30_prepare_installation_id);
-- CALL sp_remove_component(@it30_prepare_installation_id, '2026-06-20 09:00:00', 'IT30 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9233, 'inspection', 'P4TEST-IT30-INPROGRESS-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it30_maintenance_id);
-- CALL sp_start_maintenance(@it30_maintenance_id, '2026-06-20 11:00:00', 9201);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9233 AND m.maintenance_id = @it30_maintenance_id AND c.current_status = 'under_maintenance' AND m.status = 'in_progress';
-- CALL sp_complete_maintenance(@it30_maintenance_id, '2026-06-20 12:00:00', 9203, 'repaired');

-- IT31 | account=aviation_app_stage4_test | SQL=CALL sp_cancel_maintenance | layer=procedure | expected=maintenance order not found | rollback=yes | residue=no status change
-- CALL sp_cancel_maintenance(999999999, 'missing order', 9201);

-- IT32 | account=aviation_app_stage4_test | SQL=CALL sp_cancel_maintenance | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=open remains
-- Group/Subgroup: C2, dedicated component=9234, residue=open maintenance remains after failed cancel.
-- Preparation:
-- CALL sp_install_component(9234, 9201, 'P4TEST-IT32-PREP', '2026-06-20 08:00:00', 'IT32 prepare installation', 9201, @it32_prepare_installation_id);
-- CALL sp_remove_component(@it32_prepare_installation_id, '2026-06-20 09:00:00', 'IT32 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9234, 'inspection', 'P4TEST-IT32-OPEN-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it32_open_maintenance_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9234 AND m.maintenance_id = @it32_open_maintenance_id AND c.current_status = 'maintenance_pending' AND m.status = 'open';
-- CALL sp_cancel_maintenance(@it32_open_maintenance_id, 'inactive cancel', 9203);

-- IT33 | account=aviation_app_stage4_test | SQL=CALL sp_cancel_maintenance | layer=procedure | expected=cancel_reason is required | rollback=yes | residue=open remains
-- Group/Subgroup: C2, dedicated component=9235, residue=open maintenance remains after failed cancel.
-- Preparation:
-- CALL sp_install_component(9235, 9201, 'P4TEST-IT33-PREP', '2026-06-20 08:00:00', 'IT33 prepare installation', 9201, @it33_prepare_installation_id);
-- CALL sp_remove_component(@it33_prepare_installation_id, '2026-06-20 09:00:00', 'IT33 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9235, 'inspection', 'P4TEST-IT33-OPEN-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it33_open_maintenance_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9235 AND m.maintenance_id = @it33_open_maintenance_id AND c.current_status = 'maintenance_pending' AND m.status = 'open';
-- CALL sp_cancel_maintenance(@it33_open_maintenance_id, '', 9201);

-- IT34 | account=aviation_app_stage4_test | SQL=CALL sp_release_maintenance_pending | layer=procedure/trigger | expected=component is not maintenance_pending | rollback=yes | residue=no release
-- CALL sp_release_maintenance_pending(9207, '2026-06-20 13:00:00', 'not pending', 'not pending', 9201, NULL, @it34_release_id);

-- IT35 | account=aviation_app_stage4_test | SQL=CALL sp_release_maintenance_pending | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=no release
-- CALL sp_release_maintenance_pending(9206, '2026-06-20 13:00:00', 'inactive release', 'inactive release', 9203, NULL, @it35_release_id);

-- IT36 | account=aviation_app_stage4_test | SQL=CALL sp_release_maintenance_pending | layer=procedure/trigger | expected=release_reason is required | rollback=yes | residue=no release
-- CALL sp_release_maintenance_pending(9206, '2026-06-20 13:00:00', '', 'missing reason', 9201, NULL, @it36_release_id);

-- IT37 | account=aviation_app_stage4_test | SQL=CALL sp_release_maintenance_pending | layer=procedure/trigger | expected=check_conclusion is required | rollback=yes | residue=no release
-- CALL sp_release_maintenance_pending(9206, '2026-06-20 13:00:00', 'missing conclusion', '', 9201, NULL, @it37_release_id);

-- IT38 | account=aviation_app_stage4_test | SQL=CALL sp_retire_component | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=no retirement
-- CALL sp_retire_component(9207, '2026-06-20 14:00:00', 'inactive retire', 9203, NULL, NULL, @it38_retirement_id);

-- IT39 | account=aviation_app_stage4_test | SQL=CALL sp_retire_component | layer=procedure | expected=retirement reason is required | rollback=yes | residue=no retirement
-- CALL sp_retire_component(9207, '2026-06-20 14:00:00', '', 9201, NULL, NULL, @it39_retirement_id);

-- IT40 | account=aviation_app_stage4_test | SQL=CALL sp_retire_component | layer=procedure | expected=active installation must be removed before retirement | rollback=yes | residue=no retirement
-- Group/Subgroup: D1, dedicated component=9225, residue=active installation remains after failed retirement.
-- D1 执行前重建测试库；IT40 的准备阶段会提交 active 安装，不能与其他复用 9225 的测试连续执行。
-- Preparation:
-- CALL sp_install_component(9225, 9201, 'P4TEST-IT40-ACTIVE', '2026-06-20 08:00:00', 'IT40 active install', 9201, @it40_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9225 AND ir.installation_id = @it40_installation_id AND c.current_status = 'installed' AND ir.removed_at IS NULL;
-- CALL sp_retire_component(9225, '2026-06-20 14:00:00', 'installed cannot retire directly', 9201, NULL, NULL, @it40_retirement_id);

-- IT41 | account=aviation_app_stage4_test | SQL=CALL sp_complete_irreparable_and_retire | layer=procedure | expected=maintenance order not found | rollback=yes | residue=no retirement
-- CALL sp_complete_irreparable_and_retire(999999999, '2026-06-20 15:00:00', '2026-06-20 15:10:00', 'missing order', 9201, NULL, @it41_retirement_id);

-- IT42 | account=aviation_app_stage4_test | SQL=CALL sp_complete_irreparable_and_retire | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=no retirement
-- Group/Subgroup: C3, dedicated component=9236, residue=in_progress maintenance remains after failed irreparable retirement.
-- C3 执行前重建测试库。
-- Preparation:
-- CALL sp_install_component(9236, 9201, 'P4TEST-IT42-PREP', '2026-06-20 08:00:00', 'IT42 prepare installation', 9201, @it42_prepare_installation_id);
-- CALL sp_remove_component(@it42_prepare_installation_id, '2026-06-20 09:00:00', 'IT42 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9236, 'corrective', 'P4TEST-IT42-INPROGRESS-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it42_maintenance_id);
-- CALL sp_start_maintenance(@it42_maintenance_id, '2026-06-20 11:00:00', 9201);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9236 AND m.maintenance_id = @it42_maintenance_id AND c.current_status = 'under_maintenance' AND m.status = 'in_progress';
-- CALL sp_complete_irreparable_and_retire(@it42_maintenance_id, '2026-06-20 15:00:00', '2026-06-20 15:10:00', 'inactive approver', 9203, NULL, @it42_retirement_id);

-- Group B3：IT43-IT45。执行前重建测试库；每条测试使用独立 old/new 组件，不复用已提交 active 安装。
-- IT43 | account=aviation_app_stage4_test | SQL=CALL sp_replace_component | layer=procedure | expected=old and new component must differ | rollback=yes | residue=no replacement
-- Group/Subgroup: B3, old component=9226, new component=9226, residue=active old installation remains after failed replace.
-- Preparation:
-- CALL sp_install_component(9226, 9201, 'P4TEST-IT43-ACTIVE', '2026-06-20 08:00:00', 'IT43 active install', 9201, @it43_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9226 AND ir.installation_id = @it43_installation_id AND c.current_status = 'installed' AND ir.removed_at IS NULL;
-- CALL sp_replace_component(@it43_installation_id, 9226, '2026-06-20 16:00:00', 'same component', 9201, 'maintenance_pending', 'bad', 9201, @it43_new_installation_id);

-- IT44 | account=aviation_app_stage4_test | SQL=CALL sp_replace_component | layer=procedure | expected=operator must exist and be active | rollback=yes | residue=no replacement
-- Group/Subgroup: B3, old component=9227, new component=9228, residue=active old installation remains after failed replace.
-- Preparation:
-- CALL sp_install_component(9227, 9201, 'P4TEST-IT44-ACTIVE', '2026-06-20 08:00:00', 'IT44 active install', 9201, @it44_installation_id);
-- Precondition:
-- SELECT old_c.component_id AS old_component_id, old_c.current_status AS old_status,
--        new_c.component_id AS new_component_id, new_c.current_status AS new_status,
--        ir.installation_id, ir.removed_at
-- FROM component old_c
-- JOIN installation_record ir ON ir.component_id = old_c.component_id
-- JOIN component new_c ON new_c.component_id = 9228
-- WHERE old_c.component_id = 9227 AND ir.installation_id = @it44_installation_id
--   AND old_c.current_status = 'installed' AND new_c.current_status = 'available' AND ir.removed_at IS NULL;
-- CALL sp_replace_component(@it44_installation_id, 9228, '2026-06-20 16:00:00', 'inactive remove', 9203, 'maintenance_pending', 'bad', 9201, @it44_new_installation_id);

-- IT45 | account=aviation_app_stage4_test | SQL=CALL sp_replace_component | layer=procedure | expected=remove_reason is required | rollback=yes | residue=no replacement
-- Group/Subgroup: B3, old component=9229, new component=9230, residue=active old installation remains after failed replace.
-- Preparation:
-- CALL sp_install_component(9229, 9201, 'P4TEST-IT45-ACTIVE', '2026-06-20 08:00:00', 'IT45 active install', 9201, @it45_installation_id);
-- Precondition:
-- SELECT old_c.component_id AS old_component_id, old_c.current_status AS old_status,
--        new_c.component_id AS new_component_id, new_c.current_status AS new_status,
--        ir.installation_id, ir.removed_at
-- FROM component old_c
-- JOIN installation_record ir ON ir.component_id = old_c.component_id
-- JOIN component new_c ON new_c.component_id = 9230
-- WHERE old_c.component_id = 9229 AND ir.installation_id = @it45_installation_id
--   AND old_c.current_status = 'installed' AND new_c.current_status = 'available' AND ir.removed_at IS NULL;
-- CALL sp_replace_component(@it45_installation_id, 9230, '2026-06-20 16:00:00', '', 9201, 'maintenance_pending', 'bad', 9201, @it45_new_installation_id);

-- IT46 | account=aviation_app_stage4_test | SQL=CALL sp_replace_component | layer=procedure | expected=new install_reason is required | rollback=yes | residue=no replacement
-- Group/Subgroup: B4。执行前必须重建测试库；复用 old component=9227、new component=9228，不得与 B3 连续执行。
-- Preparation:
-- CALL sp_install_component(9227, 9201, 'P4TEST-IT46-ACTIVE', '2026-06-20 08:00:00', 'IT46 active install', 9201, @it46_installation_id);
-- Precondition:
-- SELECT old_c.component_id AS old_component_id, old_c.current_status AS old_status,
--        new_c.component_id AS new_component_id, new_c.current_status AS new_status,
--        ir.installation_id, ir.removed_at
-- FROM component old_c
-- JOIN installation_record ir ON ir.component_id = old_c.component_id
-- JOIN component new_c ON new_c.component_id = 9228
-- WHERE old_c.component_id = 9227 AND ir.installation_id = @it46_installation_id
--   AND old_c.current_status = 'installed' AND new_c.current_status = 'available' AND ir.removed_at IS NULL;
-- CALL sp_replace_component(@it46_installation_id, 9228, '2026-06-20 16:00:00', 'valid remove', 9201, 'maintenance_pending', '', 9201, @it46_new_installation_id);

-- IT47 | account=aviation_app_stage4_test | SQL=CALL sp_install_component | layer=procedure/trigger | expected=installed_at cannot fall inside flight interval | rollback=yes | residue=no installation
-- Group/Subgroup: B5。执行前必须重建测试库；使用 component=9221，不得与 B2 连续执行。
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9221 AND current_status = 'available';
-- CALL sp_install_component(9221, 9201, 'P4TEST-IT47', '2026-06-02 09:00:00', 'install at takeoff', 9201, @it47_install_id);

-- ---------------------------------------------------------------------------
-- C. 直接数据库规则：使用 DBA 测试连接单条执行，预期触发器、索引、外键或 CHECK 拒绝。
-- ---------------------------------------------------------------------------

-- Group E1：IT48-IT56。执行前重建测试库；IT51-IT54 使用独立组件 9241-9244。
-- IT48 | account=DBA-test | SQL=raw INSERT active installation | layer=trigger | expected=component must be available | rollback=yes | residue=no installation
-- INSERT INTO installation_record(component_id, aircraft_id, position_code, installed_at, install_reason, installed_by)
-- VALUES (9206, 9201, 'P4TEST-IT48', '2026-06-20 08:00:00', 'pending raw install', 9201);

-- IT49 | account=DBA-test | SQL=raw INSERT active installation empty install_reason | layer=trigger | expected=install_reason is required | rollback=yes | residue=no installation
-- INSERT INTO installation_record(component_id, aircraft_id, position_code, installed_at, install_reason, installed_by)
-- VALUES (9207, 9201, 'P4TEST-IT49', '2026-06-20 08:00:00', '', 9201);

-- IT50 | account=DBA-test | SQL=raw INSERT closed installation missing removed_by | layer=CHECK/trigger | expected=closed installation requires complete removal fields | rollback=yes | residue=no installation
-- INSERT INTO installation_record(component_id, aircraft_id, position_code, installed_at, install_reason, installed_by, removed_at, remove_reason)
-- VALUES (9207, 9201, 'P4TEST-IT50', '2026-06-20 08:00:00', 'raw closed insert', 9201, '2026-06-20 09:00:00', 'missing remover');

-- IT51 | account=DBA-test | SQL=raw UPDATE active installation aircraft_id | layer=trigger | expected=installation identity fields are immutable | rollback=yes | residue=aircraft unchanged
-- Group/Subgroup: E1, dedicated component=9241, residue=active installation remains after failed raw update.
-- Preparation:
-- CALL sp_install_component(9241, 9201, 'P4TEST-IT51-ACTIVE', '2026-06-20 08:00:00', 'IT51 active install', 9201, @it51_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.aircraft_id, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9241 AND ir.installation_id = @it51_installation_id AND c.current_status = 'installed' AND ir.removed_at IS NULL;
-- UPDATE installation_record SET aircraft_id = 9202 WHERE installation_id = @it51_installation_id;

-- IT52 | account=DBA-test | SQL=raw UPDATE active installation component_id | layer=trigger | expected=installation identity fields are immutable | rollback=yes | residue=component unchanged
-- Group/Subgroup: E1, dedicated component=9242, residue=active installation remains after failed raw update.
-- Preparation:
-- CALL sp_install_component(9242, 9201, 'P4TEST-IT52-ACTIVE', '2026-06-20 08:00:00', 'IT52 active install', 9201, @it52_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.component_id AS installation_component_id, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9242 AND ir.installation_id = @it52_installation_id AND c.current_status = 'installed' AND ir.removed_at IS NULL;
-- UPDATE installation_record SET component_id = 9243 WHERE installation_id = @it52_installation_id;

-- IT53 | account=DBA-test | SQL=raw UPDATE active installation position_code | layer=trigger | expected=installation identity fields are immutable | rollback=yes | residue=position unchanged
-- Group/Subgroup: E1, dedicated component=9243, residue=active installation remains after failed raw update.
-- Preparation:
-- CALL sp_install_component(9243, 9201, 'P4TEST-IT53-ACTIVE', '2026-06-20 08:00:00', 'IT53 active install', 9201, @it53_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.position_code, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9243 AND ir.installation_id = @it53_installation_id AND c.current_status = 'installed' AND ir.removed_at IS NULL;
-- UPDATE installation_record SET position_code = 'P4TEST-IT53-TAMPER' WHERE installation_id = @it53_installation_id;

-- IT54 | account=DBA-test | SQL=raw UPDATE active installation installed_at | layer=trigger | expected=installation identity fields are immutable | rollback=yes | residue=installed_at unchanged
-- Group/Subgroup: E1, dedicated component=9244, residue=active installation remains after failed raw update.
-- Preparation:
-- CALL sp_install_component(9244, 9201, 'P4TEST-IT54-ACTIVE', '2026-06-20 08:00:00', 'IT54 active install', 9201, @it54_installation_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, ir.installation_id, ir.installed_at, ir.removed_at
-- FROM component c JOIN installation_record ir ON ir.component_id = c.component_id
-- WHERE c.component_id = 9244 AND ir.installation_id = @it54_installation_id AND c.current_status = 'installed' AND ir.removed_at IS NULL;
-- UPDATE installation_record SET installed_at = '2026-06-01 00:00:00' WHERE installation_id = @it54_installation_id;

-- IT55 | account=DBA-test | SQL=raw UPDATE closed installation remove_reason | layer=trigger | expected=closed installation history is immutable | rollback=yes | residue=closed history unchanged
-- UPDATE installation_record SET remove_reason = 'P4TEST tamper'
-- WHERE installation_id = (
--   SELECT installation_id
--   FROM (
--     SELECT installation_id
--     FROM installation_record
--     WHERE component_id = 9206
--       AND position_code = 'P4TEST-FIXTURE-PENDING'
--     ORDER BY installation_id DESC
--     LIMIT 1
--   ) AS target_installation
-- );

-- IT56 | account=DBA-test | SQL=raw DELETE installation_record | layer=trigger | expected=installation history cannot be physically deleted | rollback=yes | residue=row remains
-- DELETE FROM installation_record
-- WHERE installation_id = (
--   SELECT installation_id
--   FROM (
--     SELECT installation_id
--     FROM installation_record
--     WHERE component_id = 9206
--       AND position_code = 'P4TEST-FIXTURE-PENDING'
--     ORDER BY installation_id DESC
--     LIMIT 1
--   ) AS target_installation
-- );

-- Group E2：IT57-IT61。执行前重建测试库；这些测试直接插入非法维修新记录，预期被 BEFORE INSERT 触发器拒绝，不产生已提交准备数据。
-- IT57 | account=DBA-test | SQL=raw INSERT maintenance status=in_progress | layer=trigger | expected=new maintenance order must start as open | rollback=yes | residue=no maintenance
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9206 AND current_status = 'maintenance_pending';
-- INSERT INTO maintenance_record(component_id, maintenance_type, fault_description, status, created_at, sent_at, started_at, responsible_by)
-- VALUES (9206, 'inspection', 'IT57 raw in_progress', 'in_progress', '2026-06-20 10:00:00', '2026-06-20 10:10:00', '2026-06-20 10:20:00', 9201);

-- IT58 | account=DBA-test | SQL=raw INSERT maintenance status=completed | layer=trigger | expected=new maintenance order must start as open | rollback=yes | residue=no maintenance
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9206 AND current_status = 'maintenance_pending';
-- INSERT INTO maintenance_record(component_id, maintenance_type, fault_description, status, result, created_at, sent_at, started_at, completed_at, responsible_by)
-- VALUES (9206, 'inspection', 'IT58 raw completed', 'completed', 'repaired', '2026-06-20 10:00:00', '2026-06-20 10:10:00', '2026-06-20 10:20:00', '2026-06-20 11:00:00', 9201);

-- IT59 | account=DBA-test | SQL=raw INSERT maintenance status=cancelled | layer=trigger | expected=new maintenance order must start as open | rollback=yes | residue=no maintenance
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9206 AND current_status = 'maintenance_pending';
-- INSERT INTO maintenance_record(component_id, maintenance_type, fault_description, status, cancel_reason, created_at, sent_at, responsible_by)
-- VALUES (9206, 'inspection', 'IT59 raw cancelled', 'cancelled', 'raw cancelled', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201);

-- IT60 | account=DBA-test | SQL=raw INSERT open with started_at | layer=trigger | expected=new maintenance order must start as open with no start | rollback=yes | residue=no maintenance
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9206 AND current_status = 'maintenance_pending';
-- INSERT INTO maintenance_record(component_id, maintenance_type, fault_description, status, created_at, sent_at, started_at, responsible_by)
-- VALUES (9206, 'inspection', 'IT60 raw open with start', 'open', '2026-06-20 10:00:00', '2026-06-20 10:10:00', '2026-06-20 10:20:00', 9201);

-- IT61 | account=DBA-test | SQL=raw INSERT open with result | layer=trigger | expected=new maintenance order must start as open with no result | rollback=yes | residue=no maintenance
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9206 AND current_status = 'maintenance_pending';
-- INSERT INTO maintenance_record(component_id, maintenance_type, fault_description, status, result, created_at, sent_at, responsible_by)
-- VALUES (9206, 'inspection', 'IT61 raw open with result', 'open', 'repaired', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201);

-- Group E3：IT62-IT65。执行前重建测试库；使用 9237-9240 并通过正式过程构造 maintenance_pending/open/in_progress。
-- IT62 | account=DBA-test | SQL=raw UPDATE open->completed | layer=trigger | expected=illegal maintenance status transition | rollback=yes | residue=open remains
-- Group/Subgroup: E3, dedicated component=9237, residue=open maintenance remains after failed raw update.
-- Preparation:
-- CALL sp_install_component(9237, 9201, 'P4TEST-IT62-PREP', '2026-06-20 08:00:00', 'IT62 prepare installation', 9201, @it62_prepare_installation_id);
-- CALL sp_remove_component(@it62_prepare_installation_id, '2026-06-20 09:00:00', 'IT62 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9237, 'inspection', 'P4TEST-IT62-OPEN-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it62_open_maintenance_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9237 AND m.maintenance_id = @it62_open_maintenance_id AND c.current_status = 'maintenance_pending' AND m.status = 'open';
-- UPDATE maintenance_record SET status = 'completed', result = 'repaired', started_at = '2026-06-20 10:20:00', completed_at = '2026-06-20 11:00:00'
-- WHERE maintenance_id = @it62_open_maintenance_id;

-- IT63 | account=DBA-test | SQL=raw UPDATE in_progress->open | layer=trigger | expected=illegal maintenance status transition | rollback=yes | residue=in_progress remains
-- Group/Subgroup: E3, dedicated component=9238, residue=in_progress maintenance remains after failed raw update.
-- Preparation:
-- CALL sp_install_component(9238, 9201, 'P4TEST-IT63-PREP', '2026-06-20 08:00:00', 'IT63 prepare installation', 9201, @it63_prepare_installation_id);
-- CALL sp_remove_component(@it63_prepare_installation_id, '2026-06-20 09:00:00', 'IT63 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9238, 'inspection', 'P4TEST-IT63-INPROGRESS-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it63_maintenance_id);
-- CALL sp_start_maintenance(@it63_maintenance_id, '2026-06-20 10:20:00', 9201);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9238 AND m.maintenance_id = @it63_maintenance_id AND c.current_status = 'under_maintenance' AND m.status = 'in_progress';
-- UPDATE maintenance_record SET status = 'open', started_at = NULL WHERE maintenance_id = @it63_maintenance_id;

-- IT64 | account=DBA-test | SQL=raw UPDATE open same-state sent_at | layer=trigger | expected=open maintenance business fields cannot be tampered directly | rollback=yes | residue=sent_at unchanged
-- Group/Subgroup: E3, dedicated component=9239, residue=open maintenance remains after failed raw update.
-- Preparation:
-- CALL sp_install_component(9239, 9201, 'P4TEST-IT64-PREP', '2026-06-20 08:00:00', 'IT64 prepare installation', 9201, @it64_prepare_installation_id);
-- CALL sp_remove_component(@it64_prepare_installation_id, '2026-06-20 09:00:00', 'IT64 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9239, 'inspection', 'P4TEST-IT64-OPEN-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it64_open_maintenance_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status, m.sent_at
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9239 AND m.maintenance_id = @it64_open_maintenance_id AND c.current_status = 'maintenance_pending' AND m.status = 'open';
-- UPDATE maintenance_record SET sent_at = DATE_ADD(sent_at, INTERVAL 1 MINUTE) WHERE maintenance_id = @it64_open_maintenance_id;

-- IT65 | account=DBA-test | SQL=raw UPDATE in_progress same-state started_at | layer=trigger | expected=in_progress maintenance business fields cannot be tampered directly | rollback=yes | residue=started_at unchanged
-- Group/Subgroup: E3, dedicated component=9240, residue=in_progress maintenance remains after failed raw update.
-- Preparation:
-- CALL sp_install_component(9240, 9201, 'P4TEST-IT65-PREP', '2026-06-20 08:00:00', 'IT65 prepare installation', 9201, @it65_prepare_installation_id);
-- CALL sp_remove_component(@it65_prepare_installation_id, '2026-06-20 09:00:00', 'IT65 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9240, 'inspection', 'P4TEST-IT65-INPROGRESS-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it65_maintenance_id);
-- CALL sp_start_maintenance(@it65_maintenance_id, '2026-06-20 10:20:00', 9201);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status, m.started_at
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9240 AND m.maintenance_id = @it65_maintenance_id AND c.current_status = 'under_maintenance' AND m.status = 'in_progress';
-- UPDATE maintenance_record SET started_at = DATE_ADD(started_at, INTERVAL 1 MINUTE) WHERE maintenance_id = @it65_maintenance_id;

-- IT66 | account=DBA-test | SQL=raw UPDATE completed terminal | layer=trigger | expected=terminal maintenance history is immutable | rollback=yes | residue=terminal record unchanged
-- Group/Subgroup: E4。执行前必须重建测试库；复用 component=9237，不得与 E3 连续执行。
-- Preparation:
-- CALL sp_install_component(9237, 9201, 'P4TEST-IT66-PREP', '2026-06-20 08:00:00', 'IT66 prepare installation', 9201, @it66_prepare_installation_id);
-- CALL sp_remove_component(@it66_prepare_installation_id, '2026-06-20 09:00:00', 'IT66 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9237, 'inspection', 'P4TEST-IT66-COMPLETED-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it66_maintenance_id);
-- CALL sp_start_maintenance(@it66_maintenance_id, '2026-06-20 10:20:00', 9201);
-- CALL sp_complete_maintenance(@it66_maintenance_id, '2026-06-20 11:00:00', 9201, 'repaired');
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status, m.result
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9237 AND m.maintenance_id = @it66_maintenance_id AND c.current_status = 'available' AND m.status = 'completed';
-- UPDATE maintenance_record SET fault_description = 'P4TEST tamper terminal' WHERE maintenance_id = @it66_maintenance_id;

-- IT67 | account=DBA-test | SQL=raw DELETE maintenance_record | layer=trigger | expected=maintenance history cannot be physically deleted | rollback=yes | residue=row remains
-- Group/Subgroup: E5。执行前必须重建测试库；复用 component=9238，不得与 E3/E4 连续执行。
-- Preparation:
-- CALL sp_install_component(9238, 9201, 'P4TEST-IT67-PREP', '2026-06-20 08:00:00', 'IT67 prepare installation', 9201, @it67_prepare_installation_id);
-- CALL sp_remove_component(@it67_prepare_installation_id, '2026-06-20 09:00:00', 'IT67 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9238, 'inspection', 'P4TEST-IT67-DELETE-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it67_maintenance_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9238 AND m.maintenance_id = @it67_maintenance_id AND c.current_status = 'maintenance_pending' AND m.status = 'open';
-- DELETE FROM maintenance_record WHERE maintenance_id = @it67_maintenance_id;

-- Group D2：IT68-IT70。执行前重建测试库；这些 raw release 插入应失败，不产生已提交准备数据。
-- IT68 | account=DBA-test | SQL=raw INSERT release for not maintenance_pending | layer=trigger | expected=release requires maintenance_pending component | rollback=yes | residue=no release
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9207 AND current_status = 'available';
-- INSERT INTO maintenance_release_record(component_id, released_at, release_reason, check_conclusion, released_by)
-- VALUES (9207, '2026-06-20 13:00:00', 'not pending', 'not pending', 9201);

-- IT69 | account=DBA-test | SQL=raw INSERT release empty reason | layer=trigger | expected=release_reason and check_conclusion are required | rollback=yes | residue=no release
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9206 AND current_status = 'maintenance_pending';
-- INSERT INTO maintenance_release_record(component_id, released_at, release_reason, check_conclusion, released_by)
-- VALUES (9206, '2026-06-20 13:00:00', '', 'empty reason', 9201);

-- IT70 | account=DBA-test | SQL=raw INSERT release empty conclusion | layer=trigger | expected=release_reason and check_conclusion are required | rollback=yes | residue=no release
-- Precondition:
-- SELECT component_id, current_status FROM component WHERE component_id = 9206 AND current_status = 'maintenance_pending';
-- INSERT INTO maintenance_release_record(component_id, released_at, release_reason, check_conclusion, released_by)
-- VALUES (9206, '2026-06-20 13:00:00', 'empty conclusion', '', 9201);

-- IT71 | account=DBA-test | SQL=raw UPDATE release | layer=trigger | expected=maintenance release history is immutable | rollback=yes | residue=release unchanged
-- Group/Subgroup: D3。执行前必须重建测试库；该准备会把 9206 从 maintenance_pending release 为 available，不能与依赖 9206 pending 的测试连续执行。
-- Preparation:
-- CALL sp_release_maintenance_pending(9206, '2026-06-20 13:00:00', 'IT71 release target', 'release target', 9201, NULL, @it71_release_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, rel.release_id
-- FROM component c JOIN maintenance_release_record rel ON rel.component_id = c.component_id
-- WHERE c.component_id = 9206 AND c.current_status = 'available' AND rel.release_id = @it71_release_id;
-- UPDATE maintenance_release_record SET release_reason = 'P4TEST tamper' WHERE release_id = @it71_release_id;

-- IT72 | account=DBA-test | SQL=raw INSERT retirement early | layer=trigger | expected=retirement time cannot be earlier than inbound time | rollback=yes | residue=no retirement
-- Group/Subgroup: D4。执行前重建测试库；本测试不提交准备数据。
-- Precondition:
-- SELECT component_id, current_status, inbound_at FROM component WHERE component_id = 9207 AND current_status = 'available';
-- INSERT INTO retirement_record(component_id, retired_at, reason, approved_by)
-- VALUES (9207, '2000-01-01 00:00:00', 'early retire', 9201);

-- IT73 | account=DBA-test | SQL=raw INSERT retirement with active maintenance | layer=trigger | expected=retirement cannot leave active maintenance work order | rollback=yes | residue=no retirement
-- Group/Subgroup: D5。执行前必须重建测试库；使用 component=9239，通过正式过程构造 maintenance_pending + open 工单。
-- Preparation:
-- CALL sp_install_component(9239, 9201, 'P4TEST-IT73-PREP', '2026-06-20 08:00:00', 'IT73 prepare installation', 9201, @it73_prepare_installation_id);
-- CALL sp_remove_component(@it73_prepare_installation_id, '2026-06-20 09:00:00', 'IT73 prepare maintenance pending', 9201, 'maintenance_pending');
-- CALL sp_create_maintenance_order(9239, 'inspection', 'P4TEST-IT73-ACTIVE-MAINTENANCE-TARGET', '2026-06-20 10:00:00', '2026-06-20 10:10:00', 9201, @it73_maintenance_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, m.maintenance_id, m.status
-- FROM component c JOIN maintenance_record m ON m.component_id = c.component_id
-- WHERE c.component_id = 9239 AND m.maintenance_id = @it73_maintenance_id AND c.current_status = 'maintenance_pending' AND m.status = 'open';
-- INSERT INTO retirement_record(component_id, retired_at, reason, approved_by)
-- VALUES (9239, '2026-06-20 14:00:00', 'active maintenance exists', 9201);

-- IT74 | account=DBA-test | SQL=raw UPDATE retirement | layer=trigger | expected=retirement history is immutable | rollback=yes | residue=retirement unchanged
-- Group/Subgroup: D6。执行前必须重建测试库；使用 component=9245，准备会提交 retirement。
-- Preparation:
-- CALL sp_retire_component(9245, '2026-06-20 14:00:00', 'IT74 retirement target', 9201, NULL, NULL, @it74_retirement_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, r.retirement_id
-- FROM component c JOIN retirement_record r ON r.component_id = c.component_id
-- WHERE c.component_id = 9245 AND c.current_status = 'retired' AND r.retirement_id = @it74_retirement_id;
-- UPDATE retirement_record SET reason = 'P4TEST tamper' WHERE retirement_id = @it74_retirement_id;

-- IT75 | account=DBA-test | SQL=raw DELETE retirement | layer=trigger | expected=retirement history cannot be physically deleted | rollback=yes | residue=row remains
-- Group/Subgroup: D7。执行前必须重建测试库；使用 component=9246，准备会提交 retirement。
-- Preparation:
-- CALL sp_retire_component(9246, '2026-06-20 14:00:00', 'IT75 retirement target', 9201, NULL, NULL, @it75_retirement_id);
-- Precondition:
-- SELECT c.component_id, c.current_status, r.retirement_id
-- FROM component c JOIN retirement_record r ON r.component_id = c.component_id
-- WHERE c.component_id = 9246 AND c.current_status = 'retired' AND r.retirement_id = @it75_retirement_id;
-- DELETE FROM retirement_record WHERE retirement_id = @it75_retirement_id;

-- IT76 | account=DBA-test | SQL=raw INSERT closed installation removed_at=takeoff_time | layer=trigger | expected=removed_at cannot fall inside an existing flight interval | rollback=yes | residue=no installation
-- INSERT INTO installation_record(component_id, aircraft_id, position_code, installed_at, install_reason, installed_by, removed_at, removed_by, remove_reason)
-- VALUES (9207, 9201, 'P4TEST-IT76', '2026-06-02 08:30:00', 'raw closed install', 9201, '2026-06-02 09:00:00', 9202, 'remove at takeoff');

-- IT77 | account=DBA-test | SQL=raw INSERT flight partial overlap | layer=trigger | expected=flight interval cannot partially overlap an installation interval | rollback=yes | residue=no flight
-- INSERT INTO flight_log(aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark)
-- VALUES (9201, 'P4TEST-IT77-PARTIAL', 'test', '2026-06-02 11:00:00', '2026-06-02 13:00:00', 'partial overlap with fixture install');

-- IT78 | account=DBA-test | SQL=raw UPDATE flight key | layer=trigger | expected=flight aircraft and time interval are immutable | rollback=yes | residue=flight unchanged
-- UPDATE flight_log SET takeoff_time = DATE_ADD(takeoff_time, INTERVAL 1 MINUTE)
-- WHERE flight_id = (
--   SELECT flight_id
--   FROM (
--     SELECT flight_id
--     FROM flight_log
--     WHERE mission_no = 'P4TEST-FLIGHT-BOUNDARY-01'
--     ORDER BY flight_id DESC
--     LIMIT 1
--   ) AS target_flight
-- );

-- IT79 | account=DBA-test | SQL=raw DELETE flight | layer=trigger | expected=flight history cannot be physically deleted | rollback=yes | residue=flight remains
-- DELETE FROM flight_log
-- WHERE flight_id = (
--   SELECT flight_id
--   FROM (
--     SELECT flight_id
--     FROM flight_log
--     WHERE mission_no = 'P4TEST-FLIGHT-BOUNDARY-01'
--     ORDER BY flight_id DESC
--     LIMIT 1
--   ) AS target_flight
-- );

-- 每条非法测试后建议执行以下残留检查，期望 anomaly_count = 0。
SELECT 'invalid residue retired active maintenance' AS check_name, COUNT(*) AS anomaly_count
FROM component c
JOIN maintenance_record m ON m.component_id = c.component_id
WHERE c.current_status = 'retired'
  AND m.status IN ('open', 'in_progress');

SELECT 'invalid residue duplicate active installation' AS check_name, COUNT(*) AS anomaly_count
FROM (
  SELECT component_id
  FROM installation_record
  WHERE removed_at IS NULL
  GROUP BY component_id
  HAVING COUNT(*) > 1
) AS x;
