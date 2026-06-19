-- 阶段 8.2.7：答辩演示数据 seed。
-- 只允许在空的 aviation_maintenance_demo 中执行。
-- 禁止使用 mysql --force；任一步失败后不得续跑，应 reset 后完整重建。
-- 数据均为课程合成演示数据，不代表真实航空器、部件寿命或适航标准。
-- 演示业务快照：2026-08-01 00:00:00。

USE aviation_maintenance_demo;

SELECT CASE
         WHEN DATABASE() = 'aviation_maintenance_demo' THEN 'ALLOWED_TARGET'
         ELSE 'STOP_WRONG_DATABASE'
       END AS target_database_check;

SET @demo_existing_rows =
    (SELECT COUNT(*) FROM aircraft)
  + (SELECT COUNT(*) FROM component_model)
  + (SELECT COUNT(*) FROM operator_user)
  + (SELECT COUNT(*) FROM component)
  + (SELECT COUNT(*) FROM installation_record)
  + (SELECT COUNT(*) FROM maintenance_record)
  + (SELECT COUNT(*) FROM maintenance_release_record)
  + (SELECT COUNT(*) FROM flight_log)
  + (SELECT COUNT(*) FROM retirement_record);

SET @demo_seed_guard_sql = IF(
  @demo_existing_rows = 0,
  'SELECT ''EMPTY_DEMO_DATABASE_CONFIRMED'' AS seed_guard_result',
  'SELECT * FROM demo_seed_requires_empty_database'
);
PREPARE demo_seed_guard_stmt FROM @demo_seed_guard_sql;
EXECUTE demo_seed_guard_stmt;
DEALLOCATE PREPARE demo_seed_guard_stmt;
SET @demo_seed_guard_sql = NULL;
SET @demo_existing_rows = NULL;

START TRANSACTION;

INSERT INTO aircraft (aircraft_no, aircraft_model, service_status, created_at) VALUES
  ('DEMO-AC-01', 'AeroLink A200-100', 'in_service', '2025-12-01 08:00:00'),
  ('DEMO-AC-02', 'AeroLink A200-100', 'in_service', '2025-12-01 08:10:00'),
  ('DEMO-AC-03', 'SkyTrainer T90', 'in_service', '2025-12-01 08:20:00');

-- 设计寿命采用课程演示缩放口径，用于直观展示比例，不是现实适航标准。
INSERT INTO component_model (
  model_code, model_name, category, design_life_hours,
  maintenance_interval_hours, description
) VALUES
  ('DEMO-MODEL-HYD-PUMP', '液压泵组件', 'hydraulic', 160.00, 40.00,
   '课程演示缩放寿命型号；用于液压系统装配、维修与转装分析。'),
  ('DEMO-MODEL-AVN-SENSOR', '航电传感器模块', 'avionics', 120.00, 30.00,
   '课程演示缩放寿命型号；用于航电状态监测和近寿命部件展示。'),
  ('DEMO-MODEL-LDG-ACT', '起落架作动筒', 'mechanical', 180.00, 60.00,
   '课程演示缩放寿命型号；用于起落架机械作动系统。'),
  ('DEMO-MODEL-CTRL-SURF', '襟翼控制面组件', 'aerodynamic', 120.00, 36.00,
   '课程演示缩放寿命型号；用于控制面装配与返修流程展示。'),
  ('DEMO-MODEL-FUEL-VALVE', '燃油调节阀', 'mechanical', 125.00, 30.00,
   '课程演示缩放寿命型号；当前 schema 无 fuel 类别，按机械部件归类。');

INSERT INTO operator_user (operator_no, name, role, is_active, created_at) VALUES
  ('OP-DEMO-001', '张明远', '维修主管', TRUE, '2025-12-01 09:00:00'),
  ('OP-DEMO-002', '李清航', '航线维修工程师', TRUE, '2025-12-01 09:01:00'),
  ('OP-DEMO-003', '王若辰', '质量检查员', TRUE, '2025-12-01 09:02:00'),
  ('OP-DEMO-004', '陈启航', '航材库房管理员', TRUE, '2025-12-01 09:03:00'),
  ('OP-DEMO-005', '赵安宁', '适航审核员', TRUE, '2025-12-01 09:04:00'),
  ('OP-DEMO-006', '周景行', '维修数据审计员', TRUE, '2025-12-01 09:05:00');

