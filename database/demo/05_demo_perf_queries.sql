-- Phase 8.6: core-query performance verification for the 10k-level demo dataset.
-- Read-only script: it does not modify business data or database objects.
-- Run after database/demo/04_demo_scale_10k.sql on MySQL 8.0.45.
-- EXPLAIN ANALYZE executes each query for measurement; the following SELECT displays its result.
-- Run repeatedly under the same environment when comparing cold/warm-cache observations.

USE aviation_maintenance_demo;

SELECT DATABASE() AS current_database, VERSION() AS mysql_version;
SELECT COUNT(*) AS scale_component_count
FROM component
WHERE component_no LIKE 'DEMO-SCALE-C-%';

-- Query 1: 部件完整生命周期追溯
-- Purpose: 验证多表连接下单个部件从入库、安装、飞行、维修到退役的完整历史查询性能。
-- Target: DEMO-SCALE-C-1201，包含关闭安装、飞行、不可修复维修和来源退役记录。
-- Expected evidence: 保存执行计划、actual time、rows 和 loops；不得预填虚假耗时。
EXPLAIN ANALYZE
WITH target_component AS (
  SELECT c.component_id, c.component_no, c.batch_no, c.inbound_at, c.current_status,
         cm.model_code, cm.model_name
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE c.component_no = 'DEMO-SCALE-C-1201'
),
flight_summary AS (
  SELECT ir.component_id,
         MIN(fl.takeoff_time) AS first_flight_time,
         COUNT(DISTINCT fl.flight_id) AS flight_count,
         SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0 AS flight_hours
  FROM installation_record ir
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  GROUP BY ir.component_id
),
events AS (
  SELECT tc.component_no, tc.model_code, tc.inbound_at AS event_time, 10 AS event_order,
         'INBOUND' AS event_type,
         CONCAT('batch=', tc.batch_no) AS event_description,
         NULL AS aircraft_no, NULL AS position_code, NULL AS operator_no
  FROM target_component tc
  UNION ALL
  SELECT tc.component_no, tc.model_code, ir.installed_at, 20, 'INSTALL', ir.install_reason,
         a.aircraft_no, ir.position_code, ou.operator_no
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN operator_user ou ON ou.operator_id = ir.installed_by
  UNION ALL
  SELECT tc.component_no, tc.model_code, ir.removed_at, 30, 'REMOVE', ir.remove_reason,
         a.aircraft_no, ir.position_code, ou.operator_no
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN operator_user ou ON ou.operator_id = ir.removed_by
  WHERE ir.removed_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, tc.model_code, fs.first_flight_time, 35, 'FLIGHT_SUMMARY',
         CONCAT('flight_count=', fs.flight_count, ', flight_hours=', ROUND(fs.flight_hours, 2)),
         NULL, NULL, NULL
  FROM target_component tc
  JOIN flight_summary fs ON fs.component_id = tc.component_id
  UNION ALL
  SELECT tc.component_no, tc.model_code, mr.created_at, 40, 'MAINTENANCE_CREATED',
         CONCAT(mr.maintenance_type, ': ', mr.fault_description), NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by
  UNION ALL
  SELECT tc.component_no, tc.model_code, mr.started_at, 50, 'MAINTENANCE_STARTED',
         CONCAT('maintenance_id=', mr.maintenance_id), NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by
  WHERE mr.started_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, tc.model_code, mr.completed_at, 60, 'MAINTENANCE_COMPLETED',
         CONCAT('result=', mr.result), NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by
  WHERE mr.completed_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, tc.model_code, rr.retired_at, 70, 'RETIRED', rr.reason,
         NULL, NULL, ou.operator_no
  FROM target_component tc
  JOIN retirement_record rr ON rr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = rr.approved_by
)
SELECT component_no, model_code, event_time, event_type, event_description,
       aircraft_no, position_code, operator_no
FROM events
ORDER BY event_time, event_order, event_type;

