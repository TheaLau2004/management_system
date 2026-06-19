-- 阶段 8.2.7：首次创建答辩演示库。
-- 本脚本只创建 aviation_maintenance_demo，不创建表、不写入业务数据。
-- 禁止使用 mysql --force 或其他遇错继续选项。
-- MySQL 8.0 使用 utf8mb4_0900_ai_ci；较旧版本可人工改为 utf8mb4_unicode_ci。

CREATE DATABASE IF NOT EXISTS aviation_maintenance_demo
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_0900_ai_ci;

USE aviation_maintenance_demo;

SELECT DATABASE() AS current_database,
       'DEMO_DATABASE_CREATED_OR_ALREADY_EXISTS' AS create_result;
