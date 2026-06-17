-- 阶段 4 Step B 测试库重建脚本。
-- 本脚本是破坏性测试库重建脚本，只能由人工确认后执行。
-- 只允许删除并重建 aviation_maintenance_stage4_test。
-- 不得用于 aviation_maintenance 或 aviation_maintenance_perf。
-- 执行前人工确认：当前操作目标确实只是阶段 4 可丢弃测试库。

SELECT 'aviation_maintenance_stage4_test' AS database_to_rebuild;

DROP DATABASE IF EXISTS aviation_maintenance_stage4_test;

CREATE DATABASE aviation_maintenance_stage4_test
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

USE aviation_maintenance_stage4_test;
