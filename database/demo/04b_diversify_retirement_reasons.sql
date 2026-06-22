-- 04b_diversify_retirement_reasons.sql
-- 将 DEMO-SCALE 退役原因改写为丰富的人类可读原因，让 Analytics 饼图更好看。
-- 仅修改 retirement_record.reason 文本字段，不改变外键关系和数量。
-- 目标库：aviation_maintenance_demo

USE aviation_maintenance_demo;

SELECT DATABASE() AS current_database;

-- 安全检查
SET @target_ok = DATABASE() = 'aviation_maintenance_demo';
SET @guard_sql = IF(
  @target_ok,
  'SELECT "TARGET_OK" AS diversify_guard',
  'SELECT * FROM diversify_stop_wrong_database'
);
PREPARE guard_stmt FROM @guard_sql;
EXECUTE guard_stmt;
DEALLOCATE PREPARE guard_stmt;

-- 统计改写前的分布
SELECT 'BEFORE' AS phase, reason, COUNT(*) AS cnt
FROM retirement_record
GROUP BY reason
ORDER BY cnt DESC;

START TRANSACTION;

-- DEMO-SCALE 计划寿命退役 (~100 records)
-- 切分为 4 类更生动的退役原因
UPDATE retirement_record
SET reason = '达到设计寿命，按适航指令正常退役'
WHERE reason = 'DEMO-SCALE 计划寿命退役'
  AND retirement_id % 4 = 0
LIMIT 30;

UPDATE retirement_record
SET reason = '疲劳开裂超标，经无损检测确认结构失效'
WHERE reason = 'DEMO-SCALE 计划寿命退役'
  AND retirement_id % 4 = 1
LIMIT 30;

UPDATE retirement_record
SET reason = '腐蚀超标，机翼环境长期高湿导致材料退化'
WHERE reason = 'DEMO-SCALE 计划寿命退役'
  AND retirement_id % 4 = 2
LIMIT 30;

UPDATE retirement_record
SET reason = '日历寿命到期，累计循环次数超过型号限制'
WHERE reason = 'DEMO-SCALE 计划寿命退役'
LIMIT 25;

-- DEMO-SCALE 经济性评估退役 (~100 records)
-- 切分为 3 类
UPDATE retirement_record
SET reason = '技术淘汰，新一代航电设备已列装替代'
WHERE reason = 'DEMO-SCALE 经济性评估退役'
  AND retirement_id % 3 = 0
LIMIT 40;

UPDATE retirement_record
SET reason = '经济性评估退役，单次维修成本已超过残值'
WHERE reason = 'DEMO-SCALE 经济性评估退役'
  AND retirement_id % 3 = 1
LIMIT 40;

UPDATE retirement_record
SET reason = '备件停供，型号已停产且无可用替代件'
WHERE reason = 'DEMO-SCALE 经济性评估退役'
LIMIT 30;

-- DEMO-SCALE 不可修复退役 (~80 records)
-- 切分为 3 类
UPDATE retirement_record
SET reason = '不可修复损坏，核心组件烧毁无修复价值'
WHERE reason = 'DEMO-SCALE 不可修复退役'
  AND retirement_id % 3 = 0
LIMIT 30;

UPDATE retirement_record
SET reason = '材料疲劳断裂，关键承力件出现贯穿性裂纹'
WHERE reason = 'DEMO-SCALE 不可修复退役'
  AND retirement_id % 3 = 1
LIMIT 30;

UPDATE retirement_record
SET reason = '腐蚀导致不可修复，密封失效引起内部严重锈蚀'
WHERE reason = 'DEMO-SCALE 不可修复退役'
LIMIT 25;

-- 确认没有遗漏的 DEMO-SCALE 原因
SELECT 'AFTER' AS phase, reason, COUNT(*) AS cnt
FROM retirement_record
GROUP BY reason
ORDER BY cnt DESC;

-- 最后清理剩余的 DEMO-SCALE 前缀（如有残余）
UPDATE retirement_record
SET reason = CONCAT('不可修复损坏（编号', retirement_id, '）')
WHERE reason LIKE 'DEMO-SCALE%';

COMMIT;

SELECT 'Diversify complete' AS result;
