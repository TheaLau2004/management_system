-- 阶段 8.2.7：demo 库结构、约束、触发器和存储过程安装入口。
-- 只能从 C:\management_system 项目根目录通过 MySQL 客户端执行。
-- 禁止使用 mysql --force；任一 SOURCE 文件失败时必须立即停止。
-- 本文件只允许 USE aviation_maintenance_demo。
--
-- 冻结核心为九表：aircraft、component_model、operator_user、component、
-- installation_record、maintenance_record、maintenance_release_record、
-- flight_log、retirement_record。
-- operation_audit_log 未进入已验收 schema，本文件不重新引入该扩展表。

USE aviation_maintenance_demo;

SELECT CASE
         WHEN DATABASE() = 'aviation_maintenance_demo' THEN 'ALLOWED_TARGET'
         ELSE 'STOP_WRONG_DATABASE'
       END AS target_database_check;

CREATE TABLE IF NOT EXISTS aircraft (
  aircraft_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  aircraft_no VARCHAR(64) NOT NULL,
  aircraft_model VARCHAR(100) NOT NULL,
  service_status VARCHAR(32) NOT NULL DEFAULT 'in_service',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT pk_aircraft PRIMARY KEY (aircraft_id),
  CONSTRAINT uk_aircraft_no UNIQUE (aircraft_no),
  CONSTRAINT ck_aircraft_service_status
    CHECK (service_status IN ('in_service', 'grounded', 'retired'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS component_model (
  model_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  model_code VARCHAR(64) NOT NULL,
  model_name VARCHAR(100) NOT NULL,
  category VARCHAR(64) NOT NULL,
  design_life_hours DECIMAL(10,2) NULL,
  maintenance_interval_hours DECIMAL(10,2) NULL,
  description TEXT NULL,
  CONSTRAINT pk_component_model PRIMARY KEY (model_id),
  CONSTRAINT uk_component_model_code UNIQUE (model_code),
  CONSTRAINT ck_component_model_category
    CHECK (category IN ('aerodynamic', 'structural', 'mechanical', 'avionics', 'hydraulic')),
  CONSTRAINT ck_component_model_design_life
    CHECK (design_life_hours IS NULL OR design_life_hours > 0),
  CONSTRAINT ck_component_model_maintenance_interval
    CHECK (maintenance_interval_hours IS NULL OR maintenance_interval_hours > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS operator_user (
  operator_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  operator_no VARCHAR(64) NOT NULL,
  name VARCHAR(100) NOT NULL,
  role VARCHAR(64) NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT pk_operator_user PRIMARY KEY (operator_id),
  CONSTRAINT uk_operator_user_no UNIQUE (operator_no),
  CONSTRAINT ck_operator_user_is_active CHECK (is_active IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS component (
  component_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  component_no VARCHAR(64) NOT NULL,
  model_id BIGINT UNSIGNED NOT NULL,
  batch_no VARCHAR(64) NOT NULL,
  manufacture_date DATE NULL,
  inbound_at DATETIME NOT NULL,
  current_status VARCHAR(32) NOT NULL DEFAULT 'available',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT pk_component PRIMARY KEY (component_id),
  CONSTRAINT uk_component_no UNIQUE (component_no),
  CONSTRAINT ck_component_current_status
    CHECK (current_status IN ('available', 'installed', 'maintenance_pending', 'under_maintenance', 'retired')),
  CONSTRAINT ck_component_manufacture_before_inbound
    CHECK (manufacture_date IS NULL OR manufacture_date <= DATE(inbound_at)),
  CONSTRAINT fk_component_model
    FOREIGN KEY (model_id) REFERENCES component_model (model_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  INDEX idx_component_model_id (model_id),
  INDEX idx_component_current_status (current_status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS installation_record (
  installation_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  component_id BIGINT UNSIGNED NOT NULL,
  aircraft_id BIGINT UNSIGNED NOT NULL,
  position_code VARCHAR(64) NOT NULL,
  installed_at DATETIME NOT NULL,
  removed_at DATETIME NULL,
  install_reason VARCHAR(255) NULL,
  remove_reason VARCHAR(255) NULL,
  installed_by BIGINT UNSIGNED NOT NULL,
  removed_by BIGINT UNSIGNED NULL,
  CONSTRAINT pk_installation_record PRIMARY KEY (installation_id),
  CONSTRAINT ck_installation_active_or_closed CHECK (
    (removed_at IS NULL AND removed_by IS NULL AND remove_reason IS NULL)
    OR
    (removed_at IS NOT NULL AND removed_by IS NOT NULL
      AND remove_reason IS NOT NULL AND removed_at > installed_at)
  ),
  CONSTRAINT fk_installation_component
    FOREIGN KEY (component_id) REFERENCES component (component_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_installation_aircraft
    FOREIGN KEY (aircraft_id) REFERENCES aircraft (aircraft_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_installation_installed_by
    FOREIGN KEY (installed_by) REFERENCES operator_user (operator_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_installation_removed_by
    FOREIGN KEY (removed_by) REFERENCES operator_user (operator_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  INDEX idx_installation_component_installed_at (component_id, installed_at),
  INDEX idx_installation_aircraft_position_installed_at (aircraft_id, position_code, installed_at),
  INDEX idx_installation_removed_at (removed_at),
  INDEX idx_installation_installed_by (installed_by),
  INDEX idx_installation_removed_by (removed_by)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS maintenance_record (
  maintenance_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  component_id BIGINT UNSIGNED NOT NULL,
  maintenance_type VARCHAR(64) NOT NULL,
  fault_description TEXT NOT NULL,
  status VARCHAR(32) NOT NULL,
  result VARCHAR(32) NULL,
  created_at DATETIME NOT NULL,
  sent_at DATETIME NOT NULL,
  started_at DATETIME NULL,
  completed_at DATETIME NULL,
  cancel_reason VARCHAR(255) NULL,
  responsible_by BIGINT UNSIGNED NOT NULL,
  CONSTRAINT pk_maintenance_record PRIMARY KEY (maintenance_id),
  CONSTRAINT ck_maintenance_status
    CHECK (status IN ('open', 'in_progress', 'completed', 'cancelled')),
  CONSTRAINT ck_maintenance_type
    CHECK (maintenance_type IN ('scheduled', 'corrective', 'inspection', 'overhaul', 'rework')),
  CONSTRAINT ck_maintenance_result
    CHECK (result IS NULL OR result IN ('repaired', 'needs_rework', 'irreparable')),
  CONSTRAINT ck_maintenance_status_fields CHECK (
    (status = 'open' AND started_at IS NULL AND completed_at IS NULL
      AND result IS NULL AND cancel_reason IS NULL)
    OR
    (status = 'in_progress' AND started_at IS NOT NULL AND completed_at IS NULL
      AND result IS NULL AND cancel_reason IS NULL)
    OR
    (status = 'completed' AND started_at IS NOT NULL AND completed_at IS NOT NULL
      AND result IS NOT NULL AND cancel_reason IS NULL)
    OR
    (status = 'cancelled' AND started_at IS NULL AND completed_at IS NULL
      AND result IS NULL AND cancel_reason IS NOT NULL)
  ),
  CONSTRAINT ck_maintenance_time_order CHECK (
    created_at <= sent_at
    AND (started_at IS NULL OR sent_at <= started_at)
    AND (completed_at IS NULL OR (started_at IS NOT NULL AND started_at < completed_at))
  ),
  CONSTRAINT fk_maintenance_component
    FOREIGN KEY (component_id) REFERENCES component (component_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_maintenance_responsible_by
    FOREIGN KEY (responsible_by) REFERENCES operator_user (operator_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  INDEX idx_maintenance_component_created_at (component_id, created_at),
  INDEX idx_maintenance_component_status (component_id, status),
  INDEX idx_maintenance_responsible_by (responsible_by)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS maintenance_release_record (
  release_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  component_id BIGINT UNSIGNED NOT NULL,
  released_at DATETIME NOT NULL,
  release_reason VARCHAR(255) NOT NULL,
  check_conclusion TEXT NOT NULL,
  released_by BIGINT UNSIGNED NOT NULL,
  remark TEXT NULL,
  CONSTRAINT pk_maintenance_release_record PRIMARY KEY (release_id),
  CONSTRAINT fk_release_component
    FOREIGN KEY (component_id) REFERENCES component (component_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_release_released_by
    FOREIGN KEY (released_by) REFERENCES operator_user (operator_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  INDEX idx_release_component_released_at (component_id, released_at),
  INDEX idx_release_released_by (released_by)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS flight_log (
  flight_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  aircraft_id BIGINT UNSIGNED NOT NULL,
  mission_no VARCHAR(64) NULL,
  mission_type VARCHAR(64) NULL,
  takeoff_time DATETIME NOT NULL,
  landing_time DATETIME NOT NULL,
  remark TEXT NULL,
  CONSTRAINT pk_flight_log PRIMARY KEY (flight_id),
  CONSTRAINT uk_flight_log_mission_no UNIQUE (mission_no),
  CONSTRAINT ck_flight_log_time_order CHECK (landing_time > takeoff_time),
  CONSTRAINT fk_flight_aircraft
    FOREIGN KEY (aircraft_id) REFERENCES aircraft (aircraft_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  INDEX idx_flight_aircraft_takeoff_landing (aircraft_id, takeoff_time, landing_time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS retirement_record (
  retirement_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  component_id BIGINT UNSIGNED NOT NULL,
  source_maintenance_id BIGINT UNSIGNED NULL,
  retired_at DATETIME NOT NULL,
  reason VARCHAR(255) NOT NULL,
  approved_by BIGINT UNSIGNED NOT NULL,
  remark TEXT NULL,
  CONSTRAINT pk_retirement_record PRIMARY KEY (retirement_id),
  CONSTRAINT uk_retirement_component UNIQUE (component_id),
  CONSTRAINT uk_retirement_source_maintenance UNIQUE (source_maintenance_id),
  CONSTRAINT fk_retirement_component
    FOREIGN KEY (component_id) REFERENCES component (component_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_retirement_source_maintenance
    FOREIGN KEY (source_maintenance_id) REFERENCES maintenance_record (maintenance_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_retirement_approved_by
    FOREIGN KEY (approved_by) REFERENCES operator_user (operator_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  INDEX idx_retirement_retired_at (retired_at),
  INDEX idx_retirement_approved_by (approved_by)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 以下三个 SOURCE 文件是阶段 4 已真实验收的冻结对象定义。
-- 它们不包含 USE 语句，因此继承本文件选定的 aviation_maintenance_demo。
SOURCE database/08_phase4_schema_extensions.sql;
SOURCE database/09_phase4_triggers.sql;
SOURCE database/10_phase4_procedures.sql;

SELECT DATABASE() AS current_database,
       'DEMO_SCHEMA_OBJECTS_CREATED' AS schema_result;
