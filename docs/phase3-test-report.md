# 阶段 3：DDL 与基础测试报告

本文档正文使用中文，数据库表名、字段名、约束名和状态枚举采用英文，以便与 MySQL 脚本保持一致。

## 1. 当前执行状态

阶段 3 已在本地 MySQL 8.0.45 中实际执行并验收通过。

本报告前半部分保留执行分类、复现步骤和检查口径，用于说明如何安全重现阶段 3 建库、建表、seed、合法测试和非法测试。最终执行事实、真实输出摘要和验收结论以第 15 节“阶段 3 真实验收结果”为准。

本次真实验收遵守以下安全规则：

- 未读取 `.env`；
- 未输出或硬编码数据库密码；
- 使用 `login-path=phase3_local` 连接 MySQL；
- 未修改 `aviation_maintenance_perf`；
- 未执行 `database/06_core_cleanup.sql`；
- 未进入阶段 4。

## 2. 六份 SQL 文件执行分类

本节是阶段 3 的执行分类说明。实际执行结果见第 15 节。

### 已执行

```text
01_create_database.sql
02_core_schema.sql
```

作用：

- 创建正式数据库；
- 创建 9 张核心表、约束和索引。

### 已在空库确认后执行一次

```text
03_core_seed.sql
```

作用：

- 插入固定演示数据；
- 只允许九张核心表全为空的阶段 3 演示库首次执行；
- 不允许在已有业务数据或未知测试数据环境重复执行；
- 重复执行应由主键或唯一约束失败，从而暴露环境不为空的问题；
- 执行前必须先单独运行九条 `COUNT(*)` 并人工确认全部为 0，再执行 seed 事务；
- 如果任意 `INSERT` 失败，不得继续 `COMMIT`，应立即 `ROLLBACK` 并记录错误。

### 已执行并通过

```text
04_core_valid_tests.sql
```

作用：

- 验证合法业务流程；
- 事务末尾 `ROLLBACK`；
- 不污染 seed 数据。

### 已逐条选择性执行并通过

```text
05_core_invalid_tests.sql
```

作用：

- 验证非法数据被约束拒绝；
- 每个编号测试预期报错；
- 不得整份盲目一次性执行；
- 每项错误后确认并执行 `ROLLBACK`。

### 未执行

```text
06_core_cleanup.sql
```

作用：

- 仅在需要清理阶段 3 演示数据时使用；
- 默认 `ROLLBACK`，只预演清理范围；
- 正式清理需要人工确认后改为 `COMMIT`。

## 3. 执行流程记录

本次实际执行遵循以下顺序；这也可作为后续复现步骤：

```text
1. database/01_create_database.sql
2. database/02_core_schema.sql
3. database/03_core_seed.sql
4. database/04_core_valid_tests.sql
5. database/05_core_invalid_tests.sql
```

`03_core_seed.sql` 是一次性固定演示数据初始化脚本，只有在九张核心表均为空时才允许执行。它不使用 upsert，不会覆盖已有数据；重复执行应触发主键或唯一约束错误。实际执行必须分成两步：先执行九条计数查询并人工确认全部为 0，再执行 `START TRANSACTION` 到 `COMMIT` 的 seed 事务。

非法测试脚本中的每个编号测试预期失败，建议逐条执行。不要一次性批量执行后把整体报错视为脚本失败。每条非法测试出现预期错误后，如客户端仍处于事务中，应人工执行 `ROLLBACK`，再进入下一条测试，避免上一条失败事务影响后续判断。

`database/02_core_schema.sql` 使用 `CREATE TABLE IF NOT EXISTS`，该写法只能在同名表不存在时创建新表，不能自动升级已有旧表结构。人工执行前必须先检查 `SHOW TABLES`；如果发现同名表已经存在，应继续比较 `SHOW CREATE TABLE`，不要直接假设重新运行脚本后表结构已经更新。本阶段不得自动 `DROP TABLE` 或 `DROP DATABASE`。

