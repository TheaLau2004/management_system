-- Phase 6 strict query verification.
-- Scope: aviation_maintenance_stage4_test only.
-- QTEST data is deterministic synthetic data for query correctness, not real aviation statistics.
-- Execution requirement:
-- Run with the MySQL client's default stop-on-error behavior.
-- Do not use mysql --force or any continue-on-error option.
-- If the target-database guard fails, stop immediately and do not execute later statements.
-- Run this file only after 20, 21, and 22 have been executed successfully.
-- Normal result: every anomaly_count must be 0.

SELECT DATABASE() AS current_database;
SELECT
  CASE
    WHEN DATABASE() = 'aviation_maintenance_stage4_test' THEN 'ALLOWED_TARGET'
    ELSE 'STOP_WRONG_DATABASE'
  END AS target_database_check;

SET @phase6_guard_sql = IF(
  DATABASE() = 'aviation_maintenance_stage4_test',
  'SELECT ''ALLOWED_TARGET'' AS phase6_guard_result',
  'SELECT * FROM phase6_stop_wrong_database'
);
PREPARE phase6_guard_stmt FROM @phase6_guard_sql;
EXECUTE phase6_guard_stmt;
DEALLOCATE PREPARE phase6_guard_stmt;
SET @phase6_guard_sql = NULL;

SET @q_as_of_time = '2026-08-01 00:00:00';
SET @q_component_no = 'QTEST-C-M1-MULTI';
SET @q_aircraft_no = 'QTEST-AC-A';
SET @q_start = '2026-01-01 00:00:00';
SET @q_end = '2026-06-01 00:00:00';
SET @q_warning_threshold_hours = 72;
SET @q_overdue_threshold_hours = 168;

SELECT 'PHASE6_VR_V00_fixture_aircraft_count' AS check_name,
       ABS((SELECT COUNT(*) FROM aircraft WHERE aircraft_no LIKE 'QTEST-%') - 3) AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V00_fixture_component_model_count',
       ABS((SELECT COUNT(*) FROM component_model WHERE model_code LIKE 'QTEST-%') - 3)
UNION ALL
SELECT 'PHASE6_VR_V00_fixture_operator_user_count',
       ABS((SELECT COUNT(*) FROM operator_user WHERE operator_no LIKE 'QTEST-%') - 6)
UNION ALL
SELECT 'PHASE6_VR_V00_fixture_component_count',
       ABS((SELECT COUNT(*) FROM component WHERE component_no LIKE 'QTEST-%') - 11)
UNION ALL
SELECT 'PHASE6_VR_V00_fixture_installation_count',
       ABS((SELECT COUNT(*) FROM installation_record WHERE position_code LIKE 'QTEST-%') - 8)
UNION ALL
SELECT 'PHASE6_VR_V00_fixture_maintenance_count',
       ABS((SELECT COUNT(*) FROM maintenance_record WHERE fault_description LIKE 'QTEST%') - 8)
UNION ALL
SELECT 'PHASE6_VR_V00_fixture_release_count',
       ABS((SELECT COUNT(*) FROM maintenance_release_record WHERE release_reason LIKE 'QTEST%') - 1)
UNION ALL
SELECT 'PHASE6_VR_V00_fixture_flight_count',
       ABS((SELECT COUNT(*) FROM flight_log WHERE mission_no LIKE 'QTEST-%') - 12)
UNION ALL
SELECT 'PHASE6_VR_V00_fixture_retirement_count',
       ABS((SELECT COUNT(*) FROM retirement_record WHERE reason LIKE 'QTEST%') - 2)
UNION ALL
SELECT 'PHASE6_VR_V00_no_naca_or_airfoil_tables',
       (SELECT COUNT(*)
        FROM information_schema.tables
        WHERE table_schema = DATABASE()
          AND table_name IN (
            'airfoil',
            'airfoil_coordinate',
            'airfoil_polar_condition',
            'airfoil_polar_point',
            'component_model_airfoil',
            'naca_import_batch'
          ));

WITH target_component AS (
  SELECT c.component_id, c.component_no, c.batch_no, c.inbound_at, c.current_status,
         cm.model_code
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE c.component_no = @q_component_no
),
events AS (
  SELECT tc.component_id, tc.inbound_at AS event_time, 10 AS event_order, 'INBOUND' AS event_type
  FROM target_component tc
  UNION ALL
  SELECT tc.component_id, ir.installed_at, 20, 'INSTALL'
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  UNION ALL
  SELECT tc.component_id, ir.removed_at, 30, 'REMOVE'
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  WHERE ir.removed_at IS NOT NULL
  UNION ALL
  SELECT tc.component_id, mr.created_at, 40, 'MAINTENANCE_CREATED'
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  UNION ALL
  SELECT tc.component_id, mr.started_at, 50, 'MAINTENANCE_STARTED'
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  WHERE mr.started_at IS NOT NULL
  UNION ALL
  SELECT tc.component_id, mr.completed_at, 60, 'MAINTENANCE_COMPLETED'
  FROM target_component tc
  JOIN maintenance_record mr ON mr.component_id = tc.component_id
  WHERE mr.completed_at IS NOT NULL
  UNION ALL
  SELECT tc.component_id, mrr.released_at, 70, 'MAINTENANCE_RELEASED'
  FROM target_component tc
  JOIN maintenance_release_record mrr ON mrr.component_id = tc.component_id
  UNION ALL
  SELECT tc.component_id, rr.retired_at, 80, 'RETIRED'
  FROM target_component tc
  JOIN retirement_record rr ON rr.component_id = tc.component_id
),
event_counts AS (
  SELECT event_type, COUNT(*) AS event_count
  FROM events
  GROUP BY event_type
),
ordered_events AS (
  SELECT event_time, event_order, event_type,
         LAG(event_time) OVER (ORDER BY event_time, event_order, event_type) AS previous_event_time
  FROM events
)
SELECT 'PHASE6_VR_V01_target_component_exists' AS check_name,
       CASE WHEN (SELECT COUNT(*) FROM target_component) = 1 THEN 0 ELSE 1 END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V01_timeline_event_total',
       CASE WHEN (SELECT COUNT(*) FROM events) = 9 THEN 0 ELSE 1 END
