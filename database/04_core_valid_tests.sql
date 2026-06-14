-- Phase 3: valid tests.
-- Intended to succeed when run after 01_create_database.sql, 02_core_schema.sql, and 03_core_seed.sql.
-- Test rows use the 9000 id range and are rolled back to avoid polluting demonstration data.

USE aviation_maintenance;

START TRANSACTION;

-- V01
-- Purpose: query all core tables.
-- Expected result: all SELECT statements succeed.
SELECT COUNT(*) AS aircraft_count FROM aircraft;
SELECT COUNT(*) AS component_model_count FROM component_model;
SELECT COUNT(*) AS component_count FROM component;
SELECT COUNT(*) AS operator_user_count FROM operator_user;
SELECT COUNT(*) AS installation_record_count FROM installation_record;
SELECT COUNT(*) AS maintenance_record_count FROM maintenance_record;
SELECT COUNT(*) AS maintenance_release_record_count FROM maintenance_release_record;
SELECT COUNT(*) AS flight_log_count FROM flight_log;
SELECT COUNT(*) AS retirement_record_count FROM retirement_record;

-- V02
-- Purpose: insert a legal aircraft.
-- Expected result: succeeds.
INSERT INTO aircraft (aircraft_id, aircraft_no, aircraft_model, service_status, created_at)
VALUES (9001, 'AC-T-9001', 'UAV-T', 'in_service', '2026-05-01 08:00:00');

-- V03
-- Purpose: insert a legal component model.
-- Expected result: succeeds.
INSERT INTO component_model (
  model_id, model_code, model_name, category, design_life_hours, maintenance_interval_hours, description
) VALUES (
  9001, 'MD-T-9001', 'Test Mechanical Model', 'mechanical', 900.00, 90.00, 'Valid test model.'
);

-- V04
-- Purpose: insert legal components.
-- Expected result: succeeds.
INSERT INTO component (component_id, component_no, model_id, batch_no, manufacture_date, inbound_at, current_status, created_at) VALUES
  (9001, 'CMP-T-9001', 9001, 'BATCH-T-01', '2026-04-01', '2026-05-01 09:00:00', 'available', '2026-05-01 09:00:00'),
  (9002, 'CMP-T-9002', 9001, 'BATCH-T-02', '2026-04-02', '2026-05-01 09:10:00', 'available', '2026-05-01 09:10:00'),
  (9003, 'CMP-T-9003', 9001, 'BATCH-T-03', '2026-04-03', '2026-05-01 09:20:00', 'available', '2026-05-01 09:20:00'),
  (9004, 'CMP-T-9004', 9001, 'BATCH-T-04', '2026-04-04', '2026-05-01 09:30:00', 'available', '2026-05-01 09:30:00'),
  (9005, 'CMP-T-9005', 9001, 'BATCH-T-05', '2026-04-05', '2026-05-01 09:40:00', 'available', '2026-05-01 09:40:00');

-- V05
-- Purpose: insert a legal active installation record.
-- Expected result: succeeds because removed fields are all NULL and component status is updated in the same test transaction.
UPDATE component
SET current_status = 'installed'
WHERE component_id = 9001;

INSERT INTO installation_record (
  installation_id, component_id, aircraft_id, position_code,
  installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
) VALUES (
  9001, 9001, 9001, 'TEST-POS-A', '2026-05-02 08:00:00', NULL, 'Valid active installation.', NULL, 101, NULL
);

-- V06
-- Purpose: insert a legal closed installation record.
-- Expected result: succeeds because removed_at, removed_by and remove_reason are complete.
INSERT INTO installation_record (
  installation_id, component_id, aircraft_id, position_code,
  installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
) VALUES (
  9002, 9002, 9001, 'TEST-POS-B', '2026-05-02 08:00:00', '2026-05-03 08:00:00',
  'Valid closed installation.', 'Valid removal reason.', 101, 102
);

-- V07
-- Purpose: insert a legal open maintenance work order.
-- Expected result: succeeds because component is first marked maintenance_pending in the same test transaction.
UPDATE component
SET current_status = 'maintenance_pending'
WHERE component_id = 9003;

INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9001, 9003, 'corrective', 'Valid open work order.', 'open', NULL,
  '2026-05-04 08:00:00', '2026-05-04 09:00:00', NULL, NULL, NULL, 103
);

-- V08
-- Purpose: simulate a complete repaired maintenance flow.
-- Expected result: succeeds and keeps status/history synchronized inside this test transaction.
UPDATE component
SET current_status = 'maintenance_pending'
WHERE component_id = 9004;

INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9002, 9004, 'scheduled', 'Valid repaired workflow test.', 'open', NULL,
  '2026-05-04 08:00:00', '2026-05-04 09:00:00', NULL, NULL, NULL, 103
);

UPDATE maintenance_record
SET status = 'in_progress',
    started_at = '2026-05-04 10:00:00'
WHERE maintenance_id = 9002;

UPDATE component
SET current_status = 'under_maintenance'
WHERE component_id = 9004;

UPDATE maintenance_record
SET status = 'completed',
    result = 'repaired',
    completed_at = '2026-05-04 15:00:00'
WHERE maintenance_id = 9002;

UPDATE component
SET current_status = 'available'
WHERE component_id = 9004;

-- V09
-- Purpose: insert a legal maintenance release record.
-- Expected result: succeeds because this component has no open or in_progress work order.
INSERT INTO component (component_id, component_no, model_id, batch_no, manufacture_date, inbound_at, current_status, created_at)
VALUES (9007, 'CMP-T-9007', 9001, 'BATCH-T-07', '2026-04-07', '2026-05-01 10:00:00', 'maintenance_pending', '2026-05-01 10:00:00');