## 4. 执行前安全检查流程

以下命令是本次执行前使用的安全检查流程：

```sql
SELECT VERSION();
SHOW DATABASES LIKE 'aviation_maintenance';
USE aviation_maintenance;
SHOW TABLES;
```

如果发现以下任一情况，应停止执行 `02_core_schema.sql` 并先人工审查：

- 正式库中已经存在同名核心业务表；
- 同名核心业务表已有非空数据；
- 现有表结构与阶段 3 设计不同但需要保留。

本阶段不得执行无条件 `DROP DATABASE aviation_maintenance`。

执行 seed 前，还必须人工确认九张核心表均为空：

```sql
SELECT COUNT(*) AS aircraft_count FROM aircraft;
SELECT COUNT(*) AS component_model_count FROM component_model;
SELECT COUNT(*) AS component_count FROM component;
SELECT COUNT(*) AS operator_user_count FROM operator_user;
SELECT COUNT(*) AS installation_record_count FROM installation_record;
SELECT COUNT(*) AS maintenance_record_count FROM maintenance_record;
SELECT COUNT(*) AS maintenance_release_record_count FROM maintenance_release_record;
SELECT COUNT(*) AS flight_log_count FROM flight_log;
SELECT COUNT(*) AS retirement_record_count FROM retirement_record;
```

九个计数都必须为 0，才能执行 `03_core_seed.sql`。只要任意一张表不为空，就停止执行并人工检查；不得自动删除已有数据，不得通过 seed 覆盖已有数据。

seed 事务中如果任意 `INSERT` 失败，不得继续 `COMMIT`；应立即执行 `ROLLBACK`，并记录出错语句、MySQL 错误码和错误信息。

## 5. SHOW TABLES 检查口径

本节说明 `SHOW TABLES` 的检查口径。真实 `SHOW TABLES` 结果见第 15.3 节。阶段 3 验收要求正式库中实际存在且仅存在以下 9 张核心表：

```text
aircraft
component_model
component
operator_user
installation_record
maintenance_record
maintenance_release_record
flight_log
retirement_record
```

本阶段不得出现：

```text
naca_import_batch
airfoil
airfoil_coordinate
airfoil_polar_condition
airfoil_polar_point
component_model_airfoil
performance_dataset
performance_test_result
```

## 6. 关键 SHOW CREATE TABLE 检查口径

本节说明 `SHOW CREATE TABLE` 的检查口径。真实表结构摘要见第 15.4 节。本阶段重点检查：

### `component`

真实验收应确认：

- `uk_component_no`
- `ck_component_current_status`
- `fk_component_model`
- `idx_component_model_id`
- `idx_component_current_status`
- 没有 `is_retired`
- 没有 `total_flight_hours`

### `installation_record`

真实验收应确认：

- `ck_installation_active_or_closed`
- `fk_installation_component`
- `fk_installation_aircraft`
- `fk_installation_installed_by`
- `fk_installation_removed_by`
- `idx_installation_component_installed_at`
- `idx_installation_aircraft_position_installed_at`
- `idx_installation_removed_at`
- 没有安装记录 `status` 字段

### `operator_user`

真实验收应确认：

- `uk_operator_user_no`
- `ck_operator_user_is_active`

### `maintenance_record`

真实验收应确认：

- `sent_at`
- `ck_maintenance_status`
- `ck_maintenance_type`
- `ck_maintenance_result`
- `ck_maintenance_status_fields`
- `ck_maintenance_time_order`
- `fk_maintenance_component`
- `fk_maintenance_responsible_by`
- `idx_maintenance_component_created_at`
- `idx_maintenance_component_status`

### `retirement_record`

真实验收应确认：

- `source_maintenance_id`
- `uk_retirement_component`
- `uk_retirement_source_maintenance`
- `fk_retirement_component`
- `fk_retirement_source_maintenance`
- `fk_retirement_approved_by`
- `idx_retirement_retired_at`

