-- 阶段 4：受控业务事务入口。
-- 首次安装脚本；若同名过程已存在，应先人工比对，不得直接覆盖。
-- 所有业务过程均使用 SQL SECURITY DEFINER。
-- 过程内部自行 START TRANSACTION/COMMIT；应用层不得期待 MySQL 嵌套事务。

DELIMITER $$

CREATE PROCEDURE sp_phase4_reset_guards()
SQL SECURITY DEFINER
BEGIN
  SET @phase4_inside_lifecycle_procedure = NULL;
  SET @phase4_inside_irreparable_retirement = NULL;
END$$

CREATE PROCEDURE sp_phase4_assert_active_operator(IN p_operator_id BIGINT UNSIGNED)
SQL SECURITY DEFINER
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM operator_user
    WHERE operator_id = p_operator_id
      AND is_active = 1
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'operator must exist and be active';
  END IF;
END$$

CREATE PROCEDURE sp_install_component(
  IN p_component_id BIGINT UNSIGNED,
  IN p_aircraft_id BIGINT UNSIGNED,
  IN p_position_code VARCHAR(64),
  IN p_installed_at DATETIME,
  IN p_install_reason VARCHAR(255),
  IN p_installed_by BIGINT UNSIGNED,
  OUT p_installation_id BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_component_status VARCHAR(32);
  DECLARE v_inbound_at DATETIME;
  DECLARE v_aircraft_status VARCHAR(32);
  DECLARE v_dummy BIGINT UNSIGNED;

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'target record not found';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  SET p_installation_id = NULL;

  IF p_position_code IS NULL OR CHAR_LENGTH(TRIM(p_position_code)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'position_code is required';
  END IF;

  IF p_install_reason IS NULL OR CHAR_LENGTH(TRIM(p_install_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'install_reason is required';
  END IF;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_installed_by);

  -- 锁顺序：aircraft -> component。
  SELECT service_status
  INTO v_aircraft_status
  FROM aircraft
  WHERE aircraft_id = p_aircraft_id
  FOR UPDATE;

  IF v_aircraft_status NOT IN ('in_service', 'grounded') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'aircraft must be installable';
  END IF;

  SELECT current_status, inbound_at
  INTO v_component_status, v_inbound_at
  FROM component
  WHERE component_id = p_component_id
  FOR UPDATE;

  IF v_component_status <> 'available' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently or is not available';
  END IF;

  IF p_installed_at < v_inbound_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'installed_at cannot be earlier than inbound_at';
  END IF;

  IF EXISTS (SELECT 1 FROM retirement_record WHERE component_id = p_component_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retired component cannot be installed';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record
    WHERE component_id = p_component_id
      AND removed_at IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active installation already exists for component';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record
    WHERE aircraft_id = p_aircraft_id
      AND position_code = p_position_code
      AND removed_at IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'aircraft position is already occupied';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM flight_log AS fl
    WHERE fl.aircraft_id = p_aircraft_id
      AND fl.takeoff_time <= p_installed_at
      AND p_installed_at < fl.landing_time
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'installed_at cannot fall inside a flight interval';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  INSERT INTO installation_record (
    component_id, aircraft_id, position_code,
    installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
  ) VALUES (
    p_component_id, p_aircraft_id, p_position_code,
    p_installed_at, NULL, p_install_reason, NULL, p_installed_by, NULL
  );

  SET p_installation_id = LAST_INSERT_ID();

  UPDATE component
  SET current_status = 'installed'
  WHERE component_id = p_component_id
    AND current_status = 'available';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently during install';
  END IF;

  SELECT component_id INTO v_dummy
  FROM component
  WHERE component_id = p_component_id
    AND current_status = 'installed'
  FOR UPDATE;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_remove_component(
  IN p_installation_id BIGINT UNSIGNED,
  IN p_removed_at DATETIME,
  IN p_remove_reason VARCHAR(255),
  IN p_removed_by BIGINT UNSIGNED,
  IN p_next_status VARCHAR(32)
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_component_id BIGINT UNSIGNED;
  DECLARE v_aircraft_id BIGINT UNSIGNED;
  DECLARE v_installed_at DATETIME;
  DECLARE v_component_status VARCHAR(32);
  DECLARE v_inbound_at DATETIME;
  DECLARE v_dummy BIGINT UNSIGNED;

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'target record not found or state changed concurrently';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  IF p_next_status IS NULL
     OR p_next_status NOT IN ('available', 'maintenance_pending') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'next status must be available or maintenance_pending';
  END IF;

  IF p_remove_reason IS NULL OR CHAR_LENGTH(TRIM(p_remove_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'remove_reason is required';
  END IF;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_removed_by);

  SELECT aircraft_id, component_id, installed_at
  INTO v_aircraft_id, v_component_id, v_installed_at
  FROM installation_record
  WHERE installation_id = p_installation_id;

  -- 锁顺序：aircraft -> component -> installation_record。
  SELECT aircraft_id INTO v_dummy
  FROM aircraft
  WHERE aircraft_id = v_aircraft_id
  FOR UPDATE;

  SELECT current_status, inbound_at
  INTO v_component_status, v_inbound_at
  FROM component
  WHERE component_id = v_component_id
  FOR UPDATE;

  SELECT aircraft_id, component_id, installed_at
  INTO v_aircraft_id, v_component_id, v_installed_at
  FROM installation_record
  WHERE installation_id = p_installation_id
    AND removed_at IS NULL
  FOR UPDATE;

  IF v_component_status <> 'installed' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently and is no longer installed';
  END IF;

  IF p_removed_at < v_inbound_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'removed_at cannot be earlier than inbound_at';
  END IF;

  IF p_removed_at <= v_installed_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'removed_at must be strictly later than installed_at';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM flight_log AS fl
    WHERE fl.aircraft_id = v_aircraft_id
      AND fl.takeoff_time <= p_removed_at
      AND p_removed_at < fl.landing_time
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'removed_at cannot fall inside a flight interval';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  UPDATE installation_record
  SET removed_at = p_removed_at,
      remove_reason = p_remove_reason,
      removed_by = p_removed_by
  WHERE installation_id = p_installation_id
    AND removed_at IS NULL;

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'installation state changed concurrently';
  END IF;

  UPDATE component
  SET current_status = p_next_status
  WHERE component_id = v_component_id
    AND current_status = 'installed';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently during removal';
  END IF;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_replace_component(
  IN p_old_installation_id BIGINT UNSIGNED,
  IN p_new_component_id BIGINT UNSIGNED,
  IN p_replaced_at DATETIME,
  IN p_remove_reason VARCHAR(255),
  IN p_removed_by BIGINT UNSIGNED,
  IN p_old_next_status VARCHAR(32),
  IN p_new_install_reason VARCHAR(255),
  IN p_new_installed_by BIGINT UNSIGNED,
  OUT p_new_installation_id BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_old_component_id BIGINT UNSIGNED;
  DECLARE v_aircraft_id BIGINT UNSIGNED;
  DECLARE v_position_code VARCHAR(64);
  DECLARE v_installed_at DATETIME;
  DECLARE v_first_component_id BIGINT UNSIGNED;
  DECLARE v_second_component_id BIGINT UNSIGNED;
  DECLARE v_old_status VARCHAR(32);
  DECLARE v_new_status VARCHAR(32);
  DECLARE v_old_model_id BIGINT UNSIGNED;
  DECLARE v_new_model_id BIGINT UNSIGNED;
  DECLARE v_new_inbound_at DATETIME;
  DECLARE v_dummy BIGINT UNSIGNED;

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'target record not found or state changed concurrently';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  SET p_new_installation_id = NULL;

  IF p_old_next_status IS NULL
     OR p_old_next_status NOT IN ('available', 'maintenance_pending') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'old component next status must be available or maintenance_pending';
  END IF;

  IF p_remove_reason IS NULL OR CHAR_LENGTH(TRIM(p_remove_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'remove_reason is required';
  END IF;

  IF p_new_install_reason IS NULL OR CHAR_LENGTH(TRIM(p_new_install_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new install_reason is required';
  END IF;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_removed_by);
  CALL sp_phase4_assert_active_operator(p_new_installed_by);

  SELECT component_id, aircraft_id, position_code, installed_at
  INTO v_old_component_id, v_aircraft_id, v_position_code, v_installed_at
  FROM installation_record
  WHERE installation_id = p_old_installation_id;

  IF v_old_component_id = p_new_component_id THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'old and new component must differ';
  END IF;

  SELECT aircraft_id INTO v_dummy
  FROM aircraft
  WHERE aircraft_id = v_aircraft_id
  FOR UPDATE;

  SET v_first_component_id = LEAST(v_old_component_id, p_new_component_id);
  SET v_second_component_id = GREATEST(v_old_component_id, p_new_component_id);

  SELECT component_id INTO v_dummy
  FROM component
  WHERE component_id = v_first_component_id
  FOR UPDATE;

  SELECT component_id INTO v_dummy
  FROM component
  WHERE component_id = v_second_component_id
  FOR UPDATE;

  SELECT c.current_status, c.model_id
  INTO v_old_status, v_old_model_id
  FROM component AS c
  WHERE c.component_id = v_old_component_id;

  SELECT c.current_status, c.inbound_at, c.model_id
  INTO v_new_status, v_new_inbound_at, v_new_model_id
  FROM component AS c
  WHERE c.component_id = p_new_component_id;

  SELECT component_id, aircraft_id, position_code, installed_at
  INTO v_old_component_id, v_aircraft_id, v_position_code, v_installed_at
  FROM installation_record
  WHERE installation_id = p_old_installation_id
    AND removed_at IS NULL
  FOR UPDATE;

  IF v_old_status <> 'installed' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'old component state changed concurrently';
  END IF;

  IF v_new_status <> 'available' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new component state changed concurrently or is not available';
  END IF;

  IF v_old_model_id <> v_new_model_id THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'replacement requires same component model';
  END IF;

  IF EXISTS (SELECT 1 FROM retirement_record WHERE component_id = p_new_component_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new component is retired';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record
    WHERE aircraft_id = v_aircraft_id
      AND position_code = v_position_code
      AND removed_at IS NULL
      AND installation_id <> p_old_installation_id
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'target aircraft position is occupied';
  END IF;

  IF p_replaced_at <= v_installed_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'replacement time must be later than old installed_at';
  END IF;

  IF p_replaced_at < v_new_inbound_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'replacement time cannot be earlier than new component inbound_at';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM flight_log AS fl
    WHERE fl.aircraft_id = v_aircraft_id
      AND fl.takeoff_time <= p_replaced_at
      AND p_replaced_at < fl.landing_time
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'replacement time cannot fall inside a flight interval';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  UPDATE installation_record
  SET removed_at = p_replaced_at,
      remove_reason = p_remove_reason,
      removed_by = p_removed_by
  WHERE installation_id = p_old_installation_id
    AND removed_at IS NULL;

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'old installation state changed concurrently';
  END IF;

  UPDATE component
  SET current_status = p_old_next_status
  WHERE component_id = v_old_component_id
    AND current_status = 'installed';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'old component state changed concurrently during replacement';
  END IF;

  INSERT INTO installation_record (
    component_id, aircraft_id, position_code,
    installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by
  ) VALUES (
    p_new_component_id, v_aircraft_id, v_position_code,
    p_replaced_at, NULL, p_new_install_reason, NULL, p_new_installed_by, NULL
  );

  SET p_new_installation_id = LAST_INSERT_ID();

  UPDATE component
  SET current_status = 'installed'
  WHERE component_id = p_new_component_id
    AND current_status = 'available';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new component state changed concurrently during replacement';
  END IF;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_create_maintenance_order(
  IN p_component_id BIGINT UNSIGNED,
  IN p_maintenance_type VARCHAR(64),
  IN p_fault_description TEXT,
  IN p_created_at DATETIME,
  IN p_sent_at DATETIME,
  IN p_responsible_by BIGINT UNSIGNED,
  OUT p_maintenance_id BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_status VARCHAR(32);
  DECLARE v_dummy BIGINT UNSIGNED;

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'target record not found';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  SET p_maintenance_id = NULL;

  IF p_maintenance_type IS NULL
     OR p_maintenance_type NOT IN ('scheduled', 'corrective', 'inspection', 'overhaul', 'rework') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid maintenance_type';
  END IF;

  IF p_fault_description IS NULL OR CHAR_LENGTH(TRIM(p_fault_description)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'fault_description is required';
  END IF;

  IF p_created_at IS NULL OR p_sent_at IS NULL OR p_sent_at < p_created_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'created_at and sent_at are required, and sent_at cannot be earlier than created_at';
  END IF;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_responsible_by);

  SELECT current_status
  INTO v_status
  FROM component
  WHERE component_id = p_component_id
  FOR UPDATE;

  IF v_status <> 'maintenance_pending' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently or is not maintenance_pending';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record
    WHERE component_id = p_component_id
      AND removed_at IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'installed component cannot create maintenance';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM retirement_record
    WHERE component_id = p_component_id
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retired component cannot create maintenance';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND status IN ('open', 'in_progress')
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active maintenance order already exists';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  INSERT INTO maintenance_record (
    component_id, maintenance_type, fault_description,
    status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by
  ) VALUES (
    p_component_id, p_maintenance_type, p_fault_description,
    'open', NULL, p_created_at, p_sent_at, NULL, NULL, NULL, p_responsible_by
  );

  SET p_maintenance_id = LAST_INSERT_ID();

  SELECT maintenance_id INTO v_dummy
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id
    AND status = 'open'
  FOR UPDATE;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_start_maintenance(
  IN p_maintenance_id BIGINT UNSIGNED,
  IN p_started_at DATETIME,
  IN p_started_by BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_component_id BIGINT UNSIGNED;
  DECLARE v_sent_at DATETIME;
  DECLARE v_component_status VARCHAR(32);

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance order not found or state changed concurrently';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_started_by);

  SELECT component_id, sent_at
  INTO v_component_id, v_sent_at
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id;

  IF p_started_at < v_sent_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'started_at cannot be earlier than sent_at';
  END IF;

  SELECT current_status
  INTO v_component_status
  FROM component
  WHERE component_id = v_component_id
  FOR UPDATE;

  SELECT component_id, sent_at
  INTO v_component_id, v_sent_at
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id
    AND status = 'open'
  FOR UPDATE;

  IF v_component_status <> 'maintenance_pending' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently and is not maintenance_pending';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  UPDATE maintenance_record
  SET status = 'in_progress',
      started_at = p_started_at
  WHERE maintenance_id = p_maintenance_id
    AND status = 'open';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance order is no longer open';
  END IF;

  UPDATE component
  SET current_status = 'under_maintenance'
  WHERE component_id = v_component_id
    AND current_status = 'maintenance_pending';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently during maintenance start';
  END IF;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_complete_maintenance(
  IN p_maintenance_id BIGINT UNSIGNED,
  IN p_completed_at DATETIME,
  IN p_completed_by BIGINT UNSIGNED,
  IN p_result VARCHAR(32)
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_component_id BIGINT UNSIGNED;
  DECLARE v_started_at DATETIME;
  DECLARE v_next_status VARCHAR(32);
  DECLARE v_component_status VARCHAR(32);

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance order not found or state changed concurrently';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  IF p_result IS NULL
     OR p_result NOT IN ('repaired', 'needs_rework') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'result must be repaired or needs_rework';
  END IF;

  SET v_next_status = CASE WHEN p_result = 'repaired' THEN 'available' ELSE 'maintenance_pending' END;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_completed_by);

  SELECT component_id, started_at
  INTO v_component_id, v_started_at
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id;

  IF p_completed_at <= v_started_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completed_at must be strictly later than started_at';
  END IF;

  SELECT current_status
  INTO v_component_status
  FROM component
  WHERE component_id = v_component_id
  FOR UPDATE;

  SELECT component_id, started_at
  INTO v_component_id, v_started_at
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id
    AND status = 'in_progress'
  FOR UPDATE;

  IF v_component_status <> 'under_maintenance' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently and is not under_maintenance';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  UPDATE maintenance_record
  SET status = 'completed',
      result = p_result,
      completed_at = p_completed_at
  WHERE maintenance_id = p_maintenance_id
    AND status = 'in_progress';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance order is no longer in_progress';
  END IF;

  UPDATE component
  SET current_status = v_next_status
  WHERE component_id = v_component_id
    AND current_status = 'under_maintenance';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently during maintenance completion';
  END IF;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_cancel_maintenance(
  IN p_maintenance_id BIGINT UNSIGNED,
  IN p_cancel_reason VARCHAR(255),
  IN p_cancelled_by BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_component_id BIGINT UNSIGNED;
  DECLARE v_component_status VARCHAR(32);

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance order not found or state changed concurrently';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  IF p_cancel_reason IS NULL OR CHAR_LENGTH(TRIM(p_cancel_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'cancel_reason is required';
  END IF;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_cancelled_by);

  SELECT component_id
  INTO v_component_id
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id;

  SELECT current_status
  INTO v_component_status
  FROM component
  WHERE component_id = v_component_id
  FOR UPDATE;

  SELECT component_id
  INTO v_component_id
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id
    AND status = 'open'
  FOR UPDATE;

  IF v_component_status <> 'maintenance_pending' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently and is not maintenance_pending';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  UPDATE maintenance_record
  SET status = 'cancelled',
      cancel_reason = p_cancel_reason
  WHERE maintenance_id = p_maintenance_id
    AND status = 'open';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance order is no longer open';
  END IF;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_complete_irreparable_and_retire(
  IN p_maintenance_id BIGINT UNSIGNED,
  IN p_completed_at DATETIME,
  IN p_retired_at DATETIME,
  IN p_reason VARCHAR(255),
  IN p_approved_by BIGINT UNSIGNED,
  IN p_remark TEXT,
  OUT p_retirement_id BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_component_id BIGINT UNSIGNED;
  DECLARE v_started_at DATETIME;
  DECLARE v_component_status VARCHAR(32);

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance order not found or state changed concurrently';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  SET p_retirement_id = NULL;

  IF p_reason IS NULL OR CHAR_LENGTH(TRIM(p_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retirement reason is required';
  END IF;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_approved_by);

  SELECT component_id, started_at
  INTO v_component_id, v_started_at
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id;

  IF p_completed_at <= v_started_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completed_at must be strictly later than started_at';
  END IF;

  IF p_retired_at < p_completed_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retired_at cannot be earlier than completed_at';
  END IF;

  SELECT current_status
  INTO v_component_status
  FROM component
  WHERE component_id = v_component_id
  FOR UPDATE;

  SELECT component_id, started_at
  INTO v_component_id, v_started_at
  FROM maintenance_record
  WHERE maintenance_id = p_maintenance_id
    AND status = 'in_progress'
  FOR UPDATE;

  IF v_component_status <> 'under_maintenance' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently and is not under_maintenance';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record
    WHERE component_id = v_component_id
      AND removed_at IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active installation exists';
  END IF;

  IF EXISTS (SELECT 1 FROM retirement_record WHERE component_id = v_component_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retirement record already exists';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;
  SET @phase4_inside_irreparable_retirement = 1;

  UPDATE maintenance_record
  SET status = 'completed',
      result = 'irreparable',
      completed_at = p_completed_at
  WHERE maintenance_id = p_maintenance_id
    AND status = 'in_progress';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance order is no longer in_progress';
  END IF;

  SET @phase4_inside_irreparable_retirement = NULL;

  INSERT INTO retirement_record (
    component_id, source_maintenance_id, retired_at, reason, approved_by, remark
  ) VALUES (
    v_component_id, p_maintenance_id, p_retired_at, p_reason, p_approved_by, p_remark
  );

  SET p_retirement_id = LAST_INSERT_ID();

  UPDATE component
  SET current_status = 'retired'
  WHERE component_id = v_component_id
    AND current_status = 'under_maintenance';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently during irreparable retirement';
  END IF;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_release_maintenance_pending(
  IN p_component_id BIGINT UNSIGNED,
  IN p_released_at DATETIME,
  IN p_release_reason VARCHAR(255),
  IN p_check_conclusion TEXT,
  IN p_released_by BIGINT UNSIGNED,
  IN p_remark TEXT,
  OUT p_release_id BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_component_status VARCHAR(32);
  DECLARE v_inbound_at DATETIME;
  DECLARE v_latest_removed_at DATETIME;
  DECLARE v_latest_maintenance_event_at DATETIME;

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component not found or state changed concurrently';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  SET p_release_id = NULL;

  IF p_release_reason IS NULL OR CHAR_LENGTH(TRIM(p_release_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'release_reason is required';
  END IF;

  IF p_check_conclusion IS NULL OR CHAR_LENGTH(TRIM(p_check_conclusion)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'check_conclusion is required';
  END IF;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_released_by);

  SELECT current_status, inbound_at
  INTO v_component_status, v_inbound_at
  FROM component
  WHERE component_id = p_component_id
  FOR UPDATE;

  IF v_component_status <> 'maintenance_pending' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently or is not maintenance_pending';
  END IF;

  IF p_released_at < v_inbound_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'released_at cannot be earlier than inbound_at';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record
    WHERE component_id = p_component_id
      AND removed_at IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active installation exists';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND status IN ('open', 'in_progress')
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active maintenance order exists';
  END IF;

  IF EXISTS (SELECT 1 FROM retirement_record WHERE component_id = p_component_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retirement record already exists';
  END IF;

  SELECT MAX(removed_at)
  INTO v_latest_removed_at
  FROM installation_record
  WHERE component_id = p_component_id
    AND removed_at IS NOT NULL;

  IF v_latest_removed_at IS NOT NULL AND p_released_at < v_latest_removed_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'released_at cannot be earlier than latest removed_at';
  END IF;

  SELECT MAX(event_at)
  INTO v_latest_maintenance_event_at
  FROM (
    SELECT completed_at AS event_at
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND status = 'completed'
      AND completed_at IS NOT NULL
    UNION ALL
    SELECT sent_at
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND status = 'cancelled'
  ) AS release_events;

  IF v_latest_maintenance_event_at IS NOT NULL
     AND p_released_at < v_latest_maintenance_event_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'released_at cannot be earlier than latest maintenance completion or cancellation event';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  INSERT INTO maintenance_release_record (
    component_id, released_at, release_reason, check_conclusion, released_by, remark
  ) VALUES (
    p_component_id, p_released_at, p_release_reason, p_check_conclusion, p_released_by, p_remark
  );

  SET p_release_id = LAST_INSERT_ID();

  UPDATE component
  SET current_status = 'available'
  WHERE component_id = p_component_id
    AND current_status = 'maintenance_pending';

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently during release';
  END IF;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_retire_component(
  IN p_component_id BIGINT UNSIGNED,
  IN p_retired_at DATETIME,
  IN p_reason VARCHAR(255),
  IN p_approved_by BIGINT UNSIGNED,
  IN p_open_cancel_reason VARCHAR(255),
  IN p_remark TEXT,
  OUT p_retirement_id BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_status VARCHAR(32);
  DECLARE v_open_count INT DEFAULT 0;
  DECLARE v_in_progress_count INT DEFAULT 0;
  DECLARE v_latest_event_at DATETIME;
  DECLARE v_dummy BIGINT UNSIGNED;

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component not found or state changed concurrently';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    CALL sp_phase4_reset_guards();
    RESIGNAL;
  END;

  SET p_retirement_id = NULL;

  IF p_reason IS NULL OR CHAR_LENGTH(TRIM(p_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retirement reason is required';
  END IF;

  START TRANSACTION;
  CALL sp_phase4_assert_active_operator(p_approved_by);

  SELECT current_status
  INTO v_status
  FROM component
  WHERE component_id = p_component_id
  FOR UPDATE;

  IF v_status NOT IN ('available', 'maintenance_pending') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'normal retirement requires available or maintenance_pending component';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record
    WHERE component_id = p_component_id
      AND removed_at IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active installation must be removed before retirement';
  END IF;

  IF EXISTS (SELECT 1 FROM retirement_record WHERE component_id = p_component_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retirement record already exists';
  END IF;

  SELECT COUNT(*) INTO v_open_count
  FROM maintenance_record
  WHERE component_id = p_component_id
    AND status = 'open';

  SELECT COUNT(*) INTO v_in_progress_count
  FROM maintenance_record
  WHERE component_id = p_component_id
    AND status = 'in_progress';

  IF v_open_count + v_in_progress_count > 0 THEN
    SELECT maintenance_id INTO v_dummy
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND status IN ('open', 'in_progress')
    ORDER BY maintenance_id
    LIMIT 1
    FOR UPDATE;

    SELECT COUNT(*) INTO v_open_count
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND status = 'open';

    SELECT COUNT(*) INTO v_in_progress_count
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND status = 'in_progress';
  END IF;

  IF v_in_progress_count > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'in_progress maintenance must complete as irreparable before retirement';
  END IF;

  SELECT MAX(event_at)
  INTO v_latest_event_at
  FROM (
    SELECT inbound_at AS event_at
    FROM component
    WHERE component_id = p_component_id
    UNION ALL
    SELECT installed_at
    FROM installation_record
    WHERE component_id = p_component_id
    UNION ALL
    SELECT removed_at
    FROM installation_record
    WHERE component_id = p_component_id
      AND removed_at IS NOT NULL
    UNION ALL
    SELECT created_at
    FROM maintenance_record
    WHERE component_id = p_component_id
    UNION ALL
    SELECT sent_at
    FROM maintenance_record
    WHERE component_id = p_component_id
    UNION ALL
    SELECT started_at
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND started_at IS NOT NULL
    UNION ALL
    SELECT completed_at
    FROM maintenance_record
    WHERE component_id = p_component_id
      AND completed_at IS NOT NULL
  ) AS lifecycle_events;

  IF v_latest_event_at IS NOT NULL AND p_retired_at < v_latest_event_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retired_at cannot be earlier than existing lifecycle events';
  END IF;

  SET @phase4_inside_lifecycle_procedure = 1;

  IF v_open_count > 0 THEN
    IF p_open_cancel_reason IS NULL OR CHAR_LENGTH(TRIM(p_open_cancel_reason)) = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'open work order cancellation reason is required';
    END IF;

    UPDATE maintenance_record
    SET status = 'cancelled',
        cancel_reason = p_open_cancel_reason
    WHERE component_id = p_component_id
      AND status = 'open';

    IF ROW_COUNT() <> v_open_count THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'open maintenance state changed concurrently during retirement';
    END IF;
  END IF;

  INSERT INTO retirement_record (
    component_id, source_maintenance_id, retired_at, reason, approved_by, remark
  ) VALUES (
    p_component_id, NULL, p_retired_at, p_reason, p_approved_by, p_remark
  );

  SET p_retirement_id = LAST_INSERT_ID();

  UPDATE component
  SET current_status = 'retired'
  WHERE component_id = p_component_id
    AND current_status = v_status;

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'component state changed concurrently during retirement';
  END IF;

  CALL sp_phase4_reset_guards();
  COMMIT;
END$$

CREATE PROCEDURE sp_create_flight_log(
  IN p_aircraft_no VARCHAR(64),
  IN p_mission_no VARCHAR(64),
  IN p_mission_type VARCHAR(64),
  IN p_takeoff_time DATETIME,
  IN p_landing_time DATETIME,
  IN p_remark TEXT,
  OUT p_flight_id BIGINT UNSIGNED
)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_aircraft_id BIGINT UNSIGNED;
  DECLARE v_aircraft_status VARCHAR(32);

  DECLARE EXIT HANDLER FOR NOT FOUND
  BEGIN
    ROLLBACK;
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'aircraft not found for flight log';
  END;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SET p_flight_id = NULL;

  IF p_mission_no IS NULL OR CHAR_LENGTH(TRIM(p_mission_no)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'flight number is required';
  END IF;

  IF p_mission_type IS NULL OR CHAR_LENGTH(TRIM(p_mission_type)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'flight mission type is required';
  END IF;

  IF p_takeoff_time IS NULL OR p_landing_time IS NULL OR p_landing_time <= p_takeoff_time THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'flight time range is invalid';
  END IF;

  START TRANSACTION;

  SELECT aircraft_id, service_status
  INTO v_aircraft_id, v_aircraft_status
  FROM aircraft
  WHERE aircraft_no = p_aircraft_no
  FOR UPDATE;

  IF v_aircraft_status = 'retired' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retired aircraft cannot create flight log';
  END IF;

  IF v_aircraft_status <> 'in_service' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'aircraft is not in service for flight log';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM flight_log
    WHERE mission_no = p_mission_no
  ) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'flight number already exists';
  END IF;

  INSERT INTO flight_log (
    aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark
  ) VALUES (
    v_aircraft_id, p_mission_no, p_mission_type, p_takeoff_time, p_landing_time, p_remark
  );

  SET p_flight_id = LAST_INSERT_ID();
  COMMIT;
END$$

DELIMITER ;
