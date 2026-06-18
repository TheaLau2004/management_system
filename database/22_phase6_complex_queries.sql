-- Phase 6 complex business queries.
-- Scope: aviation_maintenance_stage4_test only.
-- QTEST data is deterministic synthetic data for query correctness, not real aviation statistics.
-- Run with default stop-on-error behavior. Do not use mysql --force.

SELECT DATABASE() AS current_database;
SELECT
  CASE
    WHEN DATABASE() = 'aviation_maintenance_stage4_test' THEN 'ALLOWED_TARGET'
    ELSE 'STOP_WRONG_DATABASE'
  END AS target_database_check;

SET @phase6_guard_sql = IF(
  DATABASE() = 'aviation_maintenance_stage4_test',
  'SELECT ''ALLOWED_TARGET'' AS phase6_guard_result',
  'SELECT * FROM phase6_stop_wrong_database'
);
PREPARE phase6_guard_stmt FROM @phase6_guard_sql;
EXECUTE phase6_guard_stmt;
DEALLOCATE PREPARE phase6_guard_stmt;
SET @phase6_guard_sql = NULL;

SET @q_as_of_time = '2026-08-01 00:00:00';
SET @q_component_no = 'QTEST-C-M1-MULTI';
SET @q_aircraft_no = 'QTEST-AC-A';
SET @q_start = '2026-01-01 00:00:00';
SET @q_end = '2026-06-01 00:00:00';
SET @q_warning_threshold_hours = 72;
SET @q_overdue_threshold_hours = 168;

-- Q01
-- 中文名称：部件完整生命周期时间线。
-- 业务目的：按统一 event_time 展示部件从入库、安装、拆卸、维修到当前状态的完整历史。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：@q_component_no。
-- 固定测试参数：@q_start, @q_end, @q_as_of_time。
-- 涉及表：component, component_model, installation_record, aircraft, maintenance_record,
-- maintenance_release_record, retirement_record, operator_user, flight_log。
-- 时间口径：安装拆为 INSTALL/REMOVE；维修只输出具有真实时间字段的 created、started、completed 事件。
-- 连接口径：生命周期事件按 component_id 连接各业务历史表。
-- 去重口径：飞行摘要使用 COUNT(DISTINCT flight_id)，防止 JOIN 膨胀。
-- 空结果行为：不存在的 component_no 返回 0 行。
-- 统计解释边界：仅解释 QTEST 数据，不代表真实航空维修规律。
-- 说明：当前 schema 没有 cancelled_at，不能用 sent_at 伪造 MAINTENANCE_CANCELLED 时间线事件。
WITH target_component AS (
  SELECT c.component_id, c.component_no, c.batch_no, c.inbound_at, c.current_status,
         cm.model_code, cm.model_name, cm.category
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE c.component_no = @q_component_no
),
events AS (
  SELECT tc.component_no, tc.inbound_at AS event_time, 10 AS event_order,
         'INBOUND' AS event_type,
         CONCAT('Component inbound, batch ', tc.batch_no, ', model ', tc.model_code) AS event_description,
         NULL AS aircraft_no, NULL AS position_code, NULL AS operator_no
  FROM target_component tc
  UNION ALL
  SELECT tc.component_no, ir.installed_at, 20, 'INSTALL',
         CONCAT('Installed on ', a.aircraft_no, ' at ', ir.position_code),
         a.aircraft_no, ir.position_code, ou.operator_no
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN operator_user ou ON ou.operator_id = ir.installed_by
  UNION ALL
  SELECT tc.component_no, ir.removed_at, 30, 'REMOVE',
         CONCAT('Removed from ', a.aircraft_no, ' at ', ir.position_code, ': ', ir.remove_reason),
         a.aircraft_no, ir.position_code, ou.operator_no
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN operator_user ou ON ou.operator_id = ir.removed_by
  WHERE ir.removed_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, mr.created_at, 40, 'MAINTENANCE_CREATED',
         CONCAT('Created ', mr.maintenance_type, ' work order: ', mr.fault_description),
         NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by
  UNION ALL
  SELECT tc.component_no, mr.started_at, 50, 'MAINTENANCE_STARTED',
         CONCAT('Started maintenance order ', mr.maintenance_id),
         NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by
  WHERE mr.started_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, mr.completed_at, 60, 'MAINTENANCE_COMPLETED',
         CONCAT('Completed maintenance order ', mr.maintenance_id, ' result=', mr.result),
         NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by
  WHERE mr.completed_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, mrr.released_at, 70, 'MAINTENANCE_RELEASED',
         CONCAT('Released from pending: ', mrr.release_reason),
         NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN maintenance_release_record mrr ON mrr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mrr.released_by
  UNION ALL
  SELECT tc.component_no, rr.retired_at, 80, 'RETIRED',
         CONCAT('Retired: ', rr.reason),
         NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN retirement_record rr ON rr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = rr.approved_by
)
SELECT 'Q01_TIMELINE' AS query_name,
       component_no, event_time, event_order, event_type,
       event_description, aircraft_no, position_code, operator_no