SET @model_hyd = (SELECT model_id FROM component_model WHERE model_code = 'DEMO-MODEL-HYD-PUMP');
SET @model_avn = (SELECT model_id FROM component_model WHERE model_code = 'DEMO-MODEL-AVN-SENSOR');
SET @model_ldg = (SELECT model_id FROM component_model WHERE model_code = 'DEMO-MODEL-LDG-ACT');
SET @model_ctrl = (SELECT model_id FROM component_model WHERE model_code = 'DEMO-MODEL-CTRL-SURF');
SET @model_fuel = (SELECT model_id FROM component_model WHERE model_code = 'DEMO-MODEL-FUEL-VALVE');

INSERT INTO component (
  component_no, model_id, batch_no, manufacture_date, inbound_at, current_status, created_at
) VALUES
  ('DEMO-C-HYD-001', @model_hyd, 'DEMO-BATCH-HYD-2025-01', '2025-11-10', '2025-12-05 09:00:00', 'available', '2025-12-05 09:00:00'),
  ('DEMO-C-HYD-002', @model_hyd, 'DEMO-BATCH-HYD-2025-01', '2025-11-12', '2025-12-05 09:10:00', 'available', '2025-12-05 09:10:00'),
  ('DEMO-C-HYD-003', @model_hyd, 'DEMO-BATCH-HYD-2025-02', '2025-11-18', '2025-12-05 09:20:00', 'available', '2025-12-05 09:20:00'),
  ('DEMO-C-AVN-001', @model_avn, 'DEMO-BATCH-AVN-2025-01', '2025-10-20', '2025-12-06 09:00:00', 'available', '2025-12-06 09:00:00'),
  ('DEMO-C-AVN-002', @model_avn, 'DEMO-BATCH-AVN-2025-01', '2025-10-22', '2025-12-06 09:10:00', 'available', '2025-12-06 09:10:00'),
  ('DEMO-C-AVN-003', @model_avn, 'DEMO-BATCH-AVN-2024-03', '2024-09-15', '2025-12-06 09:20:00', 'available', '2025-12-06 09:20:00'),
  ('DEMO-C-LDG-001', @model_ldg, 'DEMO-BATCH-LDG-2025-01', '2025-09-05', '2025-12-07 09:00:00', 'available', '2025-12-07 09:00:00'),
  ('DEMO-C-LDG-002', @model_ldg, 'DEMO-BATCH-LDG-2024-02', '2024-06-12', '2025-12-07 09:10:00', 'available', '2025-12-07 09:10:00'),
  ('DEMO-C-CTRL-001', @model_ctrl, 'DEMO-BATCH-CTRL-2025-01', '2025-08-18', '2025-12-08 09:00:00', 'available', '2025-12-08 09:00:00'),
  ('DEMO-C-CTRL-002', @model_ctrl, 'DEMO-BATCH-CTRL-2025-01', '2025-08-20', '2025-12-08 09:10:00', 'available', '2025-12-08 09:10:00'),
  ('DEMO-C-FUEL-001', @model_fuel, 'DEMO-BATCH-FUEL-2024-04', '2024-11-08', '2025-12-09 09:00:00', 'available', '2025-12-09 09:00:00'),
  ('DEMO-C-FUEL-002', @model_fuel, 'DEMO-BATCH-FUEL-2026-01', '2026-05-20', '2026-06-01 09:00:00', 'available', '2026-06-01 09:00:00'),
  ('DEMO-C-FUEL-003', @model_fuel, 'DEMO-BATCH-FUEL-2025-02', '2025-07-16', '2025-12-09 09:20:00', 'available', '2025-12-09 09:20:00');

COMMIT;

SET @ac01 = (SELECT aircraft_id FROM aircraft WHERE aircraft_no = 'DEMO-AC-01');
SET @ac02 = (SELECT aircraft_id FROM aircraft WHERE aircraft_no = 'DEMO-AC-02');
SET @op_maint = (SELECT operator_id FROM operator_user WHERE operator_no = 'OP-DEMO-001');
SET @op_line = (SELECT operator_id FROM operator_user WHERE operator_no = 'OP-DEMO-002');
SET @op_quality = (SELECT operator_id FROM operator_user WHERE operator_no = 'OP-DEMO-003');
SET @op_approve = (SELECT operator_id FROM operator_user WHERE operator_no = 'OP-DEMO-005');

