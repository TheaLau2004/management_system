-- 阶段 4 Step A：数据库业务规则触发器。
-- 首次安装脚本；若同名触发器已存在，必须先人工 SHOW CREATE 比对。
-- 会话变量只用于 SQL SECURITY DEFINER 过程与触发器协同，不是安全边界。

DELIMITER $$

CREATE TRIGGER trg_phase4_component_bu_guard
BEFORE UPDATE ON component
FOR EACH ROW
BEGIN
  IF OLD.current_status <> NEW.current_status
     AND COALESCE(@phase4_inside_lifecycle_procedure, 0) <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'component.current_status must be maintained by controlled lifecycle procedure';
  END IF;
END$$

CREATE TRIGGER trg_phase4_component_bd_no_delete
BEFORE DELETE ON component
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'component records cannot be physically deleted';
END$$

CREATE TRIGGER trg_phase4_installation_bi_rules
BEFORE INSERT ON installation_record
FOR EACH ROW
BEGIN
  IF NEW.install_reason IS NULL
     OR CHAR_LENGTH(TRIM(NEW.install_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'install_reason is required';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM component AS c
    WHERE c.component_id = NEW.component_id
      AND c.current_status = 'available'
      AND NEW.installed_at >= c.inbound_at
      AND NOT EXISTS (
        SELECT 1 FROM retirement_record AS rr
        WHERE rr.component_id = c.component_id
      )
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'component must be available, inbound, and not retired for installation';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record AS ir
    WHERE ir.component_id = NEW.component_id
      AND ir.installed_at < COALESCE(NEW.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
      AND NEW.installed_at < COALESCE(ir.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'component installation interval overlaps existing history';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM installation_record AS ir
    WHERE ir.aircraft_id = NEW.aircraft_id
      AND ir.position_code = NEW.position_code
      AND ir.installed_at < COALESCE(NEW.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
      AND NEW.installed_at < COALESCE(ir.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'aircraft position installation interval overlaps existing history';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM flight_log AS fl
    WHERE fl.aircraft_id = NEW.aircraft_id
      AND fl.takeoff_time <= NEW.installed_at
      AND NEW.installed_at < fl.landing_time
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'installed_at cannot fall inside an existing flight interval';
  END IF;

  IF NEW.removed_at IS NOT NULL THEN
    IF NEW.removed_by IS NULL
       OR NEW.remove_reason IS NULL
       OR CHAR_LENGTH(TRIM(NEW.remove_reason)) = 0
       OR NEW.removed_at <= NEW.installed_at THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'closed installation requires complete removal fields and positive duration';
    END IF;

    IF EXISTS (
      SELECT 1
      FROM flight_log AS fl
      WHERE fl.aircraft_id = NEW.aircraft_id
        AND fl.takeoff_time <= NEW.removed_at
        AND NEW.removed_at < fl.landing_time
    ) THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'removed_at cannot fall inside an existing flight interval';
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_phase4_installation_bu_rules
BEFORE UPDATE ON installation_record
FOR EACH ROW
BEGIN
  IF OLD.component_id <> NEW.component_id
     OR OLD.aircraft_id <> NEW.aircraft_id
     OR OLD.position_code <> NEW.position_code
     OR OLD.installed_at <> NEW.installed_at
     OR OLD.installed_by <> NEW.installed_by
     OR NOT (OLD.install_reason <=> NEW.install_reason) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'installation identity fields are immutable';
  END IF;

  IF OLD.removed_at IS NULL AND NEW.removed_at IS NULL THEN
    IF NOT (OLD.removed_by <=> NEW.removed_by)
       OR NOT (OLD.remove_reason <=> NEW.remove_reason) THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'active installation cannot be modified directly';
    END IF;
  END IF;

  IF OLD.removed_at IS NULL AND NEW.removed_at IS NOT NULL THEN
    IF COALESCE(@phase4_inside_lifecycle_procedure, 0) <> 1 THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'active installation can only be closed by controlled procedure';
    END IF;

    IF NEW.removed_by IS NULL
       OR NEW.remove_reason IS NULL
       OR CHAR_LENGTH(TRIM(NEW.remove_reason)) = 0
       OR NEW.removed_at <= OLD.installed_at THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'closed installation requires removed_at, removed_by, remove_reason, and positive duration';
    END IF;

    IF EXISTS (
      SELECT 1
      FROM flight_log AS fl
      WHERE fl.aircraft_id = OLD.aircraft_id
        AND fl.takeoff_time <= NEW.removed_at
        AND NEW.removed_at < fl.landing_time
    ) THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'removed_at cannot fall inside an existing flight interval';
    END IF;
  END IF;

  IF OLD.removed_at IS NOT NULL THEN
    IF NOT (OLD.removed_at <=> NEW.removed_at)
       OR NOT (OLD.removed_by <=> NEW.removed_by)
       OR NOT (OLD.remove_reason <=> NEW.remove_reason) THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'closed installation history is immutable';
    END IF;
  END IF;

  IF OLD.removed_at IS NOT NULL AND NEW.removed_at IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'closed installation cannot become active again';
  END IF;
END$$

CREATE TRIGGER trg_phase4_installation_bd_no_delete
BEFORE DELETE ON installation_record
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'installation history cannot be physically deleted';
END$$

CREATE TRIGGER trg_phase4_maintenance_bi_rules
BEFORE INSERT ON maintenance_record
FOR EACH ROW
BEGIN
  IF NEW.status IS NULL
     OR NEW.status <> 'open'
     OR NEW.result IS NOT NULL
     OR NEW.started_at IS NOT NULL
     OR NEW.completed_at IS NOT NULL
     OR NEW.cancel_reason IS NOT NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'new maintenance order must start as open with no result, start, completion, or cancellation fields';
  END IF;

  IF NEW.created_at IS NULL
     OR NEW.sent_at IS NULL
     OR NEW.sent_at < NEW.created_at THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'maintenance created_at and sent_at are required, and sent_at cannot be earlier than created_at';
  END IF;

  IF NEW.maintenance_type IS NULL
     OR NEW.maintenance_type NOT IN ('scheduled', 'corrective', 'inspection', 'overhaul', 'rework') THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'invalid maintenance_type';
  END IF;

  IF NEW.fault_description IS NULL
     OR CHAR_LENGTH(TRIM(NEW.fault_description)) = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'fault_description is required';
  END IF;

  IF NEW.responsible_by IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'responsible_by is required';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM component AS c
    WHERE c.component_id = NEW.component_id
      AND c.current_status = 'maintenance_pending'
      AND NOT EXISTS (
        SELECT 1 FROM installation_record AS ir
        WHERE ir.component_id = c.component_id
          AND ir.removed_at IS NULL
      )
      AND NOT EXISTS (
        SELECT 1 FROM retirement_record AS rr
        WHERE rr.component_id = c.component_id
      )
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'maintenance order requires maintenance_pending, not-installed, not-retired component';
  END IF;
END$$

CREATE TRIGGER trg_phase4_maintenance_bu_rules
BEFORE UPDATE ON maintenance_record
FOR EACH ROW
BEGIN
  IF OLD.status IN ('completed', 'cancelled') THEN
    IF OLD.component_id <> NEW.component_id
       OR OLD.maintenance_type <> NEW.maintenance_type
       OR OLD.fault_description <> NEW.fault_description
       OR OLD.status <> NEW.status
       OR NOT (OLD.result <=> NEW.result)
       OR OLD.created_at <> NEW.created_at
       OR OLD.sent_at <> NEW.sent_at
       OR NOT (OLD.started_at <=> NEW.started_at)
       OR NOT (OLD.completed_at <=> NEW.completed_at)
       OR NOT (OLD.cancel_reason <=> NEW.cancel_reason)
       OR OLD.responsible_by <> NEW.responsible_by THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'terminal maintenance history is immutable';
    END IF;
  END IF;

  IF OLD.status = NEW.status THEN
    IF COALESCE(@phase4_inside_lifecycle_procedure, 0) <> 1 THEN
      IF OLD.status = 'open'
         AND (
           OLD.component_id <> NEW.component_id
           OR OLD.maintenance_type <> NEW.maintenance_type
           OR OLD.fault_description <> NEW.fault_description
           OR OLD.created_at <> NEW.created_at
           OR OLD.sent_at <> NEW.sent_at
           OR OLD.responsible_by <> NEW.responsible_by
           OR NOT (OLD.started_at <=> NEW.started_at)
           OR NOT (OLD.completed_at <=> NEW.completed_at)
           OR NOT (OLD.result <=> NEW.result)
           OR NOT (OLD.cancel_reason <=> NEW.cancel_reason)
         ) THEN
        SIGNAL SQLSTATE '45000'
          SET MESSAGE_TEXT = 'open maintenance business fields cannot be tampered directly';
      END IF;

      IF OLD.status = 'in_progress'
         AND (
           OLD.component_id <> NEW.component_id
           OR OLD.maintenance_type <> NEW.maintenance_type
           OR OLD.fault_description <> NEW.fault_description
           OR OLD.created_at <> NEW.created_at
           OR OLD.sent_at <> NEW.sent_at
           OR NOT (OLD.started_at <=> NEW.started_at)
           OR OLD.responsible_by <> NEW.responsible_by
           OR NOT (OLD.completed_at <=> NEW.completed_at)
           OR NOT (OLD.result <=> NEW.result)
           OR NOT (OLD.cancel_reason <=> NEW.cancel_reason)
         ) THEN
        SIGNAL SQLSTATE '45000'
          SET MESSAGE_TEXT = 'in_progress maintenance business fields cannot be tampered directly';
      END IF;
    END IF;
  ELSE
    IF COALESCE(@phase4_inside_lifecycle_procedure, 0) <> 1 THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'maintenance status transitions require controlled procedure';
    END IF;

    IF OLD.status = 'open' AND NEW.status = 'in_progress' THEN
      IF NEW.started_at IS NULL
         OR NEW.completed_at IS NOT NULL
         OR NEW.result IS NOT NULL
         OR NEW.cancel_reason IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
          SET MESSAGE_TEXT = 'open to in_progress requires started_at only';
      END IF;
    ELSEIF OLD.status = 'open' AND NEW.status = 'cancelled' THEN
      IF NEW.cancel_reason IS NULL
         OR CHAR_LENGTH(TRIM(NEW.cancel_reason)) = 0
         OR NEW.started_at IS NOT NULL
         OR NEW.completed_at IS NOT NULL
         OR NEW.result IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
          SET MESSAGE_TEXT = 'open to cancelled requires cancel_reason only';
      END IF;
    ELSEIF OLD.status = 'in_progress' AND NEW.status = 'completed' THEN
      IF NEW.completed_at IS NULL
         OR OLD.started_at IS NULL
         OR NEW.completed_at <= OLD.started_at
         OR NEW.result IS NULL
         OR NEW.result NOT IN ('repaired', 'needs_rework', 'irreparable')
         OR NEW.cancel_reason IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
          SET MESSAGE_TEXT = 'in_progress to completed requires valid result and positive duration';
      END IF;

      IF NEW.result = 'irreparable'
         AND COALESCE(@phase4_inside_irreparable_retirement, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000'
          SET MESSAGE_TEXT = 'irreparable completion must be paired with retirement procedure';
      END IF;
    ELSE
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'illegal maintenance status transition';
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_phase4_maintenance_bd_no_delete
BEFORE DELETE ON maintenance_record
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'maintenance history cannot be physically deleted';
END$$

CREATE TRIGGER trg_phase4_release_bi_rules
BEFORE INSERT ON maintenance_release_record
FOR EACH ROW
BEGIN
  IF NEW.release_reason IS NULL
     OR CHAR_LENGTH(TRIM(NEW.release_reason)) = 0
     OR NEW.check_conclusion IS NULL
     OR CHAR_LENGTH(TRIM(NEW.check_conclusion)) = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'release_reason and check_conclusion are required';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM component AS c
    WHERE c.component_id = NEW.component_id
      AND c.current_status = 'maintenance_pending'
      AND NEW.released_at >= c.inbound_at
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'release requires maintenance_pending component and valid released_at';
  END IF;

  IF EXISTS (
    SELECT 1 FROM installation_record AS ir
    WHERE ir.component_id = NEW.component_id
      AND ir.removed_at IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'installed component cannot be released';
  END IF;

  IF EXISTS (
    SELECT 1 FROM maintenance_record AS mr
    WHERE mr.component_id = NEW.component_id
      AND mr.status IN ('open', 'in_progress')
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'component with active maintenance cannot be released';
  END IF;

  IF EXISTS (
    SELECT 1 FROM retirement_record AS rr
    WHERE rr.component_id = NEW.component_id
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'retired component cannot be released';
  END IF;

  IF EXISTS (
    SELECT 1 FROM installation_record AS ir
    WHERE ir.component_id = NEW.component_id
      AND ir.removed_at IS NOT NULL
      AND NEW.released_at < ir.removed_at
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'released_at cannot be earlier than existing removal event';
  END IF;

  IF EXISTS (
    SELECT 1 FROM maintenance_record AS mr
    WHERE mr.component_id = NEW.component_id
      AND mr.status = 'completed'
      AND mr.completed_at IS NOT NULL
      AND NEW.released_at < mr.completed_at
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'released_at cannot be earlier than completed maintenance event';
  END IF;

  IF EXISTS (
    SELECT 1 FROM maintenance_record AS mr
    WHERE mr.component_id = NEW.component_id
      AND mr.status = 'cancelled'
      AND NEW.released_at < mr.sent_at
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'released_at cannot be earlier than cancelled maintenance sent_at';
  END IF;
END$$

CREATE TRIGGER trg_phase4_release_bu_no_update
BEFORE UPDATE ON maintenance_release_record
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'maintenance release history is immutable';
END$$

CREATE TRIGGER trg_phase4_release_bd_no_delete
BEFORE DELETE ON maintenance_release_record
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'maintenance release history cannot be physically deleted';
END$$

CREATE TRIGGER trg_phase4_retirement_bi_rules
BEFORE INSERT ON retirement_record
FOR EACH ROW
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM component AS c
    WHERE c.component_id = NEW.component_id
      AND NEW.retired_at >= c.inbound_at
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'retirement time cannot be earlier than inbound time';
  END IF;

  IF EXISTS (
    SELECT 1 FROM installation_record AS ir
    WHERE ir.component_id = NEW.component_id
      AND ir.removed_at IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'component with active installation cannot be retired';
  END IF;

  IF EXISTS (
    SELECT 1 FROM maintenance_record AS mr
    WHERE mr.component_id = NEW.component_id
      AND mr.status IN ('open', 'in_progress')
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'retirement cannot leave active maintenance work order';
  END IF;

  IF NEW.source_maintenance_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1
       FROM maintenance_record AS mr
       WHERE mr.maintenance_id = NEW.source_maintenance_id
         AND mr.component_id = NEW.component_id
         AND mr.status = 'completed'
         AND mr.result = 'irreparable'
         AND mr.completed_at <= NEW.retired_at
     ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'source maintenance must be same-component completed irreparable work order';
  END IF;
END$$

CREATE TRIGGER trg_phase4_retirement_bu_no_update
BEFORE UPDATE ON retirement_record
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'retirement history is immutable';
END$$

CREATE TRIGGER trg_phase4_retirement_bd_no_delete
BEFORE DELETE ON retirement_record
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'retirement history cannot be physically deleted';
END$$

CREATE TRIGGER trg_phase4_flight_bi_rules
BEFORE INSERT ON flight_log
FOR EACH ROW
BEGIN
  IF EXISTS (
    SELECT 1
    FROM installation_record AS ir
    WHERE ir.aircraft_id = NEW.aircraft_id
      AND ir.installed_at < NEW.landing_time
      AND NEW.takeoff_time < COALESCE(ir.removed_at, CAST('9999-12-31 23:59:59' AS DATETIME))
      AND NOT (
        ir.installed_at <= NEW.takeoff_time
        AND (ir.removed_at IS NULL OR NEW.landing_time <= ir.removed_at)
      )
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'flight interval cannot partially overlap an installation interval';
  END IF;
END$$

CREATE TRIGGER trg_phase4_flight_bu_guard
BEFORE UPDATE ON flight_log
FOR EACH ROW
BEGIN
  IF OLD.aircraft_id <> NEW.aircraft_id
     OR OLD.takeoff_time <> NEW.takeoff_time
     OR OLD.landing_time <> NEW.landing_time THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'flight aircraft and time interval are immutable';
  END IF;
END$$

CREATE TRIGGER trg_phase4_flight_bd_no_delete
BEFORE DELETE ON flight_log
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'flight history cannot be physically deleted';
END$$

DELIMITER ;