FROM events
ORDER BY event_time, event_order, event_type;

WITH target_component AS (
  SELECT c.component_id, c.component_no, c.current_status
  FROM component c
  WHERE c.component_no = @q_component_no
),
current_install AS (
  SELECT ir.component_id, a.aircraft_no, ir.position_code
  FROM installation_record ir
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  WHERE ir.removed_at IS NULL
),
flight_usage AS (
  SELECT ir.component_id,
         COUNT(DISTINCT fl.flight_id) AS flight_count,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS flight_hours
  FROM installation_record ir
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  GROUP BY ir.component_id
)
SELECT 'Q01_SUMMARY' AS query_name,
       tc.component_no,
       tc.current_status,
       ci.aircraft_no AS current_aircraft_no,
       ci.position_code AS current_position_code,
       (SELECT COUNT(*) FROM installation_record ir WHERE ir.component_id = tc.component_id) AS installation_count,
       (SELECT COUNT(*) FROM maintenance_record mr WHERE mr.component_id = tc.component_id) AS maintenance_count,
       COALESCE(fu.flight_count, 0) AS flight_count,
       COALESCE(fu.flight_hours, 0) AS flight_hours,
       EXISTS (SELECT 1 FROM retirement_record rr WHERE rr.component_id = tc.component_id) AS is_retired
FROM target_component tc
LEFT JOIN current_install ci ON ci.component_id = tc.component_id
LEFT JOIN flight_usage fu ON fu.component_id = tc.component_id;

-- Q02
-- 中文名称：飞机当前装配清单。
-- 业务目的：查看某架飞机当前各位置装配、当前安装区间飞行时长和部件生命周期飞行时长。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：@q_aircraft_no。
-- 固定测试参数：@q_as_of_time。
-- 涉及表：aircraft, installation_record, component, component_model, flight_log。
-- 时间口径：as_of_time 是查询统计截止时刻；当前安装使用 removed_at IS NULL 且 installed_at <= @q_as_of_time。
-- 统一声明：所有 installation_duration、current_installation 相关统计均以 @q_as_of_time 为时间截断边界。
-- 连接口径：当前区间和生命周期飞行时长分开计算，且都只统计截至 @q_as_of_time 已完成的飞行。
-- 去重口径：每个部件单独聚合 flight_id。
-- 空结果行为：没有当前装配时返回 0 行。
-- 统计解释边界：QTEST 统计不代表真实机队构型。
WITH target_aircraft AS (
  SELECT aircraft_id, aircraft_no, aircraft_model
  FROM aircraft
  WHERE aircraft_no = @q_aircraft_no
),
current_assembly AS (
  SELECT ir.installation_id, ir.component_id, ir.aircraft_id, ir.position_code, ir.installed_at
  FROM installation_record ir
  JOIN target_aircraft ta ON ta.aircraft_id = ir.aircraft_id
  WHERE ir.removed_at IS NULL
    AND ir.installed_at <= @q_as_of_time
),
current_flight AS (
  SELECT ca.installation_id,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS current_installation_flight_hours
  FROM current_assembly ca
  LEFT JOIN flight_log fl
    ON fl.aircraft_id = ca.aircraft_id
   AND ca.installed_at <= fl.takeoff_time
   AND fl.landing_time <= @q_as_of_time
  GROUP BY ca.installation_id
),
lifetime_flight AS (
  SELECT ir.component_id,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS lifetime_flight_hours
  FROM installation_record ir
  LEFT JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND fl.landing_time <= @q_as_of_time
  GROUP BY ir.component_id
)
SELECT 'Q02_CURRENT_ASSEMBLY' AS query_name,
       ta.aircraft_no,
       ca.position_code,
       c.component_no,
       cm.model_code,
       cm.category,
       ca.installed_at,
       TIMESTAMPDIFF(HOUR, ca.installed_at, @q_as_of_time) AS current_installation_hours,
       cf.current_installation_flight_hours,
       lf.lifetime_flight_hours,
       cm.design_life_hours,
       ROUND(lf.lifetime_flight_hours / NULLIF(cm.design_life_hours, 0), 4) AS life_usage_ratio,
       c.current_status
