# 阶段 3：DDL 与基础测试报告

本文档正文使用中文，数据库表名、字段名、约束名和状态枚举采用英文，以便与 MySQL 脚本保持一致。

## 1. 当前执行状态

截至本轮，已生成阶段 3 SQL 脚本和说明文档，但尚未实际连接 MySQL 执行。

原因：

- 本项目要求不得读取、输出或提交真实数据库密码。
- 本地密码只应存在于 `.env`。
- 本轮未读取 `.env`，也未在命令行中硬编码密码。

因此，本报告中的 SQL 执行结果目前为“待人工执行后填写”。我没有伪造 `SHOW TABLES`、`SHOW CREATE TABLE` 或测试结果。

## 2. 建议人工执行顺序

在确认正式库中没有需要保留的同名业务表后，按以下顺序执行：

```text
1. database/01_create_database.sql
2. database/02_core_schema.sql
3. database/03_core_seed.sql
4. database/04_core_valid_tests.sql
5. database/05_core_invalid_tests.sql
```

非法测试脚本中的每个编号测试预期失败，建议逐条执行。不要一次性批量执行后把整体报错视为脚本失败。每条非法测试出现预期错误后，如客户端仍处于事务中，应人工执行 `ROLLBACK`，再进入下一条测试，避免上一条失败事务影响后续判断。

`database/02_core_schema.sql` 使用 `CREATE TABLE IF NOT EXISTS`，该写法只能在同名表不存在时创建新表，不能自动升级已有旧表结构。人工执行前必须先检查 `SHOW TABLES`；如果发现同名表已经存在，应继续比较 `SHOW CREATE TABLE`，不要直接假设重新运行脚本后表结构已经更新。本阶段不得自动 `DROP TABLE` 或 `DROP DATABASE`。

## 3. 执行前安全检查命令

以下命令需要人工在本地 MySQL 客户端中执行：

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

## 4. SHOW TABLES 结果

待人工执行后填写。

预期核心表为：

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

本阶段不应出现：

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

## 5. 关键 SHOW CREATE TABLE 检查重点

待人工执行后填写具体输出。本阶段重点检查：

### `component`

应能看到：

- `uk_component_no`
- `ck_component_current_status`
- `fk_component_model`
- `idx_component_model_id`
- `idx_component_current_status`
- 没有 `is_retired`
- 没有 `total_flight_hours`

### `installation_record`

应能看到：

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

应能看到：

- `uk_operator_user_no`
- `ck_operator_user_is_active`

### `maintenance_record`

应能看到：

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

应能看到：

- `source_maintenance_id`
- `uk_retirement_component`
- `uk_retirement_source_maintenance`
- `fk_retirement_component`
- `fk_retirement_source_maintenance`
- `fk_retirement_approved_by`
- `idx_retirement_retired_at`

## 6. 计数验收 SQL

人工执行 seed 后，至少运行：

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

阶段 3 seed 的预期记录数：

| 表 | 预期行数 |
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

如果重复执行 seed，因使用固定主键和业务唯一键配合 `ON DUPLICATE KEY UPDATE`，预期仍保持上述行数，不产生重复演示数据。`03_core_seed.sql` 已改用 MySQL 8.0.45 支持的插入行别名 `AS new`，避免继续使用旧式 `VALUES(column_name)` 更新写法；该语法仍需在人工执行阶段由 MySQL 客户端实际验证。

`maintenance_record` 第 7 条记录为 `maintenance_id = 3007`，用于补齐 `component_id = 1001` 的解除待维修前因：疑似故障登记送修，形成 `open` 工单；维修开始前未复现故障，工单被 `cancelled` 且记录取消原因；随后通过 `maintenance_release_record = 4001` 独立记录检查结论并恢复可用。

## 7. 索引验收 SQL

人工执行：

```sql
SHOW INDEX FROM component;
SHOW INDEX FROM installation_record;
SHOW INDEX FROM maintenance_record;
SHOW INDEX FROM flight_log;
```

预期重点索引：

- `idx_component_model_id`
- `idx_component_current_status`
- `idx_installation_component_installed_at`
- `idx_installation_aircraft_position_installed_at`
- `idx_installation_removed_at`
- `idx_maintenance_component_created_at`
- `idx_maintenance_component_status`
- `idx_flight_aircraft_takeoff_landing`

## 8. 合法测试清单

`database/04_core_valid_tests.sql` 包含：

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

## 9. 非法测试清单

`database/05_core_invalid_tests.sql` 中以下测试应由当前 DDL 直接拦截：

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

## 10. 阶段 4 留项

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

## 11. AI 生成内容的人工审查与修正

本轮阶段 3 生成内容需要重点人工审查：

- `CHECK` 表达式是否在 MySQL 8.0.45 中可执行；
- `installation_record` 的 active/closed 二选一规则是否符合阶段 1 和阶段 2；
- `maintenance_record` 的 `sent_at`、`started_at`、`completed_at` 时间链是否清晰；
- `maintenance_record.maintenance_type` 的枚举范围是否满足阶段 3 演示需要；
- `retirement_record.source_maintenance_id` 的唯一性是否满足不可修复维修来源追溯；
- `flight_log.mission_no` 采用“可空，非空唯一”是否符合演示数据需要；
- seed 数据中 `component.current_status` 与历史记录是否自洽；
- seed 中 `maintenance_id = 3007` 与 `maintenance_release_record = 4001` 是否形成“取消工单不自动恢复、解除待维修独立发生”的完整故事；
- V13 生命周期追溯是否已避免一对多连接带来的重复行误解；
- 阶段 4 留项是否没有被阶段 3 DDL 伪装实现。

本轮定向修正还需要在审计记录中说明：V08、V09、V12 和 V13 原先容易被理解成“只插入孤立记录”或“一次大连接追溯”，现已改成可解释的业务流程或分段查询；这属于阶段 3 文档和测试脚本的精确化，不代表进入阶段 4 事务实现。

## 12. 当前错误记录

尚未实际执行 MySQL，因此目前没有真实 SQL 执行错误记录。人工执行后，如出现错误，应记录：

- 错误语句；
- MySQL 错误码和错误信息；
- 原因分析；
- 修正方式；
- 是否需要同步修改阶段 2 文档或阶段 3 SQL。
