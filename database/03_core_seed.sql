-- Phase 3: small deterministic demonstration data.
-- These rows are for classroom demonstration only, not production data and not performance data.
-- Re-running this script updates the fixed demonstration rows with the same IDs and business numbers.
-- Do not use it repeatedly in an environment that already contains formal business data.

USE aviation_maintenance;

INSERT INTO aircraft (aircraft_id, aircraft_no, aircraft_model, service_status, created_at) VALUES
  (101, 'AC-001', 'UAV-X1', 'in_service', '2026-01-01 09:00:00'),
  (102, 'AC-002', 'UAV-X2', 'grounded', '2026-01-01 09:10:00'),
  (103, 'AC-003', 'UAV-X1', 'in_service', '2026-01-01 09:20:00')
AS new
ON DUPLICATE KEY UPDATE
  aircraft_model = new.aircraft_model,
  service_status = new.service_status,
  created_at = new.created_at;

INSERT INTO component_model (model_id, model_code, model_name, category, design_life_hours, maintenance_interval_hours, description) VALUES
  (101, 'MD-AERO-CTRL', 'Aero Control Surface Segment', 'aerodynamic', 1200.00, 200.00, 'Aerodynamic control surface segment used for lifecycle demonstration.'),
  (102, 'MD-MECH-GEAR', 'Landing Gear Actuator', 'mechanical', 1500.00, 250.00, 'Mechanical actuator with design life and maintenance interval.'),
  (103, 'MD-HYD-PUMP', 'Hydraulic Pump Unit', 'hydraulic', 1000.00, 180.00, 'Hydraulic pump unit.'),
  (104, 'MD-AVN-SENSOR', 'Avionics Sensor Module', 'avionics', NULL, 300.00, 'Avionics sensor module.')
AS new
ON DUPLICATE KEY UPDATE
  model_name = new.model_name,
  category = new.category,
  design_life_hours = new.design_life_hours,
  maintenance_interval_hours = new.maintenance_interval_hours,
  description = new.description;

INSERT INTO operator_user (operator_id, operator_no, name, role, is_active, created_at) VALUES
  (101, 'OP-INS-001', 'Installer Zhang', 'installer', TRUE, '2026-01-01 08:00:00'),
  (102, 'OP-RMV-001', 'Remover Li', 'remover', TRUE, '2026-01-01 08:05:00'),
  (103, 'OP-MNT-001', 'Technician Wang', 'technician', TRUE, '2026-01-01 08:10:00'),
  (104, 'OP-APR-001', 'Approver Chen', 'approver', TRUE, '2026-01-01 08:15:00'),
  (105, 'OP-GEN-001', 'Generalist Zhao', 'multi_role', TRUE, '2026-01-01 08:20:00')
AS new
ON DUPLICATE KEY UPDATE
  name = new.name,
  role = new.role,
  is_active = new.is_active,
  created_at = new.created_at;

INSERT INTO component (component_id, component_no, model_id, batch_no, manufacture_date, inbound_at, current_status, created_at) VALUES
  (1001, 'CMP-AV-001', 101, 'BATCH-AERO-01', '2025-12-01', '2026-01-02 09:00:00', 'available', '2026-01-02 09:00:00'),
  (1002, 'CMP-ME-001', 102, 'BATCH-MECH-01', '2025-12-02', '2026-01-02 09:10:00', 'installed', '2026-01-02 09:10:00'),
  (1003, 'CMP-HY-001', 103, 'BATCH-HYD-01', '2025-12-03', '2026-01-02 09:20:00', 'maintenance_pending', '2026-01-02 09:20:00'),
  (1004, 'CMP-AVN-001', 104, 'BATCH-AVN-01', '2025-12-04', '2026-01-02 09:30:00', 'under_maintenance', '2026-01-02 09:30:00'),
  (1005, 'CMP-ME-002', 102, 'BATCH-MECH-02', '2025-11-20', '2026-01-02 09:40:00', 'retired', '2026-01-02 09:40:00'),
  (1006, 'CMP-HY-002', 103, 'BATCH-HYD-02', '2025-11-25', '2026-01-02 09:50:00', 'available', '2026-01-02 09:50:00'),
  (1007, 'CMP-AV-002', 101, 'BATCH-AERO-02', '2025-11-28', '2026-01-02 10:00:00', 'installed', '2026-01-02 10:00:00'),
  (1008, 'CMP-AVN-002', 104, 'BATCH-AVN-02', '2025-11-29', '2026-01-02 10:10:00', 'retired', '2026-01-02 10:10:00')
AS new
ON DUPLICATE KEY UPDATE
  model_id = new.model_id,
  batch_no = new.batch_no,
  manufacture_date = new.manufacture_date,
  inbound_at = new.inbound_at,
  current_status = new.current_status,
  created_at = new.created_at;

INSERT INTO installation_record (
  installation_id, component_id, aircraft_id, position_code,
  installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
) VALUES
  (2001, 1002, 101, 'GEAR-LEFT', '2026-01-10 08:00:00', NULL, 'Initial installation for AC-001 landing gear test.', NULL, 101, NULL),
  (2002, 1006, 102, 'HYD-BAY-1', '2026-01-05 08:00:00', '2026-02-01 10:00:00', 'Hydraulic system trial installation.', 'Routine removal after ground test.', 101, 102),
  (2003, 1007, 101, 'WING-LEFT', '2026-02-01 08:00:00', '2026-03-01 09:30:00', 'First aircraft fit check.', 'Transferred to another aircraft for comparison test.', 101, 102),
  (2004, 1007, 103, 'WING-LEFT', '2026-03-10 08:00:00', NULL, 'Reinstallation on AC-003 for continuing test.', NULL, 101, NULL),
  (2005, 1008, 102, 'AVN-BAY-2', '2026-01-03 08:00:00', '2026-01-15 14:00:00', 'Avionics validation flight preparation.', 'Removed after fault diagnosis.', 101, 102)