FROM current_assembly ca
JOIN target_aircraft ta ON ta.aircraft_id = ca.aircraft_id
JOIN component c ON c.component_id = ca.component_id
JOIN component_model cm ON cm.model_id = c.model_id
LEFT JOIN current_flight cf ON cf.installation_id = ca.installation_id
LEFT JOIN lifetime_flight lf ON lf.component_id = c.component_id
ORDER BY ca.position_code;

-- Q03
-- 中文名称：部件累计装机时长。
-- 业务目的：区分 closed 安装时长、active 安装时长和累计装机时长。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：全部 QTEST 部件。
-- 固定测试参数：@q_as_of_time。
-- 涉及表：component, component_model, installation_record, aircraft。
-- 时间口径：active 区间以 @q_as_of_time 作为结束点。
-- 统一声明：所有 installation_duration、current_installation 相关统计均以 @q_as_of_time 为时间截断边界。
-- 连接口径：按 component_id 汇总。
-- 去重口径：只聚合 installation_record，不与维修或飞行事实混合 JOIN。
-- 空结果行为：从未安装的部件返回 0。
-- 统计解释边界：装机时长不等于飞行使用时长。
WITH install_duration AS (
  SELECT ir.component_id,
         COUNT(*) AS installation_count,
         SUM(CASE WHEN ir.removed_at IS NOT NULL THEN TIMESTAMPDIFF(HOUR, ir.installed_at, ir.removed_at) ELSE 0 END) AS closed_installation_hours,
         SUM(CASE WHEN ir.removed_at IS NULL THEN TIMESTAMPDIFF(HOUR, ir.installed_at, @q_as_of_time) ELSE 0 END) AS active_installation_hours,
         MIN(ir.installed_at) AS first_installed_at,
         MAX(ir.installed_at) AS latest_installed_at
  FROM installation_record ir
  WHERE ir.component_id BETWEEN 9401 AND 9450
  GROUP BY ir.component_id
)
SELECT 'Q03_INSTALLATION_DURATION' AS query_name,
       c.component_no,
       cm.model_code,
       COALESCE(id.installation_count, 0) AS installation_count,
       COALESCE(id.closed_installation_hours, 0) AS closed_installation_hours,
       COALESCE(id.active_installation_hours, 0) AS active_installation_hours,
       COALESCE(id.closed_installation_hours, 0) + COALESCE(id.active_installation_hours, 0) AS total_installation_hours,
       id.first_installed_at,
       id.latest_installed_at,
       a.aircraft_no AS current_aircraft_no,
       ir.position_code AS current_position_code
FROM component c
JOIN component_model cm ON cm.model_id = c.model_id
LEFT JOIN install_duration id ON id.component_id = c.component_id
LEFT JOIN installation_record ir ON ir.component_id = c.component_id AND ir.removed_at IS NULL
LEFT JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
WHERE c.component_no LIKE 'QTEST-%'
ORDER BY c.component_no;

-- Q04
-- 中文名称：部件飞行使用统计。
-- 业务目的：验证飞机相同且飞行区间完整落入安装区间和查询区间的统计。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：@q_component_no, @q_start, @q_end。
-- 固定测试参数：固定查询区间 [@q_start, @q_end)。
-- 涉及表：component, installation_record, aircraft, flight_log。
-- 时间口径：飞行必须完整落入查询区间和安装区间。
-- 连接口径：总计、按飞机、按任务类型。
-- 去重口径：COUNT(DISTINCT flight_id)。
-- 空结果行为：无符合条件飞行时返回 0。
-- 统计解释边界：飞行统计不代表真实使用强度。
WITH target_component AS (
  SELECT component_id, component_no
  FROM component
  WHERE component_no = @q_component_no
),
eligible_flights AS (
  SELECT DISTINCT tc.component_no, fl.flight_id, a.aircraft_no, fl.mission_no, fl.mission_type,
         fl.takeoff_time, fl.landing_time,
         TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time) / 60.0 AS flight_hours,
         ir.installation_id, ir.installed_at, ir.removed_at
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND @q_start <= fl.takeoff_time
   AND fl.landing_time <= @q_end
)
SELECT 'Q04_DETAIL' AS query_name, eligible_flights.*
FROM eligible_flights
ORDER BY takeoff_time, flight_id;