UNION ALL
SELECT 'PHASE6_VR_V01_timeline_event_type_counts',
       (
         SELECT COUNT(*)
         FROM (
           SELECT 'INBOUND' AS event_type, 1 AS expected_count
           UNION ALL SELECT 'INSTALL', 3
           UNION ALL SELECT 'REMOVE', 2
           UNION ALL SELECT 'MAINTENANCE_CREATED', 1
           UNION ALL SELECT 'MAINTENANCE_STARTED', 1
           UNION ALL SELECT 'MAINTENANCE_COMPLETED', 1
         ) AS expected
         LEFT JOIN event_counts ec ON ec.event_type = expected.event_type
         WHERE COALESCE(ec.event_count, 0) <> expected.expected_count
       )
UNION ALL
SELECT 'PHASE6_VR_V01_timeline_has_no_unexpected_event_type',
       (
         SELECT COUNT(*)
         FROM event_counts ec
         WHERE ec.event_type NOT IN (
           'INBOUND',
           'INSTALL',
           'REMOVE',
           'MAINTENANCE_CREATED',
           'MAINTENANCE_STARTED',
           'MAINTENANCE_COMPLETED'
         )
       )
UNION ALL
SELECT 'PHASE6_VR_V01_cancelled_not_timeline_event',
       (
         SELECT COUNT(*)
         FROM events
         WHERE event_type = 'MAINTENANCE_CANCELLED'
       )
UNION ALL
SELECT 'PHASE6_VR_V01_cancelled_detail_available',
       CASE WHEN EXISTS (
         SELECT 1
         FROM maintenance_record mr
         JOIN component c ON c.component_id = mr.component_id
         WHERE c.component_no = 'QTEST-C-M2-CANCELREL'
           AND mr.status = 'cancelled'
           AND mr.cancel_reason = 'QTEST fault not reproduced'
       ) THEN 0 ELSE 1 END
UNION ALL
SELECT 'PHASE6_VR_V01_timeline_order_non_decreasing',
       (SELECT COUNT(*) FROM ordered_events WHERE previous_event_time IS NOT NULL AND event_time < previous_event_time);

WITH target_component AS (
  SELECT c.component_id, c.component_no, c.current_status
  FROM component c
  WHERE c.component_no = @q_component_no
),
current_install AS (
  SELECT ir.component_id, a.aircraft_no, ir.position_code
  FROM installation_record ir
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  WHERE ir.removed_at IS NULL
),
flight_usage AS (
  SELECT ir.component_id,
         COUNT(DISTINCT fl.flight_id) AS flight_count,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS flight_hours
  FROM installation_record ir
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  GROUP BY ir.component_id
),
summary AS (
  SELECT tc.component_no, tc.current_status,
         ci.aircraft_no AS current_aircraft_no,
         ci.position_code AS current_position_code,
         (SELECT COUNT(*) FROM installation_record ir WHERE ir.component_id = tc.component_id) AS installation_count,
         (SELECT COUNT(*) FROM maintenance_record mr WHERE mr.component_id = tc.component_id) AS maintenance_count,
         COALESCE(fu.flight_count, 0) AS flight_count,
         COALESCE(fu.flight_hours, 0) AS flight_hours,
         EXISTS (SELECT 1 FROM retirement_record rr WHERE rr.component_id = tc.component_id) AS is_retired
  FROM target_component tc
  LEFT JOIN current_install ci ON ci.component_id = tc.component_id
  LEFT JOIN flight_usage fu ON fu.component_id = tc.component_id
)
SELECT 'PHASE6_VR_V01_summary_values' AS check_name,
       CASE
         WHEN COUNT(*) = 1
          AND SUM(
            current_status = 'installed'
            AND current_aircraft_no = 'QTEST-AC-A'
            AND current_position_code = 'QTEST-A-TAIL'
            AND installation_count = 3
            AND maintenance_count = 1
            AND flight_count = 6
            AND ABS(flight_hours - 11.5) < 0.001
            AND is_retired = 0
          ) = 1
         THEN 0 ELSE 1
       END AS anomaly_count
FROM summary
UNION ALL
SELECT 'PHASE6_VR_V01_not_found_returns_zero',
       CASE WHEN (
         SELECT COUNT(*) FROM component WHERE component_no = 'QTEST-NOT-FOUND'
       ) = 0 THEN 0 ELSE 1 END;

