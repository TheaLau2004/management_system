# 阶段 4 并发测试步骤

本文档正文使用中文，数据库表名、字段名、存储过程名和状态枚举采用英文，以便与 SQL 脚本保持一致。

本文件只记录人工双连接测试步骤，不自动连接或修改数据库。所有测试均在独立测试库 `aviation_maintenance_stage4_test` 中执行，不能在正式库 `aviation_maintenance` 中执行。

## 统一原则

阶段 4 的业务过程内部会 `START TRANSACTION` 和 `COMMIT`，因此不能用“连接 A 调用过程后不提交”的方式制造锁等待。主要并发一致性测试采用如下模式：

1. 连接 A 使用 DBA 测试连接，显式 `START TRANSACTION`。
2. 连接 A 按正式锁顺序锁定资源。
3. 连接 A 在未提交事务中写入冲突事实。
4. 连接 B 调用正式业务过程并等待。
5. 连接 A `COMMIT`。
6. 连接 B 醒来后重新读取现状，并因状态变化、业务规则或唯一索引失败。
7. 执行最终一致性查询。

不得跨连接共享 `@variables`。连接 A 中的 `@phase4_inside_lifecycle_procedure` 只允许在独立测试库、DBA 手工并发测试中使用，用来模拟业务过程内部的多表写入；它不属于正式业务操作，也不是安全边界。

每个并发场景建议在可重建的测试库中单独执行。测试结束后如需清理，优先整体重建 `aviation_maintenance_stage4_test`，不得在正式库中手工删除核心历史。

若任一连接中途异常、锁等待超时、人工误操作或需要提前终止，必须执行异常恢复：

```sql
ROLLBACK;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;
```

随后关闭当前连接，重建 `aviation_maintenance_stage4_test` 或至少重新执行最终一致性检查，确认没有残留 active 安装、active 维修工单或错误状态。不得带着残留 guard 变量继续下一个并发场景。

MySQL 8.0.45 不支持以 `SELECT @@in_transaction` 读取该状态，因此使用 `information_schema.innodb_trx` 确认当前连接存在活动 InnoDB 事务。该检查只用于观察连接 A 的事务和锁状态，不改变业务 SQL、锁顺序或最终判定条件。

```sql
SELECT
  trx_mysql_thread_id,
  trx_state,
  trx_started,
  trx_rows_locked,
  trx_rows_modified
FROM information_schema.innodb_trx
WHERE trx_mysql_thread_id = CONNECTION_ID();
```

## C01：同一部件并发安装

业务目标：同一部件最多一条 active 安装记录。连接 A 先提交安装事实，连接 B 醒来后必须失败。

### 连接 A

```sql
USE aviation_maintenance_stage4_test;
SELECT CONNECTION_ID() AS connection_a_id;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;

START TRANSACTION;

SELECT aircraft_id
FROM aircraft
WHERE aircraft_id = 9201
FOR UPDATE;

SELECT component_id
FROM component
WHERE component_id = 9207
FOR UPDATE;

SET @phase4_inside_lifecycle_procedure = 1;

INSERT INTO installation_record (
  component_id,
  aircraft_id,
  position_code,
  installed_at,
  install_reason,
  installed_by
)
VALUES (
  9207,
  9201,
  'P4TEST-C01-A',
  '2026-06-21 08:00:00',
  'C01 connection A test write',
  9201
);

UPDATE component
SET current_status = 'installed'
WHERE component_id = 9207;

SELECT
  trx_mysql_thread_id,
  trx_state,
  trx_started,
  trx_rows_locked,
  trx_rows_modified
FROM information_schema.innodb_trx
WHERE trx_mysql_thread_id = CONNECTION_ID();
```

保持事务不提交。

### 连接 B

```sql
USE aviation_maintenance_stage4_test;
SELECT CONNECTION_ID() AS connection_b_id;

CALL sp_install_component(
  9207,
  9202,
  'P4TEST-C01-B',
  '2026-06-21 08:01:00',
  'C01 connection B competing install',
  9201,
  @c01_b_installation_id
);
```

预期：连接 B 等待 9207 的部件行锁。

### 连接 A 提交

```sql
COMMIT;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;
```

预期：连接 B 醒来后失败，错误应指向部件已不是 `available`、状态并发变化，或 active installation 唯一冲突。

### 最终检查