WITH target_component AS (
  SELECT c.component_id, c.component_no, c.batch_no, c.inbound_at, c.current_status,
         cm.model_code, cm.model_name
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE c.component_no = 'DEMO-SCALE-C-1201'
),
flight_summary AS (
  SELECT ir.component_id, MIN(fl.takeoff_time) AS first_flight_time,
         COUNT(DISTINCT fl.flight_id) AS flight_count,
         SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0 AS flight_hours
  FROM installation_record ir
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  GROUP BY ir.component_id
),
events AS (
  SELECT tc.component_no, tc.model_code, tc.inbound_at AS event_time, 10 AS event_order,
         'INBOUND' AS event_type, CONCAT('batch=', tc.batch_no) AS event_description,
         NULL AS aircraft_no, NULL AS position_code, NULL AS operator_no
  FROM target_component tc
  UNION ALL
  SELECT tc.component_no, tc.model_code, ir.installed_at, 20, 'INSTALL', ir.install_reason,
         a.aircraft_no, ir.position_code, ou.operator_no
  FROM target_component tc JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id JOIN operator_user ou ON ou.operator_id = ir.installed_by
  UNION ALL
  SELECT tc.component_no, tc.model_code, ir.removed_at, 30, 'REMOVE', ir.remove_reason,
         a.aircraft_no, ir.position_code, ou.operator_no
  FROM target_component tc JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id JOIN operator_user ou ON ou.operator_id = ir.removed_by
  WHERE ir.removed_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, tc.model_code, fs.first_flight_time, 35, 'FLIGHT_SUMMARY',
         CONCAT('flight_count=', fs.flight_count, ', flight_hours=', ROUND(fs.flight_hours, 2)), NULL, NULL, NULL
  FROM target_component tc JOIN flight_summary fs ON fs.component_id = tc.component_id
  UNION ALL
  SELECT tc.component_no, tc.model_code, mr.created_at, 40, 'MAINTENANCE_CREATED',
         CONCAT(mr.maintenance_type, ': ', mr.fault_description), NULL, NULL, ou.operator_no
  FROM target_component tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by
  UNION ALL
  SELECT tc.component_no, tc.model_code, mr.started_at, 50, 'MAINTENANCE_STARTED',
         CONCAT('maintenance_id=', mr.maintenance_id), NULL, NULL, ou.operator_no
  FROM target_component tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by WHERE mr.started_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, tc.model_code, mr.completed_at, 60, 'MAINTENANCE_COMPLETED',
         CONCAT('result=', mr.result), NULL, NULL, ou.operator_no
  FROM target_component tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = mr.responsible_by WHERE mr.completed_at IS NOT NULL
  UNION ALL
  SELECT tc.component_no, tc.model_code, rr.retired_at, 70, 'RETIRED', rr.reason,
         NULL, NULL, ou.operator_no
  FROM target_component tc JOIN retirement_record rr ON rr.component_id = tc.component_id
  JOIN operator_user ou ON ou.operator_id = rr.approved_by
)
SELECT component_no, model_code, event_time, event_type, event_description,
       aircraft_no, position_code, operator_no
FROM events
ORDER BY event_time, event_order, event_type;