WITH target_aircraft AS (
  SELECT aircraft_id, aircraft_no
  FROM aircraft
  WHERE aircraft_no = @q_aircraft_no
),
current_assembly AS (
  SELECT ir.installation_id, ir.component_id, ir.aircraft_id, ir.position_code, ir.installed_at
  FROM installation_record ir
  JOIN target_aircraft ta ON ta.aircraft_id = ir.aircraft_id
  WHERE ir.removed_at IS NULL
    AND ir.installed_at <= @q_as_of_time
),
current_flight AS (
  SELECT ca.installation_id,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS current_installation_flight_hours
  FROM current_assembly ca
  LEFT JOIN flight_log fl
    ON fl.aircraft_id = ca.aircraft_id
   AND ca.installed_at <= fl.takeoff_time
   AND fl.landing_time <= @q_as_of_time
  GROUP BY ca.installation_id
),
lifetime_flight AS (
  SELECT ir.component_id,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS lifetime_flight_hours
  FROM installation_record ir
  LEFT JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND fl.landing_time <= @q_as_of_time
  GROUP BY ir.component_id
),
assembly AS (
  SELECT ca.position_code, c.component_no,
         cf.current_installation_flight_hours,
         lf.lifetime_flight_hours
  FROM current_assembly ca
  JOIN component c ON c.component_id = ca.component_id
  LEFT JOIN current_flight cf ON cf.installation_id = ca.installation_id
  LEFT JOIN lifetime_flight lf ON lf.component_id = c.component_id
)
SELECT 'PHASE6_VR_V02_current_assembly_count' AS check_name,
       CASE WHEN (SELECT COUNT(*) FROM assembly) = 2 THEN 0 ELSE 1 END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V02_current_assembly_positions',
       (
         SELECT COUNT(*)
         FROM (
           SELECT 'QTEST-A-LEFT' AS position_code, 'QTEST-C-M2-ACTIVE' AS component_no
           UNION ALL
           SELECT 'QTEST-A-TAIL', 'QTEST-C-M1-MULTI'
         ) AS expected
         LEFT JOIN assembly a
           ON a.position_code = expected.position_code
          AND a.component_no = expected.component_no
         WHERE a.component_no IS NULL
       )
UNION ALL
SELECT 'PHASE6_VR_V02_current_vs_lifetime_hours',
       CASE
         WHEN (SELECT COUNT(*) FROM assembly) = 2
          AND (SELECT SUM(component_no = 'QTEST-C-M1-MULTI'
                          AND ABS(current_installation_flight_hours - 4.0) < 0.001
                          AND ABS(lifetime_flight_hours - 11.5) < 0.001)
               FROM assembly) = 1
          AND (SELECT SUM(component_no = 'QTEST-C-M2-ACTIVE'
                          AND ABS(current_installation_flight_hours - 4.0) < 0.001
                          AND ABS(lifetime_flight_hours - 4.0) < 0.001)
               FROM assembly) = 1
         THEN 0 ELSE 1
       END;

START TRANSACTION;

INSERT INTO flight_log (aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark)
VALUES (
  9401,
  'QTEST-F-A-FUTURE-ASOF-CHECK',
  'test',
  '2026-08-02 10:00:00',
  '2026-08-02 11:00:00',
  'Temporary verification flight after as_of_time; rolled back.'
);

WITH target_aircraft AS (
  SELECT aircraft_id, aircraft_no
  FROM aircraft
  WHERE aircraft_no = @q_aircraft_no
),
current_assembly AS (
  SELECT ir.installation_id, ir.component_id, ir.aircraft_id, ir.position_code, ir.installed_at
  FROM installation_record ir
  JOIN target_aircraft ta ON ta.aircraft_id = ir.aircraft_id
  WHERE ir.removed_at IS NULL
    AND ir.installed_at <= @q_as_of_time
),
current_flight AS (
  SELECT ca.installation_id,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS current_installation_flight_hours
  FROM current_assembly ca
  LEFT JOIN flight_log fl
    ON fl.aircraft_id = ca.aircraft_id
   AND ca.installed_at <= fl.takeoff_time
   AND fl.landing_time <= @q_as_of_time
  GROUP BY ca.installation_id
),
lifetime_flight AS (
  SELECT ir.component_id,
         COALESCE(SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0, 0) AS lifetime_flight_hours
  FROM installation_record ir
  LEFT JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND fl.landing_time <= @q_as_of_time
  GROUP BY ir.component_id
),
assembly AS (
  SELECT c.component_no,
         cf.current_installation_flight_hours,
         lf.lifetime_flight_hours
  FROM current_assembly ca
  JOIN component c ON c.component_id = ca.component_id
  LEFT JOIN current_flight cf ON cf.installation_id = ca.installation_id
  LEFT JOIN lifetime_flight lf ON lf.component_id = c.component_id
)
SELECT 'PHASE6_VR_V02_future_flight_after_as_of_excluded' AS check_name,
       CASE
         WHEN COUNT(*) = 2
          AND SUM(component_no = 'QTEST-C-M1-MULTI'
                  AND ABS(current_installation_flight_hours - 4.0) < 0.001
                  AND ABS(lifetime_flight_hours - 11.5) < 0.001) = 1
          AND SUM(component_no = 'QTEST-C-M2-ACTIVE'
                  AND ABS(current_installation_flight_hours - 4.0) < 0.001
                  AND ABS(lifetime_flight_hours - 4.0) < 0.001) = 1
         THEN 0 ELSE 1
       END AS anomaly_count
FROM assembly;

ROLLBACK;