```sql
SELECT component_id, COUNT(*) AS active_installation_count
FROM installation_record
WHERE component_id = 9207
  AND removed_at IS NULL
GROUP BY component_id
HAVING COUNT(*) > 1;
```

期望返回 0 行。

## C02：同一飞机同一位置并发占用

业务目标：同一飞机同一 `position_code` 同一时刻只能有一个 active 部件。连接 A 先提交位置占用，连接 B 醒来后必须失败。

### 连接 A

```sql
USE aviation_maintenance_stage4_test;
SELECT CONNECTION_ID() AS connection_a_id;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;

START TRANSACTION;

SELECT aircraft_id
FROM aircraft
WHERE aircraft_id = 9202
FOR UPDATE;

SELECT component_id
FROM component
WHERE component_id = 9208
FOR UPDATE;

SET @phase4_inside_lifecycle_procedure = 1;

INSERT INTO installation_record (
  component_id,
  aircraft_id,
  position_code,
  installed_at,
  install_reason,
  installed_by
)
VALUES (
  9208,
  9202,
  'P4TEST-C02-POS',
  '2026-06-22 08:00:00',
  'C02 connection A position write',
  9201
);

UPDATE component
SET current_status = 'installed'
WHERE component_id = 9208;

SELECT
  trx_mysql_thread_id,
  trx_state,
  trx_started,
  trx_rows_locked,
  trx_rows_modified
FROM information_schema.innodb_trx
WHERE trx_mysql_thread_id = CONNECTION_ID();
```

保持事务不提交。

### 连接 B

```sql
USE aviation_maintenance_stage4_test;
SELECT CONNECTION_ID() AS connection_b_id;

CALL sp_install_component(
  9209,
  9202,
  'P4TEST-C02-POS',
  '2026-06-22 08:01:00',
  'C02 connection B competing position install',
  9201,
  @c02_b_installation_id
);
```

预期：连接 B 等待 9202 的 aircraft 行锁。

### 连接 A 提交

```sql
COMMIT;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;
```

预期：连接 B 醒来后失败，错误应指向飞机位置已被占用或 active aircraft-position 唯一冲突。

### 最终检查

```sql
SELECT aircraft_id, position_code, COUNT(*) AS active_count
FROM installation_record
WHERE removed_at IS NULL
GROUP BY aircraft_id, position_code
HAVING COUNT(*) > 1;
```

期望返回 0 行。

## C03：同一部件并发创建活动维修工单

业务目标：同一部件最多一张活动维修工单，`open` 和 `in_progress` 都属于活动状态。连接 A 先提交 open 工单，连接 B 醒来后必须失败。

### 连接 A

```sql
USE aviation_maintenance_stage4_test;
SELECT CONNECTION_ID() AS connection_a_id;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;

START TRANSACTION;

SELECT component_id, current_status
FROM component
WHERE component_id = 9206
FOR UPDATE;

INSERT INTO maintenance_record (
  component_id,
  maintenance_type,
  fault_description,
  status,
  result,
  created_at,
  sent_at,
  started_at,
  completed_at,
  cancel_reason,
  responsible_by
)
VALUES (
  9206,
  'inspection',
  'C03 connection A open order',
  'open',
  NULL,
  '2026-06-23 08:00:00',
  '2026-06-23 08:10:00',
  NULL,
  NULL,
  NULL,
  9201
);

SELECT
  trx_mysql_thread_id,
  trx_state,
  trx_started,
  trx_rows_locked,
  trx_rows_modified
FROM information_schema.innodb_trx
WHERE trx_mysql_thread_id = CONNECTION_ID();
```

保持事务不提交。

### 连接 B

```sql
USE aviation_maintenance_stage4_test;
SELECT CONNECTION_ID() AS connection_b_id;

CALL sp_create_maintenance_order(
  9206,
  'corrective',
  'C03 connection B duplicate active maintenance',
  '2026-06-23 08:05:00',
  '2026-06-23 08:15:00',
  9201,
  @c03_b_maintenance_id
);
```

预期：连接 B 等待 9206 的部件行锁。

### 连接 A 提交

```sql
COMMIT;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;
```

预期：连接 B 醒来后失败，错误应指向 `active maintenance order already exists` 或活动维修唯一索引冲突。

### 最终检查

```sql
SELECT component_id, COUNT(*) AS active_maintenance_count
FROM maintenance_record
WHERE status IN ('open', 'in_progress')
GROUP BY component_id
HAVING COUNT(*) > 1;
```