-- Query 2: 部件时间段追溯
-- Purpose: 同时验证区间起止状态、区间事件明细、飞行次数和累计飞行小时。
-- Target interval: DEMO-SCALE-C-0001, [2024-01-01, 2025-08-01).
-- Semantics: 与阶段 8.5 一致，按历史事件重放起止状态；REMOVE 后状态是可用的估计值。
-- Expected evidence: 重点观察 installation/flight/maintenance 的区间连接与扫描行数。
EXPLAIN ANALYZE
WITH params AS (
  SELECT CAST('2024-01-01 00:00:00' AS DATETIME) AS start_time,
         CAST('2025-08-01 00:00:00' AS DATETIME) AS end_time
),
tc AS (
  SELECT c.component_id, c.component_no FROM component c
  WHERE c.component_no = 'DEMO-SCALE-C-0001'
),
state_events AS (
  SELECT c.inbound_at AS event_time, 10 AS state_order, 'available' AS status
  FROM tc JOIN component c ON c.component_id = tc.component_id
  UNION ALL
  SELECT ir.removed_at, 20, 'available'
  FROM tc JOIN installation_record ir ON ir.component_id = tc.component_id
  WHERE ir.removed_at IS NOT NULL
  UNION ALL
  SELECT ir.installed_at, 30, 'installed'
  FROM tc JOIN installation_record ir ON ir.component_id = tc.component_id
  UNION ALL
  SELECT mr.created_at, 40, 'maintenance_pending'
  FROM tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
  UNION ALL
  SELECT mr.started_at, 50, 'under_maintenance'
  FROM tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
  WHERE mr.started_at IS NOT NULL
  UNION ALL
  SELECT mr.completed_at, 60,
         CASE mr.result
           WHEN 'repaired' THEN 'available'
           WHEN 'needs_rework' THEN 'maintenance_pending'
           WHEN 'irreparable' THEN 'maintenance_pending'
         END
  FROM tc JOIN maintenance_record mr ON mr.component_id = tc.component_id
  WHERE mr.status = 'completed' AND mr.completed_at IS NOT NULL
  UNION ALL
  SELECT mrr.released_at, 70, 'available'
  FROM tc JOIN maintenance_release_record mrr ON mrr.component_id = tc.component_id
  UNION ALL
  SELECT rr.retired_at, 80, 'retired'
  FROM tc JOIN retirement_record rr ON rr.component_id = tc.component_id
),
boundary_states AS (
  SELECT tc.component_id,
    COALESCE((
      SELECT se.status FROM state_events se CROSS JOIN params p
      WHERE se.event_time <= p.start_time
      ORDER BY se.event_time DESC, se.state_order DESC LIMIT 1
    ), 'not_inbound') AS start_status,
    COALESCE((
      SELECT se.status FROM state_events se CROSS JOIN params p
      WHERE se.event_time <= p.end_time
      ORDER BY se.event_time DESC, se.state_order DESC LIMIT 1
    ), 'not_inbound') AS end_status
  FROM tc
),
events AS (
  SELECT c.inbound_at AS event_time, 10 AS event_order, 'INBOUND' AS event_type, 0.0 AS flight_hours
  FROM tc JOIN component c ON c.component_id = tc.component_id CROSS JOIN params p
  WHERE p.start_time <= c.inbound_at AND c.inbound_at < p.end_time
  UNION ALL
  SELECT ir.installed_at AS event_time, 20 AS event_order, 'INSTALL' AS event_type, 0.0 AS flight_hours
  FROM tc JOIN installation_record ir ON ir.component_id = tc.component_id CROSS JOIN params p
  WHERE p.start_time <= ir.installed_at AND ir.installed_at < p.end_time
  UNION ALL
  SELECT ir.removed_at, 40, 'REMOVE', 0.0
  FROM tc JOIN installation_record ir ON ir.component_id = tc.component_id CROSS JOIN params p
  WHERE ir.removed_at IS NOT NULL AND p.start_time <= ir.removed_at AND ir.removed_at < p.end_time
  UNION ALL
  SELECT mr.created_at, 50, 'MAINTENANCE_CREATED', 0.0
  FROM tc JOIN maintenance_record mr ON mr.component_id = tc.component_id CROSS JOIN params p
  WHERE p.start_time <= mr.created_at AND mr.created_at < p.end_time
  UNION ALL
  SELECT mr.started_at, 60, 'MAINTENANCE_STARTED', 0.0
  FROM tc JOIN maintenance_record mr ON mr.component_id = tc.component_id CROSS JOIN params p
  WHERE mr.started_at IS NOT NULL AND p.start_time <= mr.started_at AND mr.started_at < p.end_time
  UNION ALL
  SELECT mr.completed_at, 70, 'MAINTENANCE_COMPLETED', 0.0
  FROM tc JOIN maintenance_record mr ON mr.component_id = tc.component_id CROSS JOIN params p
  WHERE mr.completed_at IS NOT NULL AND p.start_time <= mr.completed_at AND mr.completed_at < p.end_time
  UNION ALL
  SELECT mrr.released_at, 80, 'MAINTENANCE_RELEASED', 0.0
  FROM tc JOIN maintenance_release_record mrr ON mrr.component_id = tc.component_id CROSS JOIN params p
  WHERE p.start_time <= mrr.released_at AND mrr.released_at < p.end_time
  UNION ALL
  SELECT fl.takeoff_time, 30, 'FLIGHT', TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time) / 60.0
  FROM tc JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN flight_log fl ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  CROSS JOIN params p
  WHERE p.start_time <= fl.takeoff_time AND fl.landing_time <= p.end_time
  UNION ALL
  SELECT rr.retired_at, 90, 'RETIREMENT', 0.0
  FROM tc JOIN retirement_record rr ON rr.component_id = tc.component_id CROSS JOIN params p
  WHERE p.start_time <= rr.retired_at AND rr.retired_at < p.end_time
)
SELECT tc.component_no, bs.start_status, bs.end_status, e.event_time, e.event_type,
       SUM(e.event_type = 'FLIGHT') OVER () AS interval_flight_count,
       ROUND(SUM(e.flight_hours) OVER (), 2) AS interval_flight_hours