WITH install_duration AS (
  SELECT ir.component_id,
         COUNT(*) AS installation_count,
         SUM(CASE WHEN ir.removed_at IS NOT NULL THEN TIMESTAMPDIFF(HOUR, ir.installed_at, ir.removed_at) ELSE 0 END) AS closed_installation_hours,
         SUM(CASE WHEN ir.removed_at IS NULL THEN TIMESTAMPDIFF(HOUR, ir.installed_at, @q_as_of_time) ELSE 0 END) AS active_installation_hours
  FROM installation_record ir
  WHERE ir.component_id BETWEEN 9401 AND 9450
  GROUP BY ir.component_id
)
SELECT 'PHASE6_VR_V03_9401_installation_duration' AS check_name,
       CASE WHEN EXISTS (
         SELECT 1
         FROM install_duration id
         WHERE id.component_id = 9401
           AND id.installation_count = 3
           AND id.closed_installation_hours = 1492
           AND id.active_installation_hours = 2200
           AND id.closed_installation_hours + id.active_installation_hours = 3692
       ) THEN 0 ELSE 1 END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V03_never_installed_component_zero',
       CASE WHEN NOT EXISTS (
         SELECT 1 FROM installation_record WHERE component_id = 9405
       ) THEN 0 ELSE 1 END;

WITH target_component AS (
  SELECT component_id, component_no
  FROM component
  WHERE component_no = @q_component_no
),
eligible_flights AS (
  SELECT DISTINCT fl.flight_id, a.aircraft_no, fl.mission_no, fl.mission_type,
         TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time) / 60.0 AS flight_hours
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND @q_start <= fl.takeoff_time
   AND fl.landing_time <= @q_end
),
raw_join AS (
  SELECT fl.flight_id
  FROM target_component tc
  JOIN installation_record ir ON ir.component_id = tc.component_id
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
   AND @q_start <= fl.takeoff_time
   AND fl.landing_time <= @q_end
)
SELECT 'PHASE6_VR_V04_flight_count_and_hours' AS check_name,
       CASE WHEN EXISTS (
         SELECT 1
         FROM eligible_flights
         HAVING COUNT(DISTINCT flight_id) = 5
            AND ABS(SUM(flight_hours) - 8.5) < 0.001
       ) THEN 0 ELSE 1 END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V04_included_boundary_flight',
       CASE WHEN EXISTS (
         SELECT 1 FROM eligible_flights WHERE mission_no = 'QTEST-F-A-BOUND'
       ) THEN 0 ELSE 1 END
UNION ALL
SELECT 'PHASE6_VR_V04_excluded_invalid_flights',
       (
         SELECT COUNT(*)
         FROM eligible_flights
         WHERE mission_no IN (
           'QTEST-F-A-BEFORE',
           'QTEST-F-A-GAP',
           'QTEST-F-A-ACTIVE-2',
           'QTEST-F-B-GAP',
           'QTEST-F-C-IN',
           'QTEST-F-C-GAP'
         )
       )
UNION ALL
SELECT 'PHASE6_VR_V04_no_duplicate_flight_count',
       CASE WHEN (SELECT COUNT(*) FROM raw_join) = (SELECT COUNT(DISTINCT flight_id) FROM raw_join) THEN 0 ELSE 1 END;

WITH component_counts AS (
  SELECT model_id, COUNT(*) AS component_count
  FROM component
  WHERE component_no LIKE 'QTEST-%'
  GROUP BY model_id
),
maintenance_agg AS (
  SELECT c.model_id,
         COUNT(*) AS work_order_count,
         COUNT(DISTINCT mr.component_id) AS maintained_component_count,
         SUM(mr.status = 'completed') AS completed_count,
         SUM(mr.status = 'cancelled') AS cancelled_count,
         SUM(mr.result = 'repaired') AS repaired_count,
         SUM(mr.result = 'needs_rework') AS needs_rework_count,
         SUM(mr.result = 'irreparable') AS irreparable_count,
         AVG(CASE WHEN mr.status = 'completed' THEN TIMESTAMPDIFF(HOUR, mr.started_at, mr.completed_at) END) AS avg_repair_duration_hours
  FROM component c
  JOIN maintenance_record mr ON mr.component_id = c.component_id
  WHERE c.component_no LIKE 'QTEST-%'
  GROUP BY c.model_id
),
stats AS (
  SELECT cm.model_code,
         cc.component_count,
         COALESCE(ma.maintained_component_count, 0) AS maintained_component_count,
         COALESCE(ma.work_order_count, 0) AS work_order_count,
         COALESCE(ma.completed_count, 0) AS completed_count,
         COALESCE(ma.cancelled_count, 0) AS cancelled_count,
         COALESCE(ma.repaired_count, 0) AS repaired_count,
         COALESCE(ma.needs_rework_count, 0) AS needs_rework_count,
         COALESCE(ma.irreparable_count, 0) AS irreparable_count,
         ma.avg_repair_duration_hours,
         ROUND(COALESCE(ma.needs_rework_count, 0) / NULLIF(ma.completed_count, 0), 4) AS needs_rework_ratio,
         ROUND(COALESCE(ma.irreparable_count, 0) / NULLIF(ma.completed_count, 0), 4) AS irreparable_ratio
  FROM component_model cm
  JOIN component_counts cc ON cc.model_id = cm.model_id
  LEFT JOIN maintenance_agg ma ON ma.model_id = cm.model_id
  WHERE cm.model_code LIKE 'QTEST-%'
)
SELECT 'PHASE6_VR_V05_model_m1_stats' AS check_name,
       CASE
         WHEN (SELECT COUNT(*) FROM stats WHERE model_code = 'QTEST-MODEL-M1') = 1
          AND (SELECT SUM(component_count = 4
                          AND work_order_count = 4
                          AND completed_count = 4
                          AND cancelled_count = 0
                          AND repaired_count = 3
                          AND needs_rework_count = 1
                          AND irreparable_count = 0
                          AND ABS(avg_repair_duration_hours - 42.0) < 0.001
                          AND ABS(needs_rework_ratio - 0.25) < 0.001
                          AND ABS(irreparable_ratio - 0.0) < 0.001)
               FROM stats WHERE model_code = 'QTEST-MODEL-M1') = 1
         THEN 0 ELSE 1
       END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V05_model_m2_stats',
       CASE
         WHEN (SELECT COUNT(*) FROM stats WHERE model_code = 'QTEST-MODEL-M2') = 1
          AND (SELECT SUM(component_count = 5
                          AND work_order_count = 3
                          AND completed_count = 0
                          AND cancelled_count = 1
                          AND avg_repair_duration_hours IS NULL
                          AND needs_rework_ratio IS NULL
                          AND irreparable_ratio IS NULL)
               FROM stats WHERE model_code = 'QTEST-MODEL-M2') = 1
         THEN 0 ELSE 1
       END
