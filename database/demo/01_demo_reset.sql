-- 警告：本脚本只允许用于 aviation_maintenance_demo。
-- 不得修改 aviation_maintenance、aviation_maintenance_stage4_test 或 aviation_maintenance_perf。
-- 不得使用 mysql --force 或任何遇错继续选项。
-- 本脚本会删除 demo 库中的全部对象和数据；执行后必须重新运行 schema、seed、verify。

DROP DATABASE IF EXISTS aviation_maintenance_demo;

CREATE DATABASE aviation_maintenance_demo
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_0900_ai_ci;

USE aviation_maintenance_demo;

SELECT DATABASE() AS current_database,
       'DEMO_DATABASE_RESET_COMPLETE' AS reset_result;
