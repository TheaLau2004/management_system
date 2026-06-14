-- Phase 3: invalid tests.
-- Each numbered block is expected to fail.
-- Run each numbered test block separately.
-- After seeing the expected error, manually execute ROLLBACK; if your SQL client leaves the transaction open.
-- Alternatively, first confirm your client continues after errors and leaves the transaction in a state that can be rolled back.
-- Do not run this whole file at once in a client that stops after the first error.
-- Do not interpret expected errors as a failed design; the errors are the expected result.

USE aviation_maintenance;

-- I01
-- Purpose: duplicate aircraft_no.
-- Expected result: fails.
-- Blocked by: uk_aircraft_no.
START TRANSACTION;
INSERT INTO aircraft (aircraft_id, aircraft_no, aircraft_model, service_status)
VALUES (9901, 'AC-001', 'Duplicate Aircraft', 'in_service');
ROLLBACK;

-- I02
-- Purpose: duplicate model_code.
-- Expected result: fails.
-- Blocked by: uk_component_model_code.
START TRANSACTION;
INSERT INTO component_model (model_id, model_code, model_name, category)
VALUES (9901, 'MD-AERO-CTRL', 'Duplicate Model', 'aerodynamic');
ROLLBACK;

-- I03
-- Purpose: duplicate component_no.
-- Expected result: fails.
-- Blocked by: uk_component_no.
START TRANSACTION;
INSERT INTO component (component_id, component_no, model_id, batch_no, manufacture_date, inbound_at, current_status)
VALUES (9901, 'CMP-AV-001', 101, 'BATCH-DUP', '2026-01-01', '2026-01-02 08:00:00', 'available');
ROLLBACK;

-- I04
-- Purpose: component references nonexistent model_id.
-- Expected result: fails.
-- Blocked by: fk_component_model.
START TRANSACTION;
INSERT INTO component (component_id, component_no, model_id, batch_no, manufacture_date, inbound_at, current_status)
VALUES (9902, 'CMP-BAD-MODEL', 999999, 'BATCH-BAD', '2026-01-01', '2026-01-02 08:00:00', 'available');
ROLLBACK;

-- I05
-- Purpose: illegal component.current_status.
-- Expected result: fails.
-- Blocked by: ck_component_current_status.
START TRANSACTION;
INSERT INTO component (component_id, component_no, model_id, batch_no, manufacture_date, inbound_at, current_status)
VALUES (9903, 'CMP-BAD-STATUS', 101, 'BATCH-BAD', '2026-01-01', '2026-01-02 08:00:00', 'in_stock');
ROLLBACK;

-- I06
-- Purpose: design_life_hours <= 0.
-- Expected result: fails.
-- Blocked by: ck_component_model_design_life.
START TRANSACTION;
INSERT INTO component_model (model_id, model_code, model_name, category, design_life_hours)
VALUES (9902, 'MD-BAD-LIFE', 'Bad Life Model', 'mechanical', 0);
ROLLBACK;

-- I07
-- Purpose: closed installation with removed_at <= installed_at.
-- Expected result: fails.
-- Blocked by: ck_installation_active_or_closed.
START TRANSACTION;
INSERT INTO installation_record (
  installation_id, component_id, aircraft_id, position_code,
  installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
) VALUES (
  9901, 1001, 101, 'BAD-TIME', '2026-03-01 10:00:00', '2026-03-01 10:00:00',
  'Bad time test.', 'Bad removal.', 101, 102
);
ROLLBACK;

-- I08
-- Purpose: closed installation missing removed_by.
-- Expected result: fails.
-- Blocked by: ck_installation_active_or_closed.
START TRANSACTION;
INSERT INTO installation_record (
  installation_id, component_id, aircraft_id, position_code,
  installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
) VALUES (
  9902, 1001, 101, 'BAD-MISSING-REMOVER', '2026-03-01 10:00:00', '2026-03-02 10:00:00',
  'Missing remover test.', 'Removal reason exists.', 101, NULL
);
ROLLBACK;