UNION ALL
SELECT 'PHASE6_VR_V05_model_m3_stats',
       CASE
         WHEN (SELECT COUNT(*) FROM stats WHERE model_code = 'QTEST-MODEL-M3') = 1
          AND (SELECT SUM(component_count = 2
                          AND work_order_count = 1
                          AND completed_count = 1
                          AND irreparable_count = 1
                          AND ABS(avg_repair_duration_hours - 24.0) < 0.001
                          AND ABS(irreparable_ratio - 1.0) < 0.001)
               FROM stats WHERE model_code = 'QTEST-MODEL-M3') = 1
         THEN 0 ELSE 1
       END
UNION ALL
SELECT 'PHASE6_VR_V05_no_join_inflation',
       CASE WHEN (
         SELECT COUNT(*)
         FROM maintenance_record mr
         JOIN component c ON c.component_id = mr.component_id
         WHERE c.component_no LIKE 'QTEST-%'
       ) = 8 THEN 0 ELSE 1 END;

WITH completed_orders AS (
  SELECT c.component_id, c.component_no, cm.model_code, mr.maintenance_id, mr.completed_at,
         LAG(mr.completed_at) OVER (
           PARTITION BY c.component_id
           ORDER BY mr.completed_at, mr.maintenance_id
         ) AS previous_completed_at
  FROM component c
  JOIN component_model cm ON cm.model_id = c.model_id
  JOIN maintenance_record mr ON mr.component_id = c.component_id
  WHERE c.component_no LIKE 'QTEST-%'
    AND mr.status = 'completed'
),
intervals AS (
  SELECT component_no, model_code,
         TIMESTAMPDIFF(HOUR, previous_completed_at, completed_at) AS interval_hours
  FROM completed_orders
  WHERE previous_completed_at IS NOT NULL
)
SELECT 'PHASE6_VR_V06_interval_sample_count' AS check_name,
       CASE WHEN (SELECT COUNT(*) FROM intervals) = 1 THEN 0 ELSE 1 END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V06_interval_value',
       CASE
         WHEN (SELECT COUNT(*) FROM intervals) = 1
          AND (SELECT SUM(component_no = 'QTEST-C-M1-INTERVAL'
                          AND model_code = 'QTEST-MODEL-M1'
                          AND interval_hours = 696)
               FROM intervals) = 1
         THEN 0 ELSE 1
       END
UNION ALL
SELECT 'PHASE6_VR_V06_first_completed_excluded',
       CASE WHEN (SELECT COUNT(*) FROM completed_orders WHERE previous_completed_at IS NULL) = 4 THEN 0 ELSE 1 END
UNION ALL
SELECT 'PHASE6_VR_V06_non_completed_excluded',
       CASE WHEN NOT EXISTS (
         SELECT 1
         FROM maintenance_record mr
         WHERE mr.status <> 'completed'
           AND mr.maintenance_id IN (SELECT maintenance_id FROM completed_orders)
       ) THEN 0 ELSE 1 END;

WITH seq AS (
  SELECT ir.installation_id, a.aircraft_no, ir.position_code,
         cm.model_code,
         ROW_NUMBER() OVER (
           PARTITION BY ir.aircraft_id, ir.position_code
           ORDER BY ir.installed_at, ir.installation_id
         ) AS rn,
         LAG(ir.removed_at) OVER (
           PARTITION BY ir.aircraft_id, ir.position_code
           ORDER BY ir.installed_at, ir.installation_id
         ) AS previous_removed_at,
         ir.installed_at
  FROM installation_record ir
  JOIN aircraft a ON a.aircraft_id = ir.aircraft_id
  JOIN component c ON c.component_id = ir.component_id
  JOIN component_model cm ON cm.model_id = c.model_id
  WHERE ir.position_code LIKE 'QTEST-%'
),
by_position AS (
  SELECT aircraft_no, position_code,
         COUNT(*) AS installation_count,
         SUM(rn > 1) AS replacement_count,
         SUM(rn > 1 AND previous_removed_at = installed_at) AS immediate_replacement_count
  FROM seq
  GROUP BY aircraft_no, position_code
),
by_model AS (
  SELECT model_code, SUM(rn > 1) AS incoming_model_replacement_count
  FROM seq
  GROUP BY model_code
)
SELECT 'PHASE6_VR_V07_replacement_total' AS check_name,
       CASE WHEN (SELECT SUM(replacement_count) FROM by_position) = 3 THEN 0 ELSE 1 END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V07_position_replacement_counts',
       (
         SELECT COUNT(*)
         FROM (
           SELECT 'QTEST-AC-A' AS aircraft_no, 'QTEST-A-LEFT' AS position_code, 1 AS replacement_count
           UNION ALL SELECT 'QTEST-AC-A', 'QTEST-A-TAIL', 1
           UNION ALL SELECT 'QTEST-AC-B', 'QTEST-B-ENG', 1
         ) expected
         LEFT JOIN by_position bp
           ON bp.aircraft_no = expected.aircraft_no
          AND bp.position_code = expected.position_code
         WHERE COALESCE(bp.replacement_count, 0) <> expected.replacement_count
       )