期望返回 0 行。

## C04：安装与退役并发

本场景采用“安装先提交”方向：连接 A 在未提交事务中安装 9210，连接 B 尝试退役同一部件。连接 A 提交后，连接 B 必须失败。

### 连接 A

```sql
USE aviation_maintenance_stage4_test;
SELECT CONNECTION_ID() AS connection_a_id;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;

START TRANSACTION;

SELECT aircraft_id
FROM aircraft
WHERE aircraft_id = 9201
FOR UPDATE;

SELECT component_id
FROM component
WHERE component_id = 9210
FOR UPDATE;

SET @phase4_inside_lifecycle_procedure = 1;

INSERT INTO installation_record (
  component_id,
  aircraft_id,
  position_code,
  installed_at,
  install_reason,
  installed_by
)
VALUES (
  9210,
  9201,
  'P4TEST-C04-A',
  '2026-06-24 08:00:00',
  'C04 connection A install before retirement',
  9201
);

UPDATE component
SET current_status = 'installed'
WHERE component_id = 9210;

SELECT
  trx_mysql_thread_id,
  trx_state,
  trx_started,
  trx_rows_locked,
  trx_rows_modified
FROM information_schema.innodb_trx
WHERE trx_mysql_thread_id = CONNECTION_ID();
```

保持事务不提交。

### 连接 B

```sql
USE aviation_maintenance_stage4_test;
SELECT CONNECTION_ID() AS connection_b_id;

CALL sp_retire_component(
  9210,
  '2026-06-24 09:00:00',
  'C04 connection B competing retirement',
  9201,
  NULL,
  'C04 retirement should fail after install commits',
  @c04_b_retirement_id
);
```

预期：连接 B 等待 9210 的部件行锁。

### 连接 A 提交

```sql
COMMIT;
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;
```

预期：连接 B 醒来后失败，原因是部件已为 `installed`，或存在 active installation。

### 最终检查

```sql
SELECT c.component_id, c.current_status, ir.installation_id, r.retirement_id
FROM component c
LEFT JOIN installation_record ir
  ON ir.component_id = c.component_id
 AND ir.removed_at IS NULL
LEFT JOIN retirement_record r
  ON r.component_id = c.component_id
WHERE c.component_id = 9210;
```

期望：`current_status = 'installed'`，存在 active `installation_id`，不存在 `retirement_id`。

## B01：飞行边界业务测试

飞行边界不是锁并发测试，而是半开区间业务边界测试。它可以单连接执行。

```sql
USE aviation_maintenance_stage4_test;
CALL sp_install_component(
  9209, 9201, 'P4TEST-B01-FLIGHT',
  '2026-06-25 08:00:00',
  'B01 install before flight',
  9201,
  @b01_install_id
);

INSERT INTO flight_log(
  aircraft_id, mission_no, mission_type,
  takeoff_time, landing_time, remark
)
VALUES (
  9201, 'P4TEST-B01-FLIGHT',
  'test',
  '2026-06-25 10:00:00',
  '2026-06-25 12:00:00',
  'B01 boundary flight'
);

-- 等于 takeoff_time，应失败。
CALL sp_remove_component(
  @b01_install_id,
  '2026-06-25 10:00:00',
  'B01 remove at takeoff should fail',
  9201,
  'maintenance_pending'
);

-- 等于 landing_time，可允许。
CALL sp_remove_component(
  @b01_install_id,
  '2026-06-25 12:00:00',
  'B01 remove at landing is allowed',
  9201,
  'maintenance_pending'
);
```

最终检查：

```sql
SELECT ir.installation_id, ir.removed_at, fl.takeoff_time, fl.landing_time
FROM installation_record ir
JOIN flight_log fl ON fl.aircraft_id = ir.aircraft_id
WHERE ir.removed_at IS NOT NULL
  AND fl.takeoff_time <= ir.removed_at
  AND ir.removed_at < fl.landing_time;
```

期望返回 0 行。

## 记录要求

每个场景应记录：

- 测试库名称；
- 两个连接的 `CONNECTION_ID()`；
- 连接 A 加锁和写入冲突事实的 SQL；
- 连接 B 调用的正式业务过程；
- 连接 A 的 `COMMIT` 时间；
- 连接 B 醒来后的错误信息；
- 是否出现死锁或锁等待超时；
- 最终检查 SQL 和返回结果。