WITH target_component AS (
  SELECT component_id, component_no FROM component WHERE component_no = @q_component_no
),
eligible_flights AS (
  SELECT DISTINCT fl.flight_id, a.aircraft_no, fl.mission_type,
         TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time) / 60.0 AS flight_hours
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND @q_start <= fl.takeoff_time
   AND fl.landing_time <= @q_end
)
SELECT 'Q04_TOTAL' AS query_name,
       COUNT(DISTINCT flight_id) AS flight_count,
       COALESCE(SUM(flight_hours), 0) AS flight_hours
FROM eligible_flights
UNION ALL
SELECT CONCAT('Q04_BY_AIRCRAFT:', aircraft_no),
       COUNT(DISTINCT flight_id),
       COALESCE(SUM(flight_hours), 0)
FROM eligible_flights
GROUP BY aircraft_no
UNION ALL
SELECT CONCAT('Q04_BY_MISSION:', mission_type),
       COUNT(DISTINCT flight_id),
       COALESCE(SUM(flight_hours), 0)
FROM eligible_flights
GROUP BY mission_type;

-- Q05
-- 中文名称：部件型号维修统计。
-- 业务目的：按型号统计工单数量、结果分布、维修持续时间和比例。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：全部 QTEST 型号。
-- 固定测试参数：无。
-- 涉及表：component_model, component, maintenance_record。
-- 时间口径：维修持续时间为 completed_at - started_at。
-- 连接口径：先分别聚合 component 与 maintenance_record，再 JOIN。
-- 去重口径：不与 installation_record 混合事实 JOIN，避免行数膨胀。
-- 空结果行为：无维修型号显示 0 或 NULL 平均值。
-- 统计解释边界：比例仅描述 QTEST 样本。
WITH component_counts AS (
  SELECT model_id, COUNT(*) AS component_count
  FROM component
  WHERE component_no LIKE 'QTEST-%'
  GROUP BY model_id
),
maintenance_agg AS (
  SELECT c.model_id,
         COUNT(*) AS work_order_count,
         COUNT(DISTINCT mr.component_id) AS maintained_component_count,
         SUM(mr.status = 'completed') AS completed_count,
         SUM(mr.status = 'cancelled') AS cancelled_count,
         SUM(mr.result = 'repaired') AS repaired_count,
         SUM(mr.result = 'needs_rework') AS needs_rework_count,
         SUM(mr.result = 'irreparable') AS irreparable_count,
         AVG(CASE WHEN mr.status = 'completed' THEN TIMESTAMPDIFF(HOUR, mr.started_at, mr.completed_at) END) AS avg_repair_duration_hours,
         MAX(CASE WHEN mr.status = 'completed' THEN TIMESTAMPDIFF(HOUR, mr.started_at, mr.completed_at) END) AS max_repair_duration_hours
  FROM component c
  JOIN maintenance_record mr ON mr.component_id = c.component_id
  WHERE c.component_no LIKE 'QTEST-%'
  GROUP BY c.model_id
)
SELECT 'Q05_MODEL_MAINTENANCE' AS query_name,
       cm.model_code,
       cc.component_count,
       COALESCE(ma.maintained_component_count, 0) AS maintained_component_count,
       COALESCE(ma.work_order_count, 0) AS work_order_count,
       COALESCE(ma.completed_count, 0) AS completed_count,
       COALESCE(ma.cancelled_count, 0) AS cancelled_count,
       COALESCE(ma.repaired_count, 0) AS repaired_count,
       COALESCE(ma.needs_rework_count, 0) AS needs_rework_count,
       COALESCE(ma.irreparable_count, 0) AS irreparable_count,
       ma.avg_repair_duration_hours,
       ma.max_repair_duration_hours,
       ROUND(COALESCE(ma.needs_rework_count, 0) / NULLIF(ma.completed_count, 0), 4) AS needs_rework_ratio,
       ROUND(COALESCE(ma.irreparable_count, 0) / NULLIF(ma.completed_count, 0), 4) AS irreparable_ratio