SET @c_hyd_001 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-HYD-001');
SET @c_hyd_002 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-HYD-002');
SET @c_hyd_003 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-HYD-003');
SET @c_avn_001 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-AVN-001');
SET @c_avn_002 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-AVN-002');
SET @c_avn_003 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-AVN-003');
SET @c_ldg_001 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-LDG-001');
SET @c_ldg_002 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-LDG-002');
SET @c_ctrl_001 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-CTRL-001');
SET @c_fuel_001 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-FUEL-001');
SET @c_fuel_002 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-FUEL-002');
SET @c_fuel_003 = (SELECT component_id FROM component WHERE component_no = 'DEMO-C-FUEL-003');

-- 主生命周期：三次安装、两次维修，截至快照仍安装在 DEMO-AC-01。
CALL sp_install_component(@c_hyd_001, @ac01, 'HYD-PUMP-L', '2026-01-05 08:00:00',
  '首次装机，用于 DEMO-AC-01 左侧主液压系统。', @op_line, @i_hyd_001_1);
CALL sp_remove_component(@i_hyd_001_1, '2026-03-10 18:00:00',
  '定检发现出口压力波动超限，拆卸后送修排查。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_hyd_001, 'corrective',
  '液压泵出口压力周期性波动，需检查调压机构和密封组件。',
  '2026-03-10 19:00:00', '2026-03-10 20:00:00', @op_maint, @m_hyd_001_1);
CALL sp_start_maintenance(@m_hyd_001_1, '2026-03-11 08:00:00', @op_maint);
CALL sp_complete_maintenance(@m_hyd_001_1, '2026-03-13 17:00:00', @op_quality, 'repaired');
CALL sp_install_component(@c_hyd_001, @ac02, 'HYD-PUMP-R', '2026-03-20 08:00:00',
  '维修后转装至 DEMO-AC-02 右侧液压泵位进行在役验证。', @op_line, @i_hyd_001_2);
CALL sp_remove_component(@i_hyd_001_2, '2026-05-20 18:00:00',
  '达到演示维护间隔，按计划拆卸实施性能复检。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_hyd_001, 'scheduled',
  '按维护计划检查泵体磨损、输出压力及密封状态。',
  '2026-05-20 19:00:00', '2026-05-20 20:00:00', @op_maint, @m_hyd_001_2);
CALL sp_start_maintenance(@m_hyd_001_2, '2026-05-21 08:00:00', @op_maint);
CALL sp_complete_maintenance(@m_hyd_001_2, '2026-05-23 17:00:00', @op_quality, 'repaired');
CALL sp_install_component(@c_hyd_001, @ac01, 'HYD-PUMP-L', '2026-06-01 08:00:00',
  '性能复检合格，重新安装至 DEMO-AC-01 左侧主液压系统。', @op_line, @i_hyd_001_3);

-- 可用件：取消检查工单后，通过独立解除待维修流程恢复 available。
CALL sp_install_component(@c_hyd_002, @ac02, 'HYD-PUMP-R', '2026-05-20 18:00:00',
  '接替已拆卸液压泵，保障 DEMO-AC-02 后续验证任务。', @op_line, @i_hyd_002_1);
CALL sp_remove_component(@i_hyd_002_1, '2026-07-16 08:00:00',
  '任务结束后拆卸检查，确认是否需要进一步维修。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_hyd_002, 'inspection',
  '任务后检查发现瞬时读数异常，安排复测确认。',
  '2026-07-16 09:00:00', '2026-07-16 10:00:00', @op_quality, @m_hyd_002_1);
CALL sp_cancel_maintenance(@m_hyd_002_1,
  '复测未再现异常，检查工单取消；部件仍保持待维修状态等待质量放行。', @op_quality);
CALL sp_release_maintenance_pending(@c_hyd_002, '2026-07-17 09:00:00',
  '复测结果正常，质量检查确认恢复可用。',
  '输出压力、密封性和振动检查均符合演示放行标准。',
  @op_quality, '取消工单不自动恢复状态，本记录为独立质量放行依据。', @release_hyd_002);

-- open backlog。
CALL sp_install_component(@c_hyd_003, @ac02, 'HYD-AUX-01', '2026-06-01 08:00:00',
  '安装至辅助液压泵位，用于地面与飞行联合验证。', @op_line, @i_hyd_003_1);