-- I09
-- Purpose: closed installation missing remove_reason.
-- Expected result: fails.
-- Blocked by: ck_installation_active_or_closed.
START TRANSACTION;
INSERT INTO installation_record (
  installation_id, component_id, aircraft_id, position_code,
  installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
) VALUES (
  9903, 1001, 101, 'BAD-MISSING-REASON', '2026-03-01 10:00:00', '2026-03-02 10:00:00',
  'Missing reason test.', NULL, 101, 102
);
ROLLBACK;

-- I10
-- Purpose: active installation incorrectly fills removed_by or remove_reason.
-- Expected result: fails.
-- Blocked by: ck_installation_active_or_closed.
START TRANSACTION;
INSERT INTO installation_record (
  installation_id, component_id, aircraft_id, position_code,
  installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
) VALUES (
  9904, 1001, 101, 'BAD-ACTIVE-FIELDS', '2026-03-01 10:00:00', NULL,
  'Bad active fields test.', 'Should be null while active.', 101, 102
);
ROLLBACK;

-- I11
-- Purpose: illegal maintenance status.
-- Expected result: fails.
-- Blocked by: ck_maintenance_status and ck_maintenance_status_fields.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9901, 1001, 'corrective', 'Bad status test.', 'waiting', NULL,
  '2026-03-01 08:00:00', '2026-03-01 09:00:00', NULL, NULL, NULL, 103
);
ROLLBACK;

-- I12
-- Purpose: illegal maintenance result.
-- Expected result: fails.
-- Blocked by: ck_maintenance_result.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9902, 1001, 'corrective', 'Bad result test.', 'completed', 'partially_fixed',
  '2026-03-01 08:00:00', '2026-03-01 09:00:00', '2026-03-01 10:00:00', '2026-03-01 11:00:00', NULL, 103
);
ROLLBACK;

-- I13
-- Purpose: created_at > sent_at.
-- Expected result: fails.
-- Blocked by: ck_maintenance_time_order.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9903, 1001, 'corrective', 'Bad created/sent time test.', 'open', NULL,
  '2026-03-01 10:00:00', '2026-03-01 09:00:00', NULL, NULL, NULL, 103
);
ROLLBACK;

-- I14
-- Purpose: completed_at <= started_at.
-- Expected result: fails.
-- Blocked by: ck_maintenance_time_order.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9904, 1001, 'corrective', 'Bad completion time test.', 'completed', 'repaired',
  '2026-03-01 08:00:00', '2026-03-01 09:00:00', '2026-03-01 10:00:00', '2026-03-01 10:00:00', NULL, 103
);
ROLLBACK;

-- I15
-- Purpose: open maintenance work order incorrectly fills result.
-- Expected result: fails.
-- Blocked by: ck_maintenance_status_fields.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9905, 1001, 'corrective', 'Open with result test.', 'open', 'repaired',
  '2026-03-01 08:00:00', '2026-03-01 09:00:00', NULL, NULL, NULL, 103
);
ROLLBACK;

-- I16
-- Purpose: completed maintenance work order missing result.
-- Expected result: fails.
-- Blocked by: ck_maintenance_status_fields.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9906, 1001, 'corrective', 'Completed missing result test.', 'completed', NULL,
  '2026-03-01 08:00:00', '2026-03-01 09:00:00', '2026-03-01 10:00:00', '2026-03-01 12:00:00', NULL, 103
);
ROLLBACK;

-- I17
-- Purpose: cancelled work order missing cancel_reason.
-- Expected result: fails.
-- Blocked by: ck_maintenance_status_fields.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9907, 1001, 'corrective', 'Cancelled missing reason test.', 'cancelled', NULL,
  '2026-03-01 08:00:00', '2026-03-01 09:00:00', NULL, NULL, NULL, 103
);
ROLLBACK;