FROM tc JOIN boundary_states bs ON bs.component_id = tc.component_id
CROSS JOIN events e
ORDER BY e.event_time, e.event_order, e.event_type;

WITH params AS (
  SELECT CAST('2024-01-01 00:00:00' AS DATETIME) AS start_time, CAST('2025-08-01 00:00:00' AS DATETIME) AS end_time
), tc AS (
  SELECT component_id, component_no FROM component WHERE component_no = 'DEMO-SCALE-C-0001'
), state_events AS (
  SELECT c.inbound_at event_time, 10 state_order, 'available' status FROM tc JOIN component c ON c.component_id=tc.component_id
  UNION ALL SELECT ir.removed_at,20,'available' FROM tc JOIN installation_record ir ON ir.component_id=tc.component_id WHERE ir.removed_at IS NOT NULL
  UNION ALL SELECT ir.installed_at,30,'installed' FROM tc JOIN installation_record ir ON ir.component_id=tc.component_id
  UNION ALL SELECT mr.created_at,40,'maintenance_pending' FROM tc JOIN maintenance_record mr ON mr.component_id=tc.component_id
  UNION ALL SELECT mr.started_at,50,'under_maintenance' FROM tc JOIN maintenance_record mr ON mr.component_id=tc.component_id WHERE mr.started_at IS NOT NULL
  UNION ALL SELECT mr.completed_at,60,CASE mr.result WHEN 'repaired' THEN 'available' WHEN 'needs_rework' THEN 'maintenance_pending' WHEN 'irreparable' THEN 'maintenance_pending' END FROM tc JOIN maintenance_record mr ON mr.component_id=tc.component_id WHERE mr.status='completed' AND mr.completed_at IS NOT NULL
  UNION ALL SELECT mrr.released_at,70,'available' FROM tc JOIN maintenance_release_record mrr ON mrr.component_id=tc.component_id
  UNION ALL SELECT rr.retired_at,80,'retired' FROM tc JOIN retirement_record rr ON rr.component_id=tc.component_id
), boundary_states AS (
  SELECT tc.component_id,
    COALESCE((SELECT se.status FROM state_events se CROSS JOIN params p WHERE se.event_time<=p.start_time ORDER BY se.event_time DESC,se.state_order DESC LIMIT 1),'not_inbound') start_status,
    COALESCE((SELECT se.status FROM state_events se CROSS JOIN params p WHERE se.event_time<=p.end_time ORDER BY se.event_time DESC,se.state_order DESC LIMIT 1),'not_inbound') end_status
  FROM tc
), events AS (
  SELECT c.inbound_at event_time,10 event_order,'INBOUND' event_type,0.0 flight_hours FROM tc JOIN component c ON c.component_id=tc.component_id CROSS JOIN params p WHERE p.start_time<=c.inbound_at AND c.inbound_at<p.end_time
  UNION ALL SELECT ir.installed_at,20,'INSTALL',0.0 FROM tc JOIN installation_record ir ON ir.component_id=tc.component_id CROSS JOIN params p WHERE p.start_time<=ir.installed_at AND ir.installed_at<p.end_time
  UNION ALL SELECT ir.removed_at,40,'REMOVE',0.0 FROM tc JOIN installation_record ir ON ir.component_id=tc.component_id CROSS JOIN params p WHERE ir.removed_at IS NOT NULL AND p.start_time<=ir.removed_at AND ir.removed_at<p.end_time
  UNION ALL SELECT mr.created_at,50,'MAINTENANCE_CREATED',0.0 FROM tc JOIN maintenance_record mr ON mr.component_id=tc.component_id CROSS JOIN params p WHERE p.start_time<=mr.created_at AND mr.created_at<p.end_time
  UNION ALL SELECT mr.started_at,60,'MAINTENANCE_STARTED',0.0 FROM tc JOIN maintenance_record mr ON mr.component_id=tc.component_id CROSS JOIN params p WHERE mr.started_at IS NOT NULL AND p.start_time<=mr.started_at AND mr.started_at<p.end_time
  UNION ALL SELECT mr.completed_at,70,'MAINTENANCE_COMPLETED',0.0 FROM tc JOIN maintenance_record mr ON mr.component_id=tc.component_id CROSS JOIN params p WHERE mr.completed_at IS NOT NULL AND p.start_time<=mr.completed_at AND mr.completed_at<p.end_time
  UNION ALL SELECT mrr.released_at,80,'MAINTENANCE_RELEASED',0.0 FROM tc JOIN maintenance_release_record mrr ON mrr.component_id=tc.component_id CROSS JOIN params p WHERE p.start_time<=mrr.released_at AND mrr.released_at<p.end_time
  UNION ALL SELECT fl.takeoff_time,30,'FLIGHT',TIMESTAMPDIFF(MINUTE,fl.takeoff_time,fl.landing_time)/60.0 FROM tc JOIN installation_record ir ON ir.component_id=tc.component_id JOIN flight_log fl ON fl.aircraft_id=ir.aircraft_id AND ir.installed_at<=fl.takeoff_time AND (ir.removed_at IS NULL OR fl.landing_time<=ir.removed_at) CROSS JOIN params p WHERE p.start_time<=fl.takeoff_time AND fl.landing_time<=p.end_time
  UNION ALL SELECT rr.retired_at,90,'RETIREMENT',0.0 FROM tc JOIN retirement_record rr ON rr.component_id=tc.component_id CROSS JOIN params p WHERE p.start_time<=rr.retired_at AND rr.retired_at<p.end_time
)
SELECT tc.component_no, bs.start_status, bs.end_status, e.event_time, e.event_type,
       SUM(e.event_type='FLIGHT') OVER () AS interval_flight_count,
       ROUND(SUM(e.flight_hours) OVER (),2) AS interval_flight_hours