## 7. seed 计数验收口径

本节说明 seed 计数验收口径。真实 seed 前后计数见第 15.5 节。执行 seed 后至少运行：

```sql
SELECT COUNT(*) FROM aircraft;
SELECT COUNT(*) FROM component_model;
SELECT COUNT(*) FROM component;
SELECT COUNT(*) FROM installation_record;
SELECT COUNT(*) FROM maintenance_record;
SELECT COUNT(*) FROM maintenance_release_record;
SELECT COUNT(*) FROM flight_log;
SELECT COUNT(*) FROM retirement_record;
SELECT COUNT(*) FROM operator_user;
```

阶段 3 seed 的验收目标记录数：

| 表 | 目标行数 |
|---|---:|
| `aircraft` | 3 |
| `component_model` | 4 |
| `component` | 8 |
| `operator_user` | 5 |
| `installation_record` | 5 |
| `maintenance_record` | 7 |
| `maintenance_release_record` | 1 |
| `flight_log` | 5 |
| `retirement_record` | 2 |

`03_core_seed.sql` 是一次性固定演示数据初始化脚本。只有在确认九张核心表为空时才允许执行。脚本使用显式事务保护：`START TRANSACTION` 位于所有 seed `INSERT` 之前，`COMMIT` 位于所有 seed `INSERT` 之后。重复执行应由主键或唯一约束失败，从而暴露数据库并非空库、seed 已经执行过、固定业务编号与主键不一致或演示环境被其他数据污染的问题。

`maintenance_id = 3007` 表示一张最初创建为 `open`、但在维修开始前因故障未复现而被更新为 `cancelled` 的工单。seed 保存的是该工单的最终状态，并不意味着数据库中需要同时存在一条 `open` 记录和一条 `cancelled` 记录。该记录满足 `started_at IS NULL`、`completed_at IS NULL`、`result IS NULL`、`cancel_reason IS NOT NULL`。取消工单本身不会自动恢复部件可用状态，后续由 `maintenance_release_record = 4001` 独立记录检查结论和恢复操作；`released_at` 晚于该工单的 `sent_at`，`component_id = 1001` 当前状态为 `available` 是因为后续执行了解除待维修操作。

## 8. 索引验收口径

本节说明索引验收口径。真实索引结果见第 15.9 节。验收时执行：

```sql
SHOW INDEX FROM component;
SHOW INDEX FROM installation_record;
SHOW INDEX FROM maintenance_record;
SHOW INDEX FROM flight_log;
```

重点索引：

- `idx_component_model_id`
- `idx_component_current_status`
- `idx_installation_component_installed_at`
- `idx_installation_aircraft_position_installed_at`
- `idx_installation_removed_at`
- `idx_maintenance_component_created_at`
- `idx_maintenance_component_status`
- `idx_flight_aircraft_takeoff_landing`

## 9. 合法测试复现清单

本节说明合法测试覆盖内容。真实合法测试执行结果见第 15.7 节。`database/04_core_valid_tests.sql` 包含：

1. 查询所有核心表；
2. 插入合法飞机；
3. 插入合法部件型号；
4. 插入合法部件；
5. 插入合法 active 安装记录；
6. 插入合法 closed 安装记录；
7. 插入合法 `open` 维修工单；
8. 演示完整修复流程：`available → maintenance_pending → open → in_progress → under_maintenance → completed + repaired → available`；
9. 使用独立部件演示解除待维修流程，且该部件没有活动维修工单；
10. 插入合法飞行记录；
11. 插入合法非维修原因退役记录；
12. 演示完整不可修复退役流程：`available → maintenance_pending → open → in_progress → under_maintenance → completed + irreparable → retirement_record → retired`；
13. 将生命周期追溯拆成基本信息、安装历史、维修历史、解除待维修历史和退役记录五段查询，避免安装、维修、退役一对多连接造成行数乘法膨胀。