UNION ALL
SELECT 'PHASE6_VR_V07_model_replacement_counts',
       (
         SELECT COUNT(*)
         FROM (
           SELECT 'QTEST-MODEL-M1' AS model_code, 2 AS incoming_model_replacement_count
           UNION ALL SELECT 'QTEST-MODEL-M2', 1
           UNION ALL SELECT 'QTEST-MODEL-M3', 0
         ) expected
         LEFT JOIN by_model bm ON bm.model_code = expected.model_code
         WHERE bm.model_code IS NULL
            OR bm.incoming_model_replacement_count <> expected.incoming_model_replacement_count
       )
UNION ALL
SELECT 'PHASE6_VR_V07_first_install_not_replacement',
       CASE WHEN NOT EXISTS (SELECT 1 FROM seq WHERE rn = 1 AND previous_removed_at IS NOT NULL) THEN 0 ELSE 1 END;

WITH active_work AS (
  SELECT mr.*
  FROM maintenance_record mr
  WHERE mr.status IN ('open', 'in_progress')
),
pending_without_order AS (
  SELECT c.component_id, c.component_no, 'missing_order' AS backlog_type,
         COALESCE(
           (SELECT MAX(mr.completed_at) FROM maintenance_record mr WHERE mr.component_id = c.component_id AND mr.completed_at IS NOT NULL),
           c.inbound_at
         ) AS waiting_since
  FROM component c
  WHERE c.component_no LIKE 'QTEST-%'
    AND c.current_status = 'maintenance_pending'
    AND NOT EXISTS (SELECT 1 FROM active_work aw WHERE aw.component_id = c.component_id)
),
active_backlog AS (
  SELECT c.component_id, c.component_no, mr.status AS backlog_type,
         CASE WHEN mr.status = 'open' THEN mr.sent_at ELSE mr.started_at END AS waiting_since
  FROM active_work mr
  JOIN component c ON c.component_id = mr.component_id
  WHERE c.component_no LIKE 'QTEST-%'
),
all_backlog AS (
  SELECT * FROM pending_without_order
  UNION ALL
  SELECT * FROM active_backlog
),
classified AS (
  SELECT component_no, backlog_type,
         TIMESTAMPDIFF(HOUR, waiting_since, @q_as_of_time) AS age_hours,
         CASE
           WHEN backlog_type = 'missing_order' THEN 'missing_order'
           WHEN TIMESTAMPDIFF(HOUR, waiting_since, @q_as_of_time) >= @q_overdue_threshold_hours THEN 'overdue'
           WHEN TIMESTAMPDIFF(HOUR, waiting_since, @q_as_of_time) >= @q_warning_threshold_hours THEN 'warning'
           ELSE 'normal'
         END AS risk_category
  FROM all_backlog
)
SELECT 'PHASE6_VR_V08_backlog_count' AS check_name,
       CASE WHEN (SELECT COUNT(*) FROM classified) = 3 THEN 0 ELSE 1 END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V08_backlog_categories',
       CASE
         WHEN (SELECT COUNT(*) FROM classified) = 3
          AND (SELECT SUM(component_no = 'QTEST-C-M1-REWORK' AND backlog_type = 'missing_order' AND risk_category = 'missing_order') FROM classified) = 1
          AND (SELECT SUM(component_no = 'QTEST-C-M2-OPEN' AND backlog_type = 'open' AND risk_category = 'overdue') FROM classified) = 1
          AND (SELECT SUM(component_no = 'QTEST-C-M2-INPROG' AND backlog_type = 'in_progress' AND risk_category = 'warning') FROM classified) = 1
         THEN 0 ELSE 1
       END
UNION ALL
SELECT 'PHASE6_VR_V08_fixed_threshold_ages',
       CASE WHEN EXISTS (
         SELECT 1 FROM classified
         WHERE component_no = 'QTEST-C-M2-OPEN'
           AND age_hours = 279
       )
       AND EXISTS (
         SELECT 1 FROM classified
         WHERE component_no = 'QTEST-C-M2-INPROG'
           AND age_hours = 160
       ) THEN 0 ELSE 1 END;