FROM component_model cm
JOIN component_counts cc ON cc.model_id = cm.model_id
LEFT JOIN maintenance_agg ma ON ma.model_id = cm.model_id
WHERE cm.model_code LIKE 'QTEST-%'
ORDER BY cm.model_code;

-- Q06
-- 中文名称：平均维修间隔。
-- 业务目的：使用 LAG 计算同一部件相邻 completed 维修之间的间隔。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：全部 QTEST completed 工单。
-- 固定测试参数：无。
-- 涉及表：component, component_model, maintenance_record。
-- 时间口径：维修间隔为当前 completed_at 与上一 completed_at 差值。
-- 连接口径：第一条 completed 维修不计入间隔样本。
-- 去重口径：按 maintenance_id 稳定排序。
-- 空结果行为：样本不足显示 interval_sample_count = 0。
-- 统计解释边界：平均间隔只验证查询，不代表真实可靠性。
WITH completed_orders AS (
  SELECT c.component_id, c.component_no, cm.model_code, mr.maintenance_id, mr.completed_at,
         LAG(mr.completed_at) OVER (
           PARTITION BY c.component_id
           ORDER BY mr.completed_at, mr.maintenance_id
         ) AS previous_completed_at
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  JOIN maintenance_record mr ON mr.component_id = c.component_id
  WHERE c.component_no LIKE 'QTEST-%'
    AND mr.status = 'completed'
),
intervals AS (
  SELECT *,
         TIMESTAMPDIFF(HOUR, previous_completed_at, completed_at) AS interval_hours
  FROM completed_orders
  WHERE previous_completed_at IS NOT NULL
)
SELECT 'Q06_INTERVAL_DETAIL' AS query_name,
       component_no, model_code, maintenance_id, completed_at,
       previous_completed_at,
       CASE
         WHEN previous_completed_at IS NULL THEN NULL
         ELSE TIMESTAMPDIFF(HOUR, previous_completed_at, completed_at)
       END AS interval_hours
FROM completed_orders
ORDER BY component_no, completed_at, maintenance_id;

WITH completed_orders AS (
  SELECT c.component_id, cm.model_code, mr.maintenance_id, mr.completed_at,
         LAG(mr.completed_at) OVER (
           PARTITION BY c.component_id
           ORDER BY mr.completed_at, mr.maintenance_id
         ) AS previous_completed_at
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  JOIN maintenance_record mr ON mr.component_id = c.component_id
  WHERE c.component_no LIKE 'QTEST-%'
    AND mr.status = 'completed'
),
intervals AS (
  SELECT model_code, TIMESTAMPDIFF(HOUR, previous_completed_at, completed_at) AS interval_hours
  FROM completed_orders
  WHERE previous_completed_at IS NOT NULL
)
SELECT 'Q06_MODEL_AVG_INTERVAL' AS query_name,
       model_code,
       COUNT(*) AS interval_sample_count,
       AVG(interval_hours) AS average_interval_hours
FROM intervals
GROUP BY model_code
ORDER BY model_code;