合法测试使用 9000 编号段，并在事务末尾 `ROLLBACK`，避免污染 seed 数据。

## 10. 非法测试复现清单

本节说明非法测试覆盖内容。真实 I01-I24 执行结果、错误码和实际触发约束见第 15.8 节。`database/05_core_invalid_tests.sql` 中以下测试应由当前 DDL 直接拦截：

1. 重复 `aircraft_no`；
2. 重复 `model_code`；
3. 重复 `component_no`；
4. 不存在的 `model_id`；
5. 非法 `component.current_status`；
6. `design_life_hours <= 0`；
7. `removed_at <= installed_at`；
8. closed 安装缺少 `removed_by`；
9. closed 安装缺少 `remove_reason`；
10. active 安装却填写 `removed_by` 或 `remove_reason`；
11. 非法维修工单状态；
12. 非法维修结果；
13. `created_at > sent_at`；
14. `completed_at <= started_at`；
15. `open` 工单却填写 `result`；
16. `completed` 工单缺少 `result`；
17. `cancelled` 工单缺少 `cancel_reason`；
18. `landing_time <= takeoff_time`；
19. 同一部件插入第二条退役记录；
20. 重复非空 `source_maintenance_id`；
21. 不存在的飞机产生飞行记录；
22. 不存在的人员作为责任人；
23. 非法 `maintenance_type`；
24. `operator_user.is_active` 写入非 0/1 整数。

## 11. cleanup 清理脚本说明

`database/06_core_cleanup.sql` 默认是“清理范围预演脚本”，不是立即生效的清理脚本。默认末尾执行 `ROLLBACK`，因此不会实际删除数据。

真正清理时需要人工完成：

1. 先确认当前数据库只包含阶段 3 固定演示数据；
2. 开启事务；
3. 执行各条 `DELETE`；
4. 检查各语句受影响行数；
5. 检查是否只命中阶段 3 固定编号范围；
6. 人工确认后将末尾改为 `COMMIT;`；
7. 真正提交时不得同时保留最后的 `ROLLBACK;`。

清理顺序为：`retirement_record`、`flight_log`、`maintenance_release_record`、`maintenance_record`、`installation_record`、`component`、`operator_user`、`component_model`、`aircraft`。固定编号范围为：`aircraft` 101-103、`component_model` 101-104、`operator_user` 101-105、`component` 1001-1008、`installation_record` 2001-2005、`maintenance_record` 3001-3007、`maintenance_release_record` 4001-4002、`flight_log` 5001-5005、`retirement_record` 6001-6002；各表还保留 9001-9999 作为测试中途未回滚时的临时数据保护范围。

## 12. 阶段 4 留项

以下规则已在 `database/05_core_invalid_tests.sql` 和 `docs/phase3-ddl-notes.md` 中标记为“阶段 4数据库业务规则与事务实现”：

1. 已退役部件再次安装；
2. 同一部件出现两条 active 安装记录；
3. 同一飞机同一位置出现两个 active 部件；
4. 历史安装时间区间重叠；
5. 安装时间早于入库时间；
6. 同一部件存在两张活动维修工单；
7. `available` 部件直接开始维修；
8. `source_maintenance_id` 引用其他部件的工单；
9. `source_maintenance_id` 引用非 `irreparable` 工单；
10. 退役后仍存在活动维修工单；
11. 状态字段与历史记录不一致；
12. 飞行期间拆卸或更换部件。

## 13. AI 生成内容的人工审查与修正

本轮阶段 3 生成内容需要重点人工审查：