CALL sp_remove_component(@i_hyd_003_1, '2026-07-29 09:00:00',
  '检查发现辅助泵低速段流量偏低，拆卸待维修。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_hyd_003, 'corrective',
  '辅助液压泵低速流量偏低，等待维修班组开始排故。',
  '2026-07-30 08:00:00', '2026-07-30 09:00:00', @op_maint, @m_hyd_003_1);

-- 航电在役件与维修中部件。
CALL sp_install_component(@c_avn_001, @ac01, 'AVN-RACK-01', '2026-01-05 07:30:00',
  '安装主航电传感器模块，用于飞行状态采集。', @op_line, @i_avn_001_1);
CALL sp_install_component(@c_avn_002, @ac02, 'AVN-RACK-01', '2026-04-01 07:00:00',
  '安装备用航电传感器模块，承担验证任务数据采集。', @op_line, @i_avn_002_1);
CALL sp_remove_component(@i_avn_002_1, '2026-07-16 08:30:00',
  '飞行后自检出现间歇性信号漂移，拆卸送修。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_avn_002, 'corrective',
  '航电传感器输出存在间歇性零位漂移，需开展线路与元件级检查。',
  '2026-07-16 09:30:00', '2026-07-16 10:30:00', @op_maint, @m_avn_002_1);
CALL sp_start_maintenance(@m_avn_002_1, '2026-07-20 00:00:00', @op_maint);

-- 普通退役航电件：有两段安装历史、维修历史和非零飞行小时。
CALL sp_install_component(@c_avn_003, @ac01, 'AVN-RACK-02', '2026-01-05 07:40:00',
  '安装辅助航电传感器模块，承担冗余状态采集。', @op_line, @i_avn_003_1);
CALL sp_remove_component(@i_avn_003_1, '2026-03-10 17:30:00',
  '定检发现连接器接触阻抗偏高，拆卸维修。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_avn_003, 'corrective',
  '辅助航电模块连接器接触阻抗偏高，需清洁并复测。',
  '2026-03-11 08:00:00', '2026-03-11 09:00:00', @op_quality, @m_avn_003_1);
CALL sp_start_maintenance(@m_avn_003_1, '2026-03-12 08:00:00', @op_quality);
CALL sp_complete_maintenance(@m_avn_003_1, '2026-03-14 16:00:00', @op_quality, 'repaired');
CALL sp_install_component(@c_avn_003, @ac01, 'AVN-RACK-02', '2026-03-20 07:30:00',
  '连接器维护合格后恢复原机位使用。', @op_line, @i_avn_003_2);
CALL sp_remove_component(@i_avn_003_2, '2026-07-20 18:00:00',
  '机队航电升级改装，按计划拆除旧构型模块。', @op_line, 'available');
CALL sp_retire_component(@c_avn_003, '2026-07-21 09:00:00',
  '达到机队航电升级方案规定的更换条件，按适航流程普通退役。',
  @op_approve, NULL, '退役部件保留完整安装、维修和飞行使用历史。', @retire_avn_003);

-- 起落架在役件与普通退役件。
CALL sp_install_component(@c_ldg_001, @ac01, 'LDG-NOSE-ACT', '2026-03-15 08:00:00',
  '安装前起落架作动筒，完成地面收放检查后投入使用。', @op_line, @i_ldg_001_1);
CALL sp_install_component(@c_ldg_002, @ac02, 'LDG-MAIN-L', '2026-03-15 08:10:00',
  '安装左主起落架作动筒，用于构型验证。', @op_line, @i_ldg_002_1);
CALL sp_remove_component(@i_ldg_002_1, '2026-05-15 18:00:00',
  '计划检查发现密封件老化，拆卸实施维护。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_ldg_002, 'scheduled',
  '检查作动筒密封件老化程度并执行压力保持测试。',
  '2026-05-16 08:00:00', '2026-05-16 09:00:00', @op_maint, @m_ldg_002_1);
CALL sp_start_maintenance(@m_ldg_002_1, '2026-05-17 08:00:00', @op_maint);
CALL sp_complete_maintenance(@m_ldg_002_1, '2026-05-19 16:00:00', @op_quality, 'repaired');
CALL sp_retire_component(@c_ldg_002, '2026-06-20 09:00:00',
  '达到日历寿命与定检方案规定的退役条件，按计划普通退役。',
  @op_approve, NULL, '部件虽维修合格，但不再进入下一服役周期。', @retire_ldg_002);