-- Q07
-- 中文名称：更换次数排行。
-- 业务目的：区分安装次数和更换次数，按飞机位置统计后续安装事件，并按新装入型号统计出现次数。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：全部 QTEST 安装记录。
-- 固定测试参数：无。
-- 涉及表：installation_record, aircraft, component, component_model。
-- 时间口径：同一 aircraft_id + position_code 按 installed_at 排序，第一条不算更换。
-- 统一声明：本查询不重新计算安装时长；若解释 current_installation 或 installation_duration，统一以 @q_as_of_time 为时间截断边界。
-- 连接口径：rn > 1 计为 replacement_count；型号维度字段为 incoming_model_replacement_count。
-- 去重口径：每条 installation_record 只出现一次。
-- 空结果行为：无后续安装则 replacement_count = 0。
-- 统计解释边界：型号维度表示“作为新装入型号出现的更换次数”，不代表故障率、被拆下次数或真实可靠性。
WITH seq AS (
  SELECT ir.installation_id, ir.aircraft_id, a.aircraft_no, ir.position_code,
         ir.component_id, c.component_no, cm.model_code,
         ir.installed_at, ir.removed_at,
         ROW_NUMBER() OVER (
           PARTITION BY ir.aircraft_id, ir.position_code
           ORDER BY ir.installed_at, ir.installation_id
         ) AS rn,
         LAG(ir.removed_at) OVER (
           PARTITION BY ir.aircraft_id, ir.position_code
           ORDER BY ir.installed_at, ir.installation_id
         ) AS previous_removed_at
  FROM installation_record ir
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN component c ON c.component_id = ir.component_id
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE ir.position_code LIKE 'QTEST-%'
)
SELECT 'Q07_BY_POSITION' AS query_name,
       aircraft_no,
       position_code,
       COUNT(*) AS installation_count,
       SUM(rn > 1) AS replacement_count,
       SUM(rn > 1 AND previous_removed_at = installed_at) AS immediate_replacement_count,
       DENSE_RANK() OVER (ORDER BY SUM(rn > 1) DESC) AS replacement_rank
FROM seq
GROUP BY aircraft_no, position_code
ORDER BY replacement_count DESC, aircraft_no, position_code;

WITH seq AS (
  SELECT ir.installation_id, cm.model_code,
         ROW_NUMBER() OVER (
           PARTITION BY ir.aircraft_id, ir.position_code
           ORDER BY ir.installed_at, ir.installation_id
         ) AS rn
  FROM installation_record ir
  JOIN component c ON c.component_id = ir.component_id
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE ir.position_code LIKE 'QTEST-%'
)
SELECT 'Q07_BY_MODEL' AS query_name,
       model_code,
       SUM(rn > 1) AS incoming_model_replacement_count,
       DENSE_RANK() OVER (ORDER BY SUM(rn > 1) DESC) AS replacement_rank
FROM seq
GROUP BY model_code
ORDER BY incoming_model_replacement_count DESC, model_code;

-- Q08
-- 中文名称：维修积压和风险清单。
-- 业务目的：找出 maintenance_pending 且无活动工单、open 工单和 in_progress 工单。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：全部 QTEST 部件。
-- 固定测试参数：@q_as_of_time, @q_warning_threshold_hours, @q_overdue_threshold_hours。
-- 涉及表：component, component_model, maintenance_record, operator_user。
-- 时间口径：等待或进行时长以固定 as_of 计算。
-- 连接口径：每个积压对象一行。
-- 去重口径：活动工单唯一约束保证一个部件最多一个 active 工单。
-- 空结果行为：无积压返回 0 行。
-- 统计解释边界：阈值是演示参数，不是行业标准。
-- 局限说明：missing_order.waiting_since 优先使用最近 completed 维修时间，否则使用 component.inbound_at。
-- 该值是阶段 6 演示性近似等待起点，不等于部件精确进入 maintenance_pending 的时间。
WITH active_work AS (
  SELECT mr.*
  FROM maintenance_record mr
  WHERE mr.status IN ('open', 'in_progress')
),
pending_without_order AS (
  SELECT c.component_id, c.component_no, c.current_status, cm.model_code,
         'missing_order' AS backlog_type,
         NULL AS maintenance_id,
         NULL AS maintenance_status,
         COALESCE(
           (SELECT MAX(mr.completed_at) FROM maintenance_record mr WHERE mr.component_id = c.component_id AND mr.completed_at IS NOT NULL),
           c.inbound_at
         ) AS waiting_since,
         NULL AS responsible_by
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE c.component_no LIKE 'QTEST-%'
    AND c.current_status = 'maintenance_pending'
    AND NOT EXISTS (
      SELECT 1 FROM active_work aw WHERE aw.component_id = c.component_id
    )
),
active_backlog AS (
  SELECT c.component_id, c.component_no, c.current_status, cm.model_code,
         mr.status AS backlog_type,
         mr.maintenance_id,
         mr.status AS maintenance_status,
         CASE WHEN mr.status = 'open' THEN mr.sent_at ELSE mr.started_at END AS waiting_since,
         mr.responsible_by
  FROM active_work mr
  JOIN component c ON c.component_id = mr.component_id
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE c.component_no LIKE 'QTEST-%'
),
all_backlog AS (
  SELECT * FROM pending_without_order
  UNION ALL
  SELECT * FROM active_backlog
)
SELECT 'Q08_BACKLOG' AS query_name,
       ab.component_no,
       ab.model_code,
       ab.current_status,
       ab.backlog_type,
       ab.maintenance_id,
       ab.maintenance_status,
       ab.waiting_since,
       TIMESTAMPDIFF(HOUR, ab.waiting_since, @q_as_of_time) AS age_hours,
       CASE
         WHEN ab.backlog_type = 'missing_order' THEN 'missing_order'
         WHEN TIMESTAMPDIFF(HOUR, ab.waiting_since, @q_as_of_time) >= @q_overdue_threshold_hours THEN 'overdue'
         WHEN TIMESTAMPDIFF(HOUR, ab.waiting_since, @q_as_of_time) >= @q_warning_threshold_hours THEN 'warning'
         ELSE 'normal'
       END AS risk_category,
       ou.operator_no AS responsible_operator_no,
       @q_warning_threshold_hours AS warning_threshold_hours,
       @q_overdue_threshold_hours AS overdue_threshold_hours