- `CHECK` 表达式是否在 MySQL 8.0.45 中可执行；
- `installation_record` 的 active/closed 二选一规则是否符合阶段 1 和阶段 2；
- `maintenance_record` 的 `sent_at`、`started_at`、`completed_at` 时间链是否清晰；
- `maintenance_record.maintenance_type` 的枚举范围是否满足阶段 3 演示需要；
- `retirement_record.source_maintenance_id` 的唯一性是否满足不可修复维修来源追溯；
- `flight_log.mission_no` 采用“可空，非空唯一”是否符合演示数据需要；
- seed 数据中 `component.current_status` 与历史记录是否自洽；
- seed 是否只在空库首次执行，且重复执行会由主键或唯一约束明确报错；
- seed 是否已使用显式事务保护，且失败时不会继续提交；
- seed 中 `maintenance_id = 3007` 是否表达“一张工单保存最终 cancelled 状态”，以及它与 `maintenance_release_record = 4001` 是否形成“取消工单不自动恢复、解除待维修独立发生”的完整故事；
- cleanup 是否仍然默认 `ROLLBACK`，没有被改成自动提交删除；
- V13 生命周期追溯是否已避免一对多连接带来的重复行误解；
- 阶段 4 留项是否没有被阶段 3 DDL 伪装实现。

本轮定向修正还需要在审计记录中说明：seed 初版采用 upsert，可能掩盖“固定业务编号存在但主键不一致”的演示库污染问题；现已改为普通 `INSERT` 和空库首次执行策略。V08、V09、V12 和 V13 原先容易被理解成“只插入孤立记录”或“一次大连接追溯”，现已改成可解释的业务流程或分段查询；这属于阶段 3 文档和测试脚本的精确化，不代表进入阶段 4 事务实现。

## 14. 当前错误记录

阶段 3 已实际执行 MySQL 验收。真实执行过程中未出现需要修正脚本的 DDL、seed 或合法测试错误；非法测试 I01-I24 的报错均为预期拒绝，详见第 15.8 节。

后续若重新执行或迁移环境时出现非预期错误，应记录：

- 错误语句；
- MySQL 错误码和错误信息；
- 原因分析；
- 修正方式；
- 是否需要同步修改阶段 2 文档或阶段 3 SQL。

## 15. 阶段 3 真实验收结果

### 15.1 执行环境

实际执行时间：`2026-06-14 17:28:20 +08:00`

MySQL 客户端：

```text
C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe
Ver 8.0.45 for Win64 on x86_64
```

MySQL 服务端版本：

```text
8.0.45
```

实际连接方式：

```text
login-path=phase3_local
```

本次未读取 `.env`，未输出数据库密码，未使用明文 `--password=...`，未修改 `aviation_maintenance_perf`，未执行 `database/06_core_cleanup.sql`。

### 15.2 执行前数据库状态

执行前 `aviation_maintenance` 已存在，但 `SHOW TABLES` 无结果，表示正式库中尚无表。随后实际执行：

```text
database/01_create_database.sql
database/02_core_schema.sql
```

两份脚本均执行成功。

### 15.3 SHOW TABLES 真实结果

实际存在且仅存在 9 张核心表：

```text
aircraft
component
component_model
flight_log
installation_record
maintenance_record
maintenance_release_record
operator_user
retirement_record
```

未出现 NACA 表、性能表或阶段 4 对象。

### 15.4 关键表结构摘要

实际 `SHOW CREATE TABLE` 已确认：