WITH installation_hours AS (
  SELECT ir.component_id,
         SUM(TIMESTAMPDIFF(MINUTE, ir.installed_at, COALESCE(ir.removed_at, @q_as_of_time))) / 60.0 AS installation_hours
  FROM installation_record ir
  WHERE ir.component_id BETWEEN 9401 AND 9450
  GROUP BY ir.component_id
),
flight_hours AS (
  SELECT ir.component_id,
         SUM(TIMESTAMPDIFF(MINUTE, fl.takeoff_time, fl.landing_time)) / 60.0 AS flight_hours
  FROM installation_record ir
  JOIN flight_log fl
    ON fl.aircraft_id = ir.aircraft_id
   AND ir.installed_at <= fl.takeoff_time
   AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
  WHERE ir.component_id BETWEEN 9401 AND 9450
  GROUP BY ir.component_id
),
retired_components AS (
  SELECT c.component_id, c.component_no, cm.model_code, cm.design_life_hours,
         rr.reason, rr.source_maintenance_id, c.inbound_at, rr.retired_at,
         TIMESTAMPDIFF(DAY, c.inbound_at, rr.retired_at) AS calendar_service_days,
         COALESCE(ih.installation_hours, 0) AS installation_hours,
         COALESCE(fh.flight_hours, 0) AS flight_hours
  FROM retirement_record rr
  JOIN component c ON c.component_id = rr.component_id
  JOIN component_model cm ON cm.model_id = c.model_id
  LEFT JOIN installation_hours ih ON ih.component_id = c.component_id
  LEFT JOIN flight_hours fh ON fh.component_id = c.component_id
  WHERE c.component_no LIKE 'QTEST-%'
),
retired_summary AS (
  SELECT model_code,
         COUNT(*) AS retired_count,
         SUM(source_maintenance_id IS NULL) AS normal_retirement_count,
         SUM(source_maintenance_id IS NOT NULL) AS irreparable_retirement_count,
         AVG(calendar_service_days) AS avg_calendar_service_days,
         AVG(installation_hours) AS avg_installation_hours,
         AVG(flight_hours) AS avg_flight_hours,
         SUM(flight_hours >= design_life_hours) AS reached_or_exceeded_design_life_count,
         SUM(flight_hours < design_life_hours) AS below_design_life_retirement_count
  FROM retired_components
  GROUP BY model_code
)
SELECT 'PHASE6_VR_V09_m3_retirement_summary' AS check_name,
       CASE
         WHEN (SELECT COUNT(*) FROM retired_summary WHERE model_code = 'QTEST-MODEL-M3') = 1
          AND (SELECT SUM(retired_count = 2
                          AND normal_retirement_count = 1
                          AND irreparable_retirement_count = 1
                          AND ABS(avg_calendar_service_days - 120.5) < 0.001
                          AND ABS(avg_installation_hours - 336.0) < 0.001
                          AND ABS(avg_flight_hours - 0.5) < 0.001
                          AND reached_or_exceeded_design_life_count = 1
                          AND below_design_life_retirement_count = 1)
               FROM retired_summary WHERE model_code = 'QTEST-MODEL-M3') = 1
         THEN 0 ELSE 1
       END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V09_retirement_reason_distribution',
       (
         SELECT COUNT(*)
         FROM (
           SELECT 'QTEST irreparable retirement' AS reason, 1 AS expected_count
           UNION ALL SELECT 'QTEST normal service retirement', 1
         ) expected
         LEFT JOIN (
           SELECT reason, COUNT(*) AS actual_count
           FROM retired_components
           GROUP BY reason
         ) actual ON actual.reason = expected.reason
         WHERE COALESCE(actual.actual_count, 0) <> expected.expected_count
       );

WITH install_counts AS (
  SELECT installed_by AS operator_id, COUNT(*) AS install_count, MAX(installed_at) AS latest_event_time
  FROM installation_record
  WHERE position_code LIKE 'QTEST-%'
  GROUP BY installed_by
),
remove_counts AS (
  SELECT removed_by AS operator_id, COUNT(*) AS remove_count, MAX(removed_at) AS latest_event_time
  FROM installation_record
  WHERE position_code LIKE 'QTEST-%'
    AND removed_by IS NOT NULL
  GROUP BY removed_by
),
maintenance_counts AS (
  SELECT responsible_by AS operator_id, COUNT(*) AS maintenance_work_order_count, MAX(created_at) AS latest_event_time
  FROM maintenance_record
  WHERE fault_description LIKE 'QTEST%'
  GROUP BY responsible_by
),
release_counts AS (
  SELECT released_by AS operator_id, COUNT(*) AS release_count, MAX(released_at) AS latest_event_time
  FROM maintenance_release_record
  WHERE release_reason LIKE 'QTEST%'
  GROUP BY released_by
),
approval_counts AS (
  SELECT approved_by AS operator_id, COUNT(*) AS retirement_approval_count, MAX(retired_at) AS latest_event_time
  FROM retirement_record
  WHERE reason LIKE 'QTEST%'
  GROUP BY approved_by
),
operator_stats AS (
  SELECT ou.operator_no, ou.is_active,
         COALESCE(ic.install_count, 0) AS install_count,
         COALESCE(rc.remove_count, 0) AS remove_count,
         COALESCE(mc.maintenance_work_order_count, 0) AS maintenance_work_order_count,
         COALESCE(rel.release_count, 0) AS release_count,
         COALESCE(ac.retirement_approval_count, 0) AS retirement_approval_count,
         COALESCE(ic.install_count, 0)
         + COALESCE(rc.remove_count, 0)
         + COALESCE(mc.maintenance_work_order_count, 0)
         + COALESCE(rel.release_count, 0)
         + COALESCE(ac.retirement_approval_count, 0) AS total_responsibility_event_count
  FROM operator_user ou
  LEFT JOIN install_counts ic ON ic.operator_id = ou.operator_id
  LEFT JOIN remove_counts rc ON rc.operator_id = ou.operator_id
  LEFT JOIN maintenance_counts mc ON mc.operator_id = ou.operator_id
  LEFT JOIN release_counts rel ON rel.operator_id = ou.operator_id
  LEFT JOIN approval_counts ac ON ac.operator_id = ou.operator_id
  WHERE ou.operator_no LIKE 'QTEST-%'
)
SELECT 'PHASE6_VR_V10_operator_responsibility_counts' AS check_name,
       CASE
         WHEN (SELECT COUNT(*) FROM operator_stats) = 6
          AND (
            SELECT COUNT(*)
            FROM (
           SELECT 'QTEST-OP-INSTALL' AS operator_no, 7 AS install_count, 0 AS remove_count, 0 AS maintenance_work_order_count, 0 AS release_count, 0 AS retirement_approval_count, 7 AS total_count
           UNION ALL SELECT 'QTEST-OP-REMOVE', 0, 5, 0, 0, 0, 5
           UNION ALL SELECT 'QTEST-OP-MAINT', 0, 0, 8, 0, 0, 8
           UNION ALL SELECT 'QTEST-OP-APPROVE', 0, 0, 0, 0, 2, 2
           UNION ALL SELECT 'QTEST-OP-RELEASE', 0, 0, 0, 1, 0, 1
           UNION ALL SELECT 'QTEST-OP-HISTORICAL', 1, 0, 0, 0, 0, 1
            ) expected
            LEFT JOIN operator_stats os ON os.operator_no = expected.operator_no
            WHERE os.operator_no IS NULL
               OR os.install_count <> expected.install_count
               OR os.remove_count <> expected.remove_count
               OR os.maintenance_work_order_count <> expected.maintenance_work_order_count
               OR os.release_count <> expected.release_count
               OR os.retirement_approval_count <> expected.retirement_approval_count
               OR os.total_responsibility_event_count <> expected.total_count
          ) = 0
         THEN 0 ELSE 1
       END AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_V10_inactive_operator_history_retained',
       CASE WHEN EXISTS (
         SELECT 1
         FROM operator_stats
         WHERE operator_no = 'QTEST-OP-HISTORICAL'
           AND is_active = 0
           AND total_responsibility_event_count = 1
       ) THEN 0 ELSE 1 END;