INSERT INTO maintenance_release_record (
  release_id, component_id, released_at, release_reason, check_conclusion, released_by, remark
) VALUES (
  9001, 9007, '2026-05-05 10:00:00', 'No fault found in test inspection.',
  'Released after test inspection.', 105, 'Valid release test.'
);

UPDATE component
SET current_status = 'available'
WHERE component_id = 9007;

-- V10
-- Purpose: insert a legal flight log.
-- Expected result: succeeds because landing_time is later than takeoff_time.
INSERT INTO flight_log (
  flight_id, aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark
) VALUES (
  9001, 9001, 'FL-T-9001', 'test', '2026-05-06 10:00:00', '2026-05-06 12:00:00', 'Valid flight log test.'
);

-- V11
-- Purpose: insert a legal non-maintenance retirement record.
-- Expected result: succeeds because component_id is unique, source_maintenance_id is NULL, and status is updated in the same test transaction.
UPDATE component
SET current_status = 'retired'
WHERE component_id = 9005;

INSERT INTO retirement_record (
  retirement_id, component_id, source_maintenance_id, retired_at, reason, approved_by, remark
) VALUES (
  9001, 9005, NULL, '2026-05-07 10:00:00', 'Administrative retirement test.', 104, 'Valid non-maintenance retirement.'
);

-- V12
-- Purpose: simulate complete irreparable maintenance and retirement flow.
-- Expected result: succeeds and expresses the same-component completed + irreparable source before retirement.
INSERT INTO component (component_id, component_no, model_id, batch_no, manufacture_date, inbound_at, current_status, created_at)
VALUES (9006, 'CMP-T-9006', 9001, 'BATCH-T-06', '2026-04-06', '2026-05-01 09:50:00', 'available', '2026-05-01 09:50:00');

UPDATE component
SET current_status = 'maintenance_pending'
WHERE component_id = 9006;

INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9003, 9006, 'corrective', 'Valid irreparable workflow test.', 'open', NULL,
  '2026-05-08 08:00:00', '2026-05-08 09:00:00', NULL, NULL, NULL, 103
);

UPDATE maintenance_record
SET status = 'in_progress',
    started_at = '2026-05-08 10:00:00'
WHERE maintenance_id = 9003;

UPDATE component
SET current_status = 'under_maintenance'
WHERE component_id = 9006;

UPDATE maintenance_record
SET status = 'completed',
    result = 'irreparable',
    completed_at = '2026-05-08 15:00:00'
WHERE maintenance_id = 9003;

INSERT INTO retirement_record (
  retirement_id, component_id, source_maintenance_id, retired_at, reason, approved_by, remark
) VALUES (
  9002, 9006, 9003, '2026-05-09 10:00:00', 'Irreparable test retirement.', 104, 'Valid source_maintenance_id test.'
);

UPDATE component
SET current_status = 'retired'
WHERE component_id = 9006;

-- V13
-- Purpose: query lifecycle sections without multiplying one-to-many rows.
-- Expected result: each section returns its own history rows in time order.
SET @life_component_no := 'CMP-AVN-002';
SET @life_component_id := (
  SELECT component_id
  FROM component
  WHERE component_no = @life_component_no
);

-- V13-A: basic information.
SELECT
  c.component_no,
  c.current_status,
  c.batch_no,
  c.inbound_at,
  cm.model_code,
  cm.model_name,
  cm.category
FROM component AS c
JOIN component_model AS cm ON cm.model_id = c.model_id
WHERE c.component_id = @life_component_id;

-- V13-B: installation history.
SELECT
  ir.installation_id,
  a.aircraft_no,
  ir.position_code,
  ir.installed_at,
  ir.removed_at,
  installer.operator_no AS installed_by,
  remover.operator_no AS removed_by,
  ir.remove_reason
FROM installation_record AS ir
JOIN aircraft AS a ON a.aircraft_id = ir.aircraft_id
JOIN operator_user AS installer ON installer.operator_id = ir.installed_by
LEFT JOIN operator_user AS remover ON remover.operator_id = ir.removed_by
WHERE ir.component_id = @life_component_id
ORDER BY ir.installed_at;

-- V13-C: maintenance history.
SELECT
  mr.maintenance_id,
  mr.maintenance_type,
  mr.status,
  mr.result,
  mr.created_at,
  mr.sent_at,
  mr.started_at,
  mr.completed_at,
  ou.operator_no AS responsible_by
FROM maintenance_record AS mr
JOIN operator_user AS ou ON ou.operator_id = mr.responsible_by
WHERE mr.component_id = @life_component_id
ORDER BY mr.created_at;

-- V13-D: maintenance release history.
SELECT
  mrr.release_id,
  mrr.released_at,
  mrr.release_reason,
  mrr.check_conclusion,
  ou.operator_no AS released_by
FROM maintenance_release_record AS mrr
JOIN operator_user AS ou ON ou.operator_id = mrr.released_by
WHERE mrr.component_id = @life_component_id
ORDER BY mrr.released_at;

-- V13-E: retirement information.
SELECT
  rr.retirement_id,
  rr.retired_at,
  rr.reason,
  approver.operator_no AS approved_by,
  source_mr.maintenance_id AS source_maintenance_id,
  source_mr.result AS source_maintenance_result
FROM retirement_record AS rr
JOIN operator_user AS approver ON approver.operator_id = rr.approved_by
LEFT JOIN maintenance_record AS source_mr ON source_mr.maintenance_id = rr.source_maintenance_id
WHERE rr.component_id = @life_component_id;

ROLLBACK;