-- I18
-- Purpose: landing_time <= takeoff_time.
-- Expected result: fails.
-- Blocked by: ck_flight_log_time_order.
START TRANSACTION;
INSERT INTO flight_log (flight_id, aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark)
VALUES (9901, 101, 'FL-BAD-TIME', 'test', '2026-03-01 10:00:00', '2026-03-01 10:00:00', 'Bad flight time test.');
ROLLBACK;

-- I19
-- Purpose: insert second retirement record for same component.
-- Expected result: fails.
-- Blocked by: uk_retirement_component.
START TRANSACTION;
INSERT INTO retirement_record (retirement_id, component_id, source_maintenance_id, retired_at, reason, approved_by, remark)
VALUES (9901, 1005, NULL, '2026-05-01 10:00:00', 'Duplicate retirement test.', 104, 'Should fail.');
ROLLBACK;

-- I20
-- Purpose: reuse a non-null source_maintenance_id.
-- Expected result: fails.
-- Blocked by: uk_retirement_source_maintenance.
START TRANSACTION;
INSERT INTO retirement_record (retirement_id, component_id, source_maintenance_id, retired_at, reason, approved_by, remark)
VALUES (9902, 1001, 3005, '2026-05-01 10:00:00', 'Duplicate source maintenance test.', 104, 'Should fail.');
ROLLBACK;

-- I21
-- Purpose: nonexistent aircraft produces flight record.
-- Expected result: fails.
-- Blocked by: fk_flight_aircraft.
START TRANSACTION;
INSERT INTO flight_log (flight_id, aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark)
VALUES (9902, 999999, 'FL-BAD-AIRCRAFT', 'test', '2026-03-01 10:00:00', '2026-03-01 11:00:00', 'Bad aircraft FK test.');
ROLLBACK;

-- I22
-- Purpose: nonexistent operator as maintenance responsible person.
-- Expected result: fails.
-- Blocked by: fk_maintenance_responsible_by.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9908, 1001, 'corrective', 'Bad operator FK test.', 'open', NULL,
  '2026-03-01 08:00:00', '2026-03-01 09:00:00', NULL, NULL, NULL, 999999
);
ROLLBACK;

-- I23
-- Purpose: illegal maintenance_type.
-- Expected result: fails.
-- Blocked by: ck_maintenance_type.
START TRANSACTION;
INSERT INTO maintenance_record (
  maintenance_id, component_id, maintenance_type, fault_description,
  status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
) VALUES (
  9909, 1001, 'random_type', 'Bad maintenance type test.', 'open', NULL,
  '2026-03-01 08:00:00', '2026-03-01 09:00:00', NULL, NULL, NULL, 103
);
ROLLBACK;

-- I24
-- Purpose: operator_user.is_active is not 0 or 1.
-- Expected result: fails.
-- Blocked by: ck_operator_user_is_active.
START TRANSACTION;
INSERT INTO operator_user (operator_id, operator_no, name, role, is_active)
VALUES (9901, 'OP-BAD-ACTIVE', 'Bad Active Operator', 'technician', 2);
ROLLBACK;

-- Phase 4 database business rules and transactions.
-- These are listed here for audit completeness. Ordinary phase 3 DDL does not fully block them.
-- P4-01: retired component installed again.
-- P4-02: same component has two active installation records.
-- P4-03: same aircraft and same position has two active components.
-- P4-04: historical installation intervals overlap.
-- P4-05: installed_at is earlier than component.inbound_at.
-- P4-06: same component has two active maintenance work orders.
-- P4-07: available component starts maintenance directly.
-- P4-08: source_maintenance_id references another component's work order.
-- P4-09: source_maintenance_id references a non-irreparable work order.
-- P4-10: retired component still has active maintenance work order.
-- P4-11: component.current_status conflicts with history records.
-- P4-12: component is removed or replaced during a flight interval.