AS new
ON DUPLICATE KEY UPDATE
  component_id = new.component_id,
  aircraft_id = new.aircraft_id,
  position_code = new.position_code,
  installed_at = new.installed_at,
  removed_at = new.removed_at,
  install_reason = new.install_reason,
  remove_reason = new.remove_reason,
  installed_by = new.installed_by,
  removed_by = new.removed_by;

INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES
  (3001, 1003, 'corrective', 'Hydraulic pressure fluctuation after removal.', 'open', NULL, '2026-02-05 08:00:00', '2026-02-05 09:00:00', NULL, NULL, NULL, 103),
  (3002, 1004, 'inspection', 'Avionics sensor signal drift inspection.', 'in_progress', NULL, '2026-02-06 08:00:00', '2026-02-06 09:00:00', '2026-02-06 13:00:00', NULL, NULL, 103),
  (3003, 1006, 'scheduled', 'Scheduled hydraulic seal inspection.', 'completed', 'repaired', '2026-02-02 08:00:00', '2026-02-02 09:00:00', '2026-02-02 10:00:00', '2026-02-03 15:00:00', NULL, 103),
  (3004, 1006, 'inspection', 'Follow-up inspection required re-evaluation.', 'completed', 'needs_rework', '2026-02-04 08:00:00', '2026-02-04 09:00:00', '2026-02-04 10:00:00', '2026-02-04 16:00:00', NULL, 103),
  (3005, 1008, 'corrective', 'Avionics module board burnt beyond repair.', 'completed', 'irreparable', '2026-01-16 08:00:00', '2026-01-16 09:00:00', '2026-01-16 10:00:00', '2026-01-20 16:00:00', NULL, 103),
  (3006, 1006, 'rework', 'Rework order created after needs_rework result.', 'completed', 'repaired', '2026-02-05 08:00:00', '2026-02-05 09:00:00', '2026-02-05 10:00:00', '2026-02-05 15:00:00', NULL, 103),
  (3007, 1001, 'inspection', 'Suspected intermittent fault before release inspection.', 'cancelled', NULL, '2026-02-10 08:00:00', '2026-02-10 09:00:00', NULL, NULL, 'Fault was not reproduced before maintenance started.', 103)
AS new
ON DUPLICATE KEY UPDATE
  component_id = new.component_id,
  maintenance_type = new.maintenance_type,
  fault_description = new.fault_description,
  status = new.status,
  result = new.result,
  created_at = new.created_at,
  sent_at = new.sent_at,
  started_at = new.started_at,
  completed_at = new.completed_at,
  cancel_reason = new.cancel_reason,
  responsible_by = new.responsible_by;

INSERT INTO maintenance_release_record (
  release_id, component_id, released_at, release_reason, check_conclusion, released_by, remark
) VALUES
  (4001, 1001, '2026-02-10 11:00:00', 'No fault reproduced during bench inspection.', 'Component cleared for use after visual and functional check.', 105, 'Demonstrates independent maintenance_pending to available release history.')
AS new
ON DUPLICATE KEY UPDATE
  component_id = new.component_id,
  released_at = new.released_at,
  release_reason = new.release_reason,
  check_conclusion = new.check_conclusion,
  released_by = new.released_by,
  remark = new.remark;

INSERT INTO flight_log (
  flight_id, aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark
) VALUES
  (5001, 101, 'FL-20260210-001', 'test', '2026-02-10 10:00:00', '2026-02-10 12:00:00', 'AC-001 test flight during component 1007 first installation.'),
  (5002, 101, 'FL-20260305-001', 'training', '2026-03-05 09:00:00', '2026-03-05 11:00:00', 'AC-001 flight after component 1007 removal.'),
  (5003, 103, 'FL-20260315-001', 'test', '2026-03-15 10:00:00', '2026-03-15 12:30:00', 'AC-003 test flight during component 1007 reinstallation.'),
  (5004, 102, 'FL-20260110-001', 'ground_test', '2026-01-10 13:00:00', '2026-01-10 14:00:00', 'AC-002 short validation flight.'),
  (5005, 102, 'FL-20260120-001', 'test', '2026-01-20 09:00:00', '2026-01-20 10:45:00', 'AC-002 flight after component 1008 removal.')
AS new
ON DUPLICATE KEY UPDATE
  aircraft_id = new.aircraft_id,
  mission_type = new.mission_type,
  takeoff_time = new.takeoff_time,
  landing_time = new.landing_time,
  remark = new.remark;

INSERT INTO retirement_record (
  retirement_id, component_id, source_maintenance_id, retired_at, reason, approved_by, remark
) VALUES
  (6001, 1005, NULL, '2026-04-01 10:00:00', 'Reached design life threshold during demonstration review.', 104, 'Non-maintenance retirement example.'),
  (6002, 1008, 3005, '2026-01-21 10:00:00', 'Irreparable avionics damage confirmed by maintenance.', 104, 'Retirement triggered by maintenance_record 3005.')
AS new
ON DUPLICATE KEY UPDATE
  component_id = new.component_id,
  source_maintenance_id = new.source_maintenance_id,
  retired_at = new.retired_at,
  reason = new.reason,
  approved_by = new.approved_by,
  remark = new.remark;