FROM all_backlog ab
LEFT JOIN operator_user ou ON ou.operator_id = ab.responsible_by
ORDER BY risk_category, component_no;

-- Q09
-- 中文名称：退役分析。
-- 业务目的：按型号和原因统计普通退役、不可修复退役、日历服役周期、装机时长和飞行时长。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：全部 QTEST 退役部件。
-- 固定测试参数：无。
-- 涉及表：component, component_model, retirement_record, maintenance_record, installation_record, flight_log。
-- 时间口径：区分 calendar_service_duration、installation_duration、flight_usage_duration。
-- 连接口径：按型号和退役原因聚合。
-- 去重口径：安装时长和飞行时长先按部件聚合，再与退役记录 JOIN。
-- 空结果行为：无退役记录返回 0 行。
-- 统计解释边界：退役分布只描述 QTEST 数据。
WITH installation_hours AS (
  SELECT ir.component_id,
         SUM(TIMESTAMPDIFF(MINUTE, ir.installed_at, COALESCE(ir.removed_at, @q_as_of_time))) / 60.0 AS installation_hours
  FROM installation_record ir
  WHERE ir.component_id BETWEEN 9401 AND 9450
  GROUP BY ir.component_id
),
flight_hours AS (
  SELECT ir.component_id,
         SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0 AS flight_hours
  FROM installation_record ir
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  WHERE ir.component_id BETWEEN 9401 AND 9450
  GROUP BY ir.component_id
),
retired_components AS (
  SELECT c.component_id, c.component_no, cm.model_code, cm.design_life_hours,
         rr.reason, rr.source_maintenance_id, c.inbound_at, rr.retired_at,
         TIMESTAMPDIFF(DAY, c.inbound_at, rr.retired_at) AS calendar_service_days,
         COALESCE(ih.installation_hours, 0) AS installation_hours,
         COALESCE(fh.flight_hours, 0) AS flight_hours
  FROM retirement_record rr
  JOIN component c ON c.component_id = rr.component_id
  JOIN component_model cm ON cm.model_id = c.model_id
  LEFT JOIN installation_hours ih ON ih.component_id = c.component_id
  LEFT JOIN flight_hours fh ON fh.component_id = c.component_id
  WHERE c.component_no LIKE 'QTEST-%'
)
SELECT 'Q09_RETIREMENT_ANALYSIS' AS query_name,
       model_code,
       reason,
       COUNT(*) AS retired_count,
       SUM(source_maintenance_id IS NULL) AS normal_retirement_count,
       SUM(source_maintenance_id IS NOT NULL) AS irreparable_retirement_count,
       AVG(calendar_service_days) AS avg_calendar_service_days,
       MIN(calendar_service_days) AS min_calendar_service_days,
       MAX(calendar_service_days) AS max_calendar_service_days,
       AVG(installation_hours) AS avg_installation_hours,
       AVG(flight_hours) AS avg_flight_hours,
       SUM(flight_hours >= design_life_hours) AS reached_or_exceeded_design_life_count,
       SUM(flight_hours < design_life_hours) AS below_design_life_retirement_count
