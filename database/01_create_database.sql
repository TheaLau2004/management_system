-- Phase 3: create official database only.
-- This script is repeatable and does not create the performance database.

CREATE DATABASE IF NOT EXISTS aviation_maintenance
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

USE aviation_maintenance;