| 表 | 真实存在的关键约束和索引 |
|---|---|
| `aircraft` | `PRIMARY KEY`、`uk_aircraft_no`、`ck_aircraft_service_status`、`ENGINE=InnoDB`、`utf8mb4` |
| `component_model` | `PRIMARY KEY`、`uk_component_model_code`、`ck_component_model_category`、`ck_component_model_design_life`、`ck_component_model_maintenance_interval` |
| `operator_user` | `PRIMARY KEY`、`uk_operator_user_no`、`ck_operator_user_is_active` |
| `component` | `PRIMARY KEY`、`uk_component_no`、`fk_component_model`、`ck_component_current_status`、`ck_component_manufacture_before_inbound`、`idx_component_model_id`、`idx_component_current_status` |
| `installation_record` | `fk_installation_component`、`fk_installation_aircraft`、`fk_installation_installed_by`、`fk_installation_removed_by`、`ck_installation_active_or_closed`、安装相关索引 |
| `maintenance_record` | `fk_maintenance_component`、`fk_maintenance_responsible_by`、`ck_maintenance_status`、`ck_maintenance_type`、`ck_maintenance_result`、`ck_maintenance_status_fields`、`ck_maintenance_time_order`、维修相关索引 |
| `maintenance_release_record` | `fk_release_component`、`fk_release_released_by`、`idx_release_component_released_at`、`idx_release_released_by` |
| `flight_log` | `uk_flight_log_mission_no`、`fk_flight_aircraft`、`ck_flight_log_time_order`、`idx_flight_aircraft_takeoff_landing` |
| `retirement_record` | `uk_retirement_component`、`uk_retirement_source_maintenance`、`fk_retirement_component`、`fk_retirement_source_maintenance`、`fk_retirement_approved_by`、退役相关索引 |

外键实际均显示 `ON DELETE RESTRICT ON UPDATE RESTRICT`。所有表均为 `ENGINE=InnoDB`、`DEFAULT CHARSET=utf8mb4`、`COLLATE=utf8mb4_0900_ai_ci`。

### 15.5 seed 前后真实计数

seed 前九张表计数均为 0。执行 `database/03_core_seed.sql` 成功，事务完整提交。

seed 后真实计数：

| 表 | 实际行数 | 预期行数 | 结果 |
|---|---:|---:|---|
| `aircraft` | 3 | 3 | 通过 |
| `component_model` | 4 | 4 | 通过 |
| `operator_user` | 5 | 5 | 通过 |
| `component` | 8 | 8 | 通过 |
| `installation_record` | 5 | 5 | 通过 |
| `maintenance_record` | 7 | 7 | 通过 |
| `maintenance_release_record` | 1 | 1 | 通过 |
| `flight_log` | 5 | 5 | 通过 |
| `retirement_record` | 2 | 2 | 通过 |

### 15.6 seed 业务一致性检查

实际查询确认：

- `1002`、`1007` 的 `current_status` 为 `installed`，并存在 `removed_at IS NULL` 的 active 安装记录。
- `1003` 的 `current_status` 为 `maintenance_pending`，存在 `maintenance_id = 3001` 的 `open` 工单。
- `1004` 的 `current_status` 为 `under_maintenance`，存在 `maintenance_id = 3002` 的 `in_progress` 工单。
- `1005`、`1008` 的 `current_status` 为 `retired`，均存在退役记录。
- `1008` 的 `retirement_record.source_maintenance_id = 3005`。
- `3005` 为 `completed + irreparable`。
- `3007` 为 `cancelled`，且 `started_at`、`completed_at`、`result` 均为空，`cancel_reason` 非空。
- `4001` 是 `1001` 的独立解除待维修记录。

### 15.7 合法测试真实结果

实际执行 `database/04_core_valid_tests.sql` 成功。V01 至 V13 均实际通过，文件末尾 `ROLLBACK` 成功执行。

9000 编号段残留检查：

| 表 | 9001-9999 残留行数 |
|---|---:|
| `aircraft` | 0 |
| `component_model` | 0 |
| `component` | 0 |
| `installation_record` | 0 |
| `maintenance_record` | 0 |
| `maintenance_release_record` | 0 |
| `flight_log` | 0 |
| `retirement_record` | 0 |

说明：MySQL 的 `AUTO_INCREMENT` 计数器可能因回滚测试或失败插入被推进，但没有实际测试行残留。

### 15.8 非法测试真实结果

I01 至 I24 均逐项独立执行。所有非法 SQL 均被预期约束拒绝，每项残留检查为 0。