FROM retired_components
GROUP BY model_code, reason
ORDER BY model_code, reason;

-- Q10
-- 中文名称：操作员业务责任统计。
-- 业务目的：按操作员统计安装、拆卸、维修工单责任、解除待维修和退役审批责任。
-- 数据来源：QTEST 确定性合成 fixture。
-- 输入参数：全部 QTEST 操作员。
-- 固定测试参数：无。
-- 涉及表：operator_user, installation_record, maintenance_record, maintenance_release_record, retirement_record。
-- 时间口径：最近责任事件取各责任事实中的最大业务时间。
-- 连接口径：各责任类型单独聚合后合并。
-- 去重口径：每条业务记录在对应责任类型中只统计一次。
-- 空结果行为：无责任事件的 QTEST 操作员显示 0。
-- 统计解释边界：maintenance_record.responsible_by 是工单负责人，不等于维修完成操作人。
WITH install_counts AS (
  SELECT installed_by AS operator_id, COUNT(*) AS install_count, MAX(installed_at) AS latest_event_time
  FROM installation_record
  WHERE position_code LIKE 'QTEST-%'
  GROUP BY installed_by
),
remove_counts AS (
  SELECT removed_by AS operator_id, COUNT(*) AS remove_count, MAX(removed_at) AS latest_event_time
  FROM installation_record
  WHERE position_code LIKE 'QTEST-%'
    AND removed_by IS NOT NULL
  GROUP BY removed_by
),
maintenance_counts AS (
  SELECT responsible_by AS operator_id, COUNT(*) AS maintenance_work_order_count, MAX(created_at) AS latest_event_time
  FROM maintenance_record
  WHERE fault_description LIKE 'QTEST%'
  GROUP BY responsible_by
),
release_counts AS (
  SELECT released_by AS operator_id, COUNT(*) AS release_count, MAX(released_at) AS latest_event_time
  FROM maintenance_release_record
  WHERE release_reason LIKE 'QTEST%'
  GROUP BY released_by
),
approval_counts AS (
  SELECT approved_by AS operator_id, COUNT(*) AS retirement_approval_count, MAX(retired_at) AS latest_event_time
  FROM retirement_record
  WHERE reason LIKE 'QTEST%'
  GROUP BY approved_by
)
SELECT 'Q10_OPERATOR_RESPONSIBILITY' AS query_name,
       ou.operator_no,
       ou.name,
       ou.is_active,
       COALESCE(ic.install_count, 0) AS install_count,
       COALESCE(rc.remove_count, 0) AS remove_count,
       COALESCE(mc.maintenance_work_order_count, 0) AS maintenance_work_order_count,
       COALESCE(rel.release_count, 0) AS release_count,
       COALESCE(ac.retirement_approval_count, 0) AS retirement_approval_count,
       COALESCE(ic.install_count, 0)
       + COALESCE(rc.remove_count, 0)
       + COALESCE(mc.maintenance_work_order_count, 0)
       + COALESCE(rel.release_count, 0)
       + COALESCE(ac.retirement_approval_count, 0) AS total_responsibility_event_count,
       GREATEST(
         COALESCE(ic.latest_event_time, CAST('1000-01-01 00:00:00' AS DATETIME)),
         COALESCE(rc.latest_event_time, CAST('1000-01-01 00:00:00' AS DATETIME)),
         COALESCE(mc.latest_event_time, CAST('1000-01-01 00:00:00' AS DATETIME)),
         COALESCE(rel.latest_event_time, CAST('1000-01-01 00:00:00' AS DATETIME)),
         COALESCE(ac.latest_event_time, CAST('1000-01-01 00:00:00' AS DATETIME))
       ) AS latest_responsibility_event_time
FROM operator_user ou
LEFT JOIN install_counts ic ON ic.operator_id = ou.operator_id
LEFT JOIN remove_counts rc ON rc.operator_id = ou.operator_id
LEFT JOIN maintenance_counts mc ON mc.operator_id = ou.operator_id
LEFT JOIN release_counts rel ON rel.operator_id = ou.operator_id
LEFT JOIN approval_counts ac ON ac.operator_id = ou.operator_id
WHERE ou.operator_no LIKE 'QTEST-%'
ORDER BY total_responsibility_event_count DESC, ou.operator_no;

