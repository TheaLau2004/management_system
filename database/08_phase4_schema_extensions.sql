-- Phase 4 Step A redesigned schema extensions.
-- First-install migration only. Do not execute if precheck finds same-name objects.
-- Select target database manually before running.

ALTER TABLE installation_record
  ADD COLUMN active_component_id BIGINT UNSIGNED
    GENERATED ALWAYS AS (
      CASE WHEN removed_at IS NULL THEN component_id ELSE NULL END
    ) STORED,
  ADD COLUMN active_aircraft_id BIGINT UNSIGNED
    GENERATED ALWAYS AS (
      CASE WHEN removed_at IS NULL THEN aircraft_id ELSE NULL END
    ) STORED,
  ADD COLUMN active_position_code VARCHAR(64)
    GENERATED ALWAYS AS (
      CASE WHEN removed_at IS NULL THEN position_code ELSE NULL END
    ) STORED;

ALTER TABLE installation_record
  ADD UNIQUE KEY uk_installation_active_component (active_component_id),
  ADD UNIQUE KEY uk_installation_active_aircraft_position (active_aircraft_id, active_position_code),
  ADD INDEX idx_installation_component_period (component_id, installed_at, removed_at),
  ADD INDEX idx_installation_aircraft_position_period (aircraft_id, position_code, installed_at, removed_at);

ALTER TABLE maintenance_record
  ADD COLUMN active_maintenance_component_id BIGINT UNSIGNED
    GENERATED ALWAYS AS (
      CASE WHEN status IN ('open', 'in_progress') THEN component_id ELSE NULL END
    ) STORED;

ALTER TABLE maintenance_record
  ADD UNIQUE KEY uk_maintenance_active_component (active_maintenance_component_id);