FROM tc JOIN boundary_states bs ON bs.component_id=tc.component_id CROSS JOIN events e
ORDER BY e.event_time,e.event_order,e.event_type;

-- Query 3: 当前飞机装配清单
-- Purpose: 验证生成列唯一约束支持下 removed_at IS NULL 的当前装配查询。
-- Target: DEMO-SCALE-AC-003；预计返回 20 个当前装配位置。
-- Expected evidence: 记录连接顺序、索引使用、扫描行数与返回行数。
EXPLAIN ANALYZE
SELECT a.aircraft_no, ir.position_code, c.component_no, cm.model_code, cm.model_name, ir.installed_at
FROM aircraft a
JOIN installation_record ir ON ir.aircraft_id = a.aircraft_id AND ir.removed_at IS NULL
JOIN component c ON c.component_id = ir.component_id
JOIN component_model cm ON cm.model_id = c.model_id
WHERE a.aircraft_no = 'DEMO-SCALE-AC-003'
ORDER BY ir.position_code;

SELECT a.aircraft_no, ir.position_code, c.component_no, cm.model_code, cm.model_name, ir.installed_at
FROM aircraft a
JOIN installation_record ir ON ir.aircraft_id = a.aircraft_id AND ir.removed_at IS NULL
JOIN component c ON c.component_id = ir.component_id
JOIN component_model cm ON cm.model_id = c.model_id
WHERE a.aircraft_no = 'DEMO-SCALE-AC-003'
ORDER BY ir.position_code;

-- Query 4: 部件飞行使用统计
-- Purpose: 验证 flight_log 不保存 component_id 时，通过 aircraft_id + 完整安装区间推导飞行经历。
-- Required join: same aircraft, installed_at <= takeoff_time, and landing_time <= removed_at/null interval end.
-- Expected evidence: 记录 installation/flight 复合索引的使用和去重成本。
EXPLAIN ANALYZE
SELECT c.component_no,
       COUNT(DISTINCT fl.flight_id) AS flight_count,
       ROUND(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 2) AS total_flight_hours,
       MIN(fl.takeoff_time) AS first_flight_time,
       MAX(fl.landing_time) AS last_flight_time