-- 返修链：needs_rework 后新建独立 rework 工单。
CALL sp_install_component(@c_ctrl_001, @ac02, 'WING-R-FLAP', '2026-01-05 08:20:00',
  '安装右侧襟翼控制面组件，执行操纵响应验证。', @op_line, @i_ctrl_001_1);
CALL sp_remove_component(@i_ctrl_001_1, '2026-02-20 18:00:00',
  '功能检查发现作动间隙偏大，拆卸送修。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_ctrl_001, 'corrective',
  '襟翼作动连接间隙偏大，需要调整衬套并复测。',
  '2026-02-21 08:00:00', '2026-02-21 09:00:00', @op_maint, @m_ctrl_001_1);
CALL sp_start_maintenance(@m_ctrl_001_1, '2026-02-22 08:00:00', @op_maint);
CALL sp_complete_maintenance(@m_ctrl_001_1, '2026-02-24 16:00:00', @op_quality, 'needs_rework');
CALL sp_create_maintenance_order(@c_ctrl_001, 'rework',
  '首次维修复测仍有轻微间隙，按质量结论实施返修。',
  '2026-02-25 08:00:00', '2026-02-25 09:00:00', @op_maint, @m_ctrl_001_2);
CALL sp_start_maintenance(@m_ctrl_001_2, '2026-02-26 08:00:00', @op_maint);
CALL sp_complete_maintenance(@m_ctrl_001_2, '2026-03-01 16:00:00', @op_quality, 'repaired');
CALL sp_install_component(@c_ctrl_001, @ac01, 'WING-L-FLAP', '2026-06-01 07:40:00',
  '返修复测合格，安装至 DEMO-AC-01 左侧襟翼位置。', @op_line, @i_ctrl_001_2);

-- 不可修复退役与新件接替。
CALL sp_install_component(@c_fuel_001, @ac01, 'FUEL-METER-01', '2026-01-05 07:50:00',
  '安装燃油调节阀，承担主供油计量控制。', @op_line, @i_fuel_001_1);
CALL sp_remove_component(@i_fuel_001_1, '2026-04-01 18:00:00',
  '发现燃油流量调节响应迟滞，拆卸送修。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_fuel_001, 'corrective',
  '燃油调节阀响应迟滞并伴随内漏迹象，需分解检查。',
  '2026-04-02 08:00:00', '2026-04-02 09:00:00', @op_maint, @m_fuel_001_1);
CALL sp_start_maintenance(@m_fuel_001_1, '2026-04-03 08:00:00', @op_maint);
CALL sp_complete_irreparable_and_retire(@m_fuel_001_1,
  '2026-04-04 16:00:00', '2026-04-04 16:30:00',
  '维修发现阀芯座裂纹超过修复限值，判定不可修复并退役。',
  @op_approve, '不可修复维修结果与退役记录在同一事务中生成。', @retire_fuel_001);
CALL sp_install_component(@c_fuel_002, @ac01, 'FUEL-METER-01', '2026-07-20 18:30:00',
  '安装新燃油调节阀，接替已退役部件并完成供油检查。', @op_line, @i_fuel_002_1);

-- 缺少活动工单 backlog：保留历史维修，但最后一次拆卸后不创建新工单。
CALL sp_install_component(@c_fuel_003, @ac02, 'FUEL-AUX-01', '2026-01-05 08:30:00',
  '安装辅助燃油调节阀，执行地面供油验证。', @op_line, @i_fuel_003_1);
CALL sp_remove_component(@i_fuel_003_1, '2026-01-20 18:00:00',
  '地面检查发现执行机构回位偏慢，拆卸维修。', @op_line, 'maintenance_pending');
CALL sp_create_maintenance_order(@c_fuel_003, 'corrective',
  '辅助燃油调节阀回位偏慢，检查执行机构与润滑状态。',
  '2026-01-21 08:00:00', '2026-01-21 09:00:00', @op_maint, @m_fuel_003_1);
CALL sp_start_maintenance(@m_fuel_003_1, '2026-01-22 08:00:00', @op_maint);
CALL sp_complete_maintenance(@m_fuel_003_1, '2026-01-23 16:00:00', @op_quality, 'repaired');
CALL sp_install_component(@c_fuel_003, @ac02, 'FUEL-AUX-01', '2026-06-01 08:20:00',
  '维修合格后重新安装至辅助供油位置。', @op_line, @i_fuel_003_2);
