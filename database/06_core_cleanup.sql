-- Phase 3 cleanup helper.
-- Use only for phase 3 seed/test rows after manual confirmation.
-- This is not a formal business deletion interface.
-- Do not use this script against real submitted demonstration data unless you intend to remove the phase 3 fixed rows.
-- Default behavior: cleanup range preview only.
-- The script ends with ROLLBACK, so executing it as-is will not actually delete data.
--
-- To really clean phase 3 data:
-- 1. Confirm the database contains only phase 3 fixed demonstration data.
-- 2. Start the transaction and execute the DELETE statements.
-- 3. Check affected row counts.
-- 4. Confirm that only the fixed phase 3 ID ranges are affected.
-- 5. Change the final transaction ending to COMMIT.
-- 6. Do not keep the final ROLLBACK when committing for real.
--
-- The 9001-9999 ranges are retained only as protection in case a valid/invalid test was interrupted before ROLLBACK.

USE aviation_maintenance;

START TRANSACTION;

DELETE FROM retirement_record
WHERE retirement_id BETWEEN 6001 AND 6002
   OR retirement_id BETWEEN 9001 AND 9999;

DELETE FROM flight_log
WHERE flight_id BETWEEN 5001 AND 5005
   OR flight_id BETWEEN 9001 AND 9999;

DELETE FROM maintenance_release_record
WHERE release_id BETWEEN 4001 AND 4002
   OR release_id BETWEEN 9001 AND 9999;

DELETE FROM maintenance_record
WHERE maintenance_id BETWEEN 3001 AND 3007
   OR maintenance_id BETWEEN 9001 AND 9999;

DELETE FROM installation_record
WHERE installation_id BETWEEN 2001 AND 2005
   OR installation_id BETWEEN 9001 AND 9999;

DELETE FROM component
WHERE component_id BETWEEN 1001 AND 1008
   OR component_id BETWEEN 9001 AND 9999;

DELETE FROM operator_user
WHERE operator_id BETWEEN 101 AND 105
   OR operator_id BETWEEN 9001 AND 9999;

DELETE FROM component_model
WHERE model_id BETWEEN 101 AND 104
   OR model_id BETWEEN 9001 AND 9999;

DELETE FROM aircraft
WHERE aircraft_id BETWEEN 101 AND 103
   OR aircraft_id BETWEEN 9001 AND 9999;

-- Review affected rows before committing if your SQL client supports it.
-- COMMIT;
ROLLBACK;