FROM component c
JOIN installation_record ir ON ir.component_id = c.component_id
JOIN flight_log fl
  ON ir.aircraft_id = fl.aircraft_id
 AND ir.installed_at <= fl.takeoff_time
 AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
WHERE c.component_no = 'DEMO-SCALE-C-0001'
GROUP BY c.component_id, c.component_no;

SELECT c.component_no,
       COUNT(DISTINCT fl.flight_id) AS flight_count,
       ROUND(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 2) AS total_flight_hours,
       MIN(fl.takeoff_time) AS first_flight_time,
       MAX(fl.landing_time) AS last_flight_time
FROM component c
JOIN installation_record ir ON ir.component_id = c.component_id
JOIN flight_log fl
  ON ir.aircraft_id = fl.aircraft_id
 AND ir.installed_at <= fl.takeoff_time
 AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
WHERE c.component_no = 'DEMO-SCALE-C-0001'
GROUP BY c.component_id, c.component_no;

-- Query 5: 型号与类别维修统计
-- Purpose: 验证 1,500 张维修工单上的分组、条件聚合和维修耗时计算。
-- Metrics: work orders, completed, cancelled, irreparable, average completed duration.
-- Expected evidence: 观察 component/model/maintenance 连接与聚合临时结构。
EXPLAIN ANALYZE
SELECT cm.category, cm.model_code,
       COUNT(*) AS maintenance_count,
       SUM(mr.status = 'completed') AS completed_count,
       SUM(mr.status = 'cancelled') AS cancelled_count,
       SUM(mr.result = 'irreparable') AS irreparable_count,
       ROUND(AVG(CASE WHEN mr.status = 'completed'
         THEN TIMESTAMPDIFF(MINUTE, mr.started_at, mr.completed_at) / 60.0 END), 2) AS avg_maintenance_hours
FROM component_model cm
JOIN component c ON c.model_id = cm.model_id
JOIN maintenance_record mr ON mr.component_id = c.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
GROUP BY cm.category, cm.model_id, cm.model_code
ORDER BY maintenance_count DESC, cm.model_code;

SELECT cm.category, cm.model_code,
       COUNT(*) AS maintenance_count,
       SUM(mr.status = 'completed') AS completed_count,
       SUM(mr.status = 'cancelled') AS cancelled_count,
       SUM(mr.result = 'irreparable') AS irreparable_count,
       ROUND(AVG(CASE WHEN mr.status = 'completed'
         THEN TIMESTAMPDIFF(MINUTE, mr.started_at, mr.completed_at) / 60.0 END), 2) AS avg_maintenance_hours
FROM component_model cm
JOIN component c ON c.model_id = cm.model_id
JOIN maintenance_record mr ON mr.component_id = c.component_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
GROUP BY cm.category, cm.model_id, cm.model_code
ORDER BY maintenance_count DESC, cm.model_code;

-- Query 6: 退役原因统计
-- Purpose: 验证普通退役与不可修复来源退役的原因分布和型号分布。
-- Metrics: retired count, irreparable-source count, planned count, model count.
-- Expected evidence: 观察 retirement/component/model 连接、分组和来源工单判断。
EXPLAIN ANALYZE
SELECT rr.reason,
       COUNT(*) AS retired_count,
       SUM(rr.source_maintenance_id IS NOT NULL) AS irreparable_retirement_count,
       SUM(rr.reason = 'DEMO-SCALE 计划寿命退役') AS planned_retirement_count,
       COUNT(DISTINCT cm.model_id) AS affected_model_count
FROM retirement_record rr
JOIN component c ON c.component_id = rr.component_id
JOIN component_model cm ON cm.model_id = c.model_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
GROUP BY rr.reason
ORDER BY retired_count DESC, rr.reason;

SELECT rr.reason,
       COUNT(*) AS retired_count,
       SUM(rr.source_maintenance_id IS NOT NULL) AS irreparable_retirement_count,
       SUM(rr.reason = 'DEMO-SCALE 计划寿命退役') AS planned_retirement_count,
       COUNT(DISTINCT cm.model_id) AS affected_model_count
FROM retirement_record rr
JOIN component c ON c.component_id = rr.component_id
JOIN component_model cm ON cm.model_id = c.model_id
WHERE c.component_no LIKE 'DEMO-SCALE-C-%'
GROUP BY rr.reason
ORDER BY retired_count DESC, rr.reason;