CALL sp_remove_component(@i_fuel_003_2, '2026-07-25 18:00:00',
  '任务后检查发现执行响应再次变慢，拆卸待进一步评估。', @op_line, 'maintenance_pending');

-- 飞行日志最后写入；每条飞行必须完整落入相关安装半开区间。
INSERT INTO flight_log (
  aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark
) VALUES
  (@ac01, 'DEMO-FLT-2026-001', 'route_operation', '2026-01-20 08:00:00', '2026-01-20 16:00:00', '冬季航线运行验证。'),
  (@ac01, 'DEMO-FLT-2026-002', 'route_operation', '2026-02-10 08:00:00', '2026-02-10 16:00:00', '常规航线运行任务。'),
  (@ac01, 'DEMO-FLT-2026-003', 'training', '2026-03-01 08:00:00', '2026-03-01 16:00:00', '机组训练与系统检查任务。'),
  (@ac01, 'DEMO-FLT-2026-004', 'route_operation', '2026-04-15 06:00:00', '2026-04-15 18:00:00', '跨区域航线运行任务。'),
  (@ac01, 'DEMO-FLT-2026-005', 'route_operation', '2026-05-10 06:00:00', '2026-05-10 18:00:00', '跨区域航线运行任务。'),
  (@ac01, 'DEMO-FLT-2026-006', 'test_flight', '2026-06-10 08:00:00', '2026-06-10 16:00:00', '维修后综合验证飞行。'),
  (@ac01, 'DEMO-FLT-2026-007', 'route_operation', '2026-06-25 06:00:00', '2026-06-25 16:00:00', '夏季航线运行任务。'),
  (@ac01, 'DEMO-FLT-2026-008', 'route_operation', '2026-07-05 06:00:00', '2026-07-05 16:00:00', '夏季航线运行任务。'),
  (@ac01, 'DEMO-FLT-2026-009', 'route_operation', '2026-07-18 06:00:00', '2026-07-18 16:00:00', '夏季航线运行任务。'),
  (@ac01, 'DEMO-FLT-2026-010', 'test_flight', '2026-07-28 06:00:00', '2026-07-28 16:00:00', '新燃油调节阀装机验证飞行。'),
  (@ac02, 'DEMO-FLT-2026-011', 'test_flight', '2026-04-01 08:00:00', '2026-04-01 16:00:00', '转装部件首轮验证飞行。'),
  (@ac02, 'DEMO-FLT-2026-012', 'test_flight', '2026-04-20 08:00:00', '2026-04-20 16:00:00', '液压与航电联合验证飞行。'),
  (@ac02, 'DEMO-FLT-2026-013', 'training', '2026-05-10 08:00:00', '2026-05-10 16:00:00', '维修训练与系统验证任务。'),
  (@ac02, 'DEMO-FLT-2026-014', 'test_flight', '2026-07-15 08:00:00', '2026-07-15 16:00:00', '阶段性构型验证飞行。');

-- 飞机状态为当前直接记录；历史安装期间 AC-02/AC-03 均保持可安装状态。
UPDATE aircraft
SET service_status = 'grounded'
WHERE aircraft_no = 'DEMO-AC-02';

UPDATE aircraft
SET service_status = 'retired'
WHERE aircraft_no = 'DEMO-AC-03';

SELECT 'DEMO_SEED_COMPLETE' AS seed_result,
       '2026-08-01 00:00:00' AS business_snapshot_time;

SELECT 'aircraft' AS object_name, COUNT(*) AS row_count FROM aircraft
UNION ALL SELECT 'component_model', COUNT(*) FROM component_model
UNION ALL SELECT 'operator_user', COUNT(*) FROM operator_user
UNION ALL SELECT 'component', COUNT(*) FROM component
UNION ALL SELECT 'installation_record', COUNT(*) FROM installation_record
UNION ALL SELECT 'maintenance_record', COUNT(*) FROM maintenance_record
UNION ALL SELECT 'maintenance_release_record', COUNT(*) FROM maintenance_release_record
UNION ALL SELECT 'flight_log', COUNT(*) FROM flight_log
UNION ALL SELECT 'retirement_record', COUNT(*) FROM retirement_record;