SELECT 'PHASE6_VR_VAUD_installed_has_active_installation' AS check_name,
       (
         SELECT COUNT(*)
         FROM component c
         WHERE c.component_no LIKE 'QTEST-%'
           AND c.current_status = 'installed'
           AND NOT EXISTS (
             SELECT 1 FROM installation_record ir
             WHERE ir.component_id = c.component_id
               AND ir.removed_at IS NULL
           )
       ) AS anomaly_count
UNION ALL
SELECT 'PHASE6_VR_VAUD_active_installation_component_is_installed',
       (
         SELECT COUNT(*)
         FROM installation_record ir
         JOIN component c ON c.component_id = ir.component_id
         WHERE ir.position_code LIKE 'QTEST-%'
           AND ir.removed_at IS NULL
           AND c.current_status <> 'installed'
       )
UNION ALL
SELECT 'PHASE6_VR_VAUD_retired_has_retirement_record',
       (
         SELECT COUNT(*)
         FROM component c
         WHERE c.component_no LIKE 'QTEST-%'
           AND c.current_status = 'retired'
           AND NOT EXISTS (
             SELECT 1 FROM retirement_record rr
             WHERE rr.component_id = c.component_id
           )
       )
UNION ALL
SELECT 'PHASE6_VR_VAUD_retired_has_no_active_installation',
       (
         SELECT COUNT(*)
         FROM component c
         JOIN installation_record ir ON ir.component_id = c.component_id
         WHERE c.component_no LIKE 'QTEST-%'
           AND c.current_status = 'retired'
           AND ir.removed_at IS NULL
       )
UNION ALL
SELECT 'PHASE6_VR_VAUD_retired_has_no_active_maintenance',
       (
         SELECT COUNT(*)
         FROM component c
         JOIN maintenance_record mr ON mr.component_id = c.component_id
         WHERE c.component_no LIKE 'QTEST-%'
           AND c.current_status = 'retired'
           AND mr.status IN ('open', 'in_progress')
       )
UNION ALL
SELECT 'PHASE6_VR_VAUD_under_maintenance_has_in_progress',
       (
         SELECT COUNT(*)
         FROM component c
         WHERE c.component_no LIKE 'QTEST-%'
           AND c.current_status = 'under_maintenance'
           AND NOT EXISTS (
             SELECT 1 FROM maintenance_record mr
             WHERE mr.component_id = c.component_id
               AND mr.status = 'in_progress'
           )
       )
UNION ALL
SELECT 'PHASE6_VR_VAUD_completed_maintenance_time_valid',
       (
         SELECT COUNT(*)
         FROM maintenance_record mr
         JOIN component c ON c.component_id = mr.component_id
         WHERE c.component_no LIKE 'QTEST-%'
           AND mr.status = 'completed'
           AND NOT (mr.started_at IS NOT NULL AND mr.completed_at > mr.started_at)
       )
UNION ALL
SELECT 'PHASE6_VR_VAUD_closed_installation_removal_complete',
       (
         SELECT COUNT(*)
         FROM installation_record ir
         WHERE ir.position_code LIKE 'QTEST-%'
           AND ir.removed_at IS NOT NULL
           AND (ir.removed_by IS NULL OR ir.remove_reason IS NULL OR ir.removed_at <= ir.installed_at)
       )
UNION ALL
SELECT 'PHASE6_VR_VAUD_irreparable_retirement_source_matches',
       (
         SELECT COUNT(*)
         FROM retirement_record rr
         JOIN maintenance_record mr ON mr.maintenance_id = rr.source_maintenance_id
         WHERE rr.reason LIKE 'QTEST%'
           AND NOT (
             mr.component_id = rr.component_id
             AND mr.status = 'completed'
             AND mr.result = 'irreparable'
             AND mr.completed_at <= rr.retired_at
           )
       );