| 编号 | 实际错误码 | 实际触发约束 | 结果 |
|---|---:|---|---|
| I01 | 1062 | `aircraft.uk_aircraft_no` | 通过 |
| I02 | 1062 | `component_model.uk_component_model_code` | 通过 |
| I03 | 1062 | `component.uk_component_no` | 通过 |
| I04 | 1452 | `fk_component_model` | 通过 |
| I05 | 3819 | `ck_component_current_status` | 通过 |
| I06 | 3819 | `ck_component_model_design_life` | 通过 |
| I07 | 3819 | `ck_installation_active_or_closed` | 通过 |
| I08 | 3819 | `ck_installation_active_or_closed` | 通过 |
| I09 | 3819 | `ck_installation_active_or_closed` | 通过 |
| I10 | 3819 | `ck_installation_active_or_closed` | 通过 |
| I11 | 3819 | `ck_maintenance_status` | 通过 |
| I12 | 3819 | `ck_maintenance_result` | 通过 |
| I13 | 3819 | `ck_maintenance_time_order` | 通过 |
| I14 | 3819 | `ck_maintenance_time_order` | 通过 |
| I15 | 3819 | `ck_maintenance_status_fields` | 通过 |
| I16 | 3819 | `ck_maintenance_status_fields` | 通过 |
| I17 | 3819 | `ck_maintenance_status_fields` | 通过 |
| I18 | 3819 | `ck_flight_log_time_order` | 通过 |
| I19 | 1062 | `retirement_record.uk_retirement_component` | 通过 |
| I20 | 1062 | `retirement_record.uk_retirement_source_maintenance` | 通过 |
| I21 | 1452 | `fk_flight_aircraft` | 通过 |
| I22 | 1452 | `fk_maintenance_responsible_by` | 通过 |
| I23 | 3819 | `ck_maintenance_type` | 通过 |
| I24 | 3819 | `ck_operator_user_is_active` | 通过 |

实际错误信息类型包括：

- `Duplicate entry ... for key ...`
- `Cannot add or update a child row: a foreign key constraint fails ...`
- `Check constraint '...' is violated.`

### 15.9 索引真实结果

实际 `SHOW INDEX` 确认以下索引存在：

- `component`：`PRIMARY`、`uk_component_no`、`idx_component_model_id`、`idx_component_current_status`
- `installation_record`：`PRIMARY`、`idx_installation_component_installed_at(component_id, installed_at)`、`idx_installation_aircraft_position_installed_at(aircraft_id, position_code, installed_at)`、`idx_installation_removed_at`、`idx_installation_installed_by`、`idx_installation_removed_by`
- `maintenance_record`：`PRIMARY`、`idx_maintenance_component_created_at(component_id, created_at)`、`idx_maintenance_component_status(component_id, status)`、`idx_maintenance_responsible_by`
- `maintenance_release_record`：`PRIMARY`、`idx_release_component_released_at(component_id, released_at)`、`idx_release_released_by`
- `flight_log`：`PRIMARY`、`uk_flight_log_mission_no`、`idx_flight_aircraft_takeoff_landing(aircraft_id, takeoff_time, landing_time)`
- `retirement_record`：`PRIMARY`、`uk_retirement_component`、`uk_retirement_source_maintenance`、`idx_retirement_retired_at`、`idx_retirement_approved_by`

### 15.10 验收结论

阶段 3 真实验收通过。

通过依据：

- 实际连接 MySQL 8.0.45 成功；
- 正式库中实际创建了 9 张核心表；
- 主键、唯一约束、外键、CHECK、索引、InnoDB、utf8mb4 和 RESTRICT 策略真实存在；
- seed 前为空，seed 后计数与预期完全一致；
- 合法测试全部成功且无 9000 段残留；
- I01-I24 非法测试全部被预期约束拒绝；
- 未执行 cleanup；
- 未修改 `aviation_maintenance_perf`；
- 未进入阶段 4。
