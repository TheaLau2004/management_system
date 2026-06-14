# 阶段 3：核心数据库 DDL 说明

本文档正文使用中文，数据库表名、字段名、约束名和状态枚举采用英文，以便与 MySQL 脚本保持一致。

本阶段只实现 9 张核心表、基础约束、基础索引、少量演示数据和 DDL 层可验证的合法/非法测试。不创建 NACA 表、性能表、触发器、存储过程、视图、FastAPI 或 Vue。

## 1. 脚本执行顺序

1. `database/01_create_database.sql`
2. `database/02_core_schema.sql`
3. `database/03_core_seed.sql`
4. `database/04_core_valid_tests.sql`
5. `database/05_core_invalid_tests.sql`

`05_core_invalid_tests.sql` 中的每个编号测试都预期失败。建议逐条执行，或使用能在错误后继续执行的 SQL 客户端模式，不应把整份非法测试脚本报错理解为设计失败。

`database/06_core_cleanup.sql` 只作为阶段 3 固定演示/测试数据的人工清理辅助，默认 `ROLLBACK`，不是正式业务删除接口。

### 1.1 `CREATE TABLE IF NOT EXISTS` 的边界

`database/02_core_schema.sql` 使用 `CREATE TABLE IF NOT EXISTS`，但该写法不会自动升级已有旧表结构：

- 如果同名表已存在，脚本会跳过建表。
- 脚本不会自动补充缺失字段、约束或索引。
- 实际执行前必须先运行 `USE aviation_maintenance;` 和 `SHOW TABLES;`。
- 如果存在旧测试表，必须人工比较 `SHOW CREATE TABLE`。
- 不得直接假设执行脚本后就是最新结构。
- 不得自动 `DROP TABLE`。
- 不得自动 `DROP DATABASE`。
- 需要重建时必须先人工确认没有需要保留的数据。

## 2. 本阶段实现的核心表

| 表名 | 用途 |
|---|---|
| `aircraft` | 保存飞机编号、型号、业务服役状态和建档时间 |
| `component_model` | 保存部件型号、类别、设计寿命和维修间隔 |
| `component` | 保存具体部件实例、批次、入库时间和当前业务状态 |
| `operator_user` | 保存安装、拆卸、维修、解除待维修和退役审批责任人 |
| `installation_record` | 保存部件安装和拆卸历史，使用时间区间表达 active/closed |
| `maintenance_record` | 保存维修工单、送修时间、开始/完成时间、状态、结果和责任人 |
| `maintenance_release_record` | 保存 `maintenance_pending` 恢复为 `available` 的独立检查/解除记录 |
| `flight_log` | 保存飞机飞行任务和起降时间 |
| `retirement_record` | 保存退役事实，并可通过 `source_maintenance_id` 追溯不可修复维修来源 |

`maintenance_release_record` 纳入阶段 3 的原因：阶段 1 和阶段 2 已确认，取消 `open` 工单不能自动恢复 `available`；`maintenance_pending → available` 必须通过独立业务操作，记录时间、责任人、解除原因和检查结论。

## 3. 主键、业务唯一键和外键

### 3.1 主键

| 表名 | 主键 |
|---|---|
| `aircraft` | `aircraft_id` |
| `component_model` | `model_id` |
| `operator_user` | `operator_id` |
| `component` | `component_id` |
| `installation_record` | `installation_id` |
| `maintenance_record` | `maintenance_id` |
| `maintenance_release_record` | `release_id` |
| `flight_log` | `flight_id` |
| `retirement_record` | `retirement_id` |

主键统一使用 `BIGINT UNSIGNED`，便于后续演示数据和性能数据扩展时保持类型一致。

### 3.2 业务唯一键

| 表名 | 唯一键 | 约束名 | 作用 |
|---|---|---|---|
| `aircraft` | `aircraft_no` | `uk_aircraft_no` | 防止重复飞机编号 |
| `component_model` | `model_code` | `uk_component_model_code` | 防止重复型号编码 |
| `operator_user` | `operator_no` | `uk_operator_user_no` | 防止重复人员编号 |
| `component` | `component_no` | `uk_component_no` | 防止重复部件编号 |
| `flight_log` | `mission_no` | `uk_flight_log_mission_no` | 任务编号非空时唯一 |
| `retirement_record` | `component_id` | `uk_retirement_component` | 一个部件最多一条退役记录 |
| `retirement_record` | `source_maintenance_id` | `uk_retirement_source_maintenance` | 一张不可修复维修工单最多触发一条退役记录 |

`flight_log.mission_no` 采用方案 B：字段可空，非空时唯一。MySQL 普通唯一约束允许多个 `NULL`，因此可以支持无任务编号的补录飞行，同时保证已填写任务编号不重复。

### 3.3 外键和删除策略

所有核心外键均使用：

```text
ON DELETE RESTRICT
ON UPDATE RESTRICT
```

理由：

- 不使用 `ON DELETE CASCADE` 删除生命周期历史。
- `component_model` 被部件引用后不得随意删除。
- `component` 被安装、维修、解除待维修、退役记录引用后不得随意删除。
- `aircraft` 被安装或飞行记录引用后不得随意删除。
- `operator_user` 被责任记录引用后不得随意删除。
- `source_maintenance_id` 不使用级联删除，避免删除维修工单时破坏退役来源链路。

| 子表 | 外键 | 父表 | 约束名 |
|---|---|---|---|
| `component` | `model_id` | `component_model.model_id` | `fk_component_model` |
| `installation_record` | `component_id` | `component.component_id` | `fk_installation_component` |
| `installation_record` | `aircraft_id` | `aircraft.aircraft_id` | `fk_installation_aircraft` |
| `installation_record` | `installed_by` | `operator_user.operator_id` | `fk_installation_installed_by` |
| `installation_record` | `removed_by` | `operator_user.operator_id` | `fk_installation_removed_by` |
| `maintenance_record` | `component_id` | `component.component_id` | `fk_maintenance_component` |
| `maintenance_record` | `responsible_by` | `operator_user.operator_id` | `fk_maintenance_responsible_by` |
| `maintenance_release_record` | `component_id` | `component.component_id` | `fk_release_component` |
| `maintenance_release_record` | `released_by` | `operator_user.operator_id` | `fk_release_released_by` |
| `flight_log` | `aircraft_id` | `aircraft.aircraft_id` | `fk_flight_aircraft` |
| `retirement_record` | `component_id` | `component.component_id` | `fk_retirement_component` |
| `retirement_record` | `source_maintenance_id` | `maintenance_record.maintenance_id` | `fk_retirement_source_maintenance` |
| `retirement_record` | `approved_by` | `operator_user.operator_id` | `fk_retirement_approved_by` |

## 4. CHECK 约束

MySQL 8.0.45 会实际检查 `CHECK` 约束。本阶段使用 `CHECK` 实现行内可以判断的规则，不用它伪装跨表规则。

`maintenance_record.maintenance_type` 在阶段 3 冻结为课程演示最小集合：`scheduled`、`corrective`、`inspection`、`overhaul`、`rework`。后续如需新增维修类型，应通过受控数据库迁移修改 `ck_maintenance_type`，不能随意插入任意字符串。

| 约束名 | 所在表 | 保证内容 |
|---|---|---|
| `ck_aircraft_service_status` | `aircraft` | `service_status` 只允许 `in_service`、`grounded`、`retired` |
| `ck_component_model_category` | `component_model` | `category` 只允许 `aerodynamic`、`structural`、`mechanical`、`avionics`、`hydraulic` |
| `ck_component_model_design_life` | `component_model` | `design_life_hours` 为空或大于 0 |
| `ck_component_model_maintenance_interval` | `component_model` | `maintenance_interval_hours` 为空或大于 0 |
| `ck_operator_user_is_active` | `operator_user` | `is_active` 只允许 0 或 1，避免 MySQL `BOOLEAN` 别名写入其他整数 |
| `ck_component_current_status` | `component` | `current_status` 只允许五个冻结部件状态 |
| `ck_component_manufacture_before_inbound` | `component` | 如果有生产日期，则生产日期不晚于入库日期 |
| `ck_installation_active_or_closed` | `installation_record` | active 记录三个拆卸字段均为空；closed 记录三个拆卸字段完整且 `removed_at > installed_at` |
| `ck_maintenance_status` | `maintenance_record` | 工单状态只允许 `open`、`in_progress`、`completed`、`cancelled` |
| `ck_maintenance_type` | `maintenance_record` | 维修类型只允许阶段 3 最小演示集合 |
| `ck_maintenance_result` | `maintenance_record` | 维修结果为空或为 `repaired`、`needs_rework`、`irreparable` |
| `ck_maintenance_status_fields` | `maintenance_record` | 工单状态与 `started_at`、`completed_at`、`result`、`cancel_reason` 的组合合法 |
| `ck_maintenance_time_order` | `maintenance_record` | `created_at <= sent_at`；若已开始则 `sent_at <= started_at`；若已完成则 `started_at < completed_at` |
| `ck_flight_log_time_order` | `flight_log` | `landing_time > takeoff_time` |

## 5. 基础索引

| 索引名 | 表 | 字段 | 服务目的 |
|---|---|---|---|
| `idx_component_model_id` | `component` | `model_id` | 外键检查、型号到实例查询 |
| `idx_component_current_status` | `component` | `current_status` | 当前业务状态查询 |
| `idx_installation_component_installed_at` | `installation_record` | `component_id, installed_at` | 生命周期追溯、安装历史排序 |
| `idx_installation_aircraft_position_installed_at` | `installation_record` | `aircraft_id, position_code, installed_at` | 当前装配清单、飞机位置历史 |
| `idx_installation_removed_at` | `installation_record` | `removed_at` | 当前安装和 closed/active 分类查询 |
| `idx_installation_installed_by` | `installation_record` | `installed_by` | 安装责任人追溯 |
| `idx_installation_removed_by` | `installation_record` | `removed_by` | 拆卸责任人追溯 |
| `idx_maintenance_component_created_at` | `maintenance_record` | `component_id, created_at` | 维修历史追溯 |
| `idx_maintenance_component_status` | `maintenance_record` | `component_id, status` | 活动工单查询、状态检查 |
| `idx_maintenance_responsible_by` | `maintenance_record` | `responsible_by` | 维修责任人追溯 |
| `idx_release_component_released_at` | `maintenance_release_record` | `component_id, released_at` | 解除待维修历史追溯 |
| `idx_release_released_by` | `maintenance_release_record` | `released_by` | 解除责任人追溯 |
| `idx_flight_aircraft_takeoff_landing` | `flight_log` | `aircraft_id, takeoff_time, landing_time` | 飞行统计和安装区间关联 |
| `idx_retirement_retired_at` | `retirement_record` | `retired_at` | 退役时间统计 |
| `idx_retirement_approved_by` | `retirement_record` | `approved_by` | 审批责任人追溯 |

这些索引只作为阶段 3 的基础查询支撑。索引是否真正提升性能，必须留到后续 1万、10万、100万性能实验阶段通过执行计划和耗时验证。

## 6. DDL 已能保证的规则

| 规则 | 实现机制 |
|---|---|
| 飞机编号唯一 | `uk_aircraft_no` |
| 型号编码唯一 | `uk_component_model_code` |
| 部件编号唯一 | `uk_component_no` |
| 人员编号唯一 | `uk_operator_user_no` |
| 维修记录必须关联真实部件 | `fk_maintenance_component` |
| 安装记录必须关联真实部件和飞机 | `fk_installation_component`、`fk_installation_aircraft` |
| 飞行记录必须关联真实飞机 | `fk_flight_aircraft` |
| 责任人必须存在 | 各责任人外键 |
| 部件状态枚举合法 | `ck_component_current_status` |
| 安装 active/closed 字段组合合法 | `ck_installation_active_or_closed` |
| closed 安装时间严格晚于安装时间 | `ck_installation_active_or_closed` |
| 维修状态和维修结果枚举合法 | `ck_maintenance_status`、`ck_maintenance_result` |
| 维修类型属于最小演示集合 | `ck_maintenance_type` |
| 维修状态与时间/结果/取消原因组合合法 | `ck_maintenance_status_fields` |
| 维修时间链合法 | `ck_maintenance_time_order` |
| 飞行时间合法 | `ck_flight_log_time_order` |
| 一个部件最多一条退役记录 | `uk_retirement_component` |
| 一张维修工单最多触发一条退役记录 | `uk_retirement_source_maintenance` |
| 人员启用字段只能为布尔值 | `ck_operator_user_is_active` |

## 7. 必须留到阶段 4 的规则

以下规则需要触发器、存储过程、事务或受控业务 SQL，不能由阶段 3 普通 DDL 完整表达。本阶段不假装普通唯一约束已经解决时间区间重叠。

| 规则 | 留到阶段 4 的原因 |
|---|---|
| 同一部件最多一条当前有效安装 | MySQL 不支持 PostgreSQL 式部分唯一索引；需要事务检查或触发器 |
| 同一飞机同一位置最多一条当前有效安装 | 需要条件唯一或事务检查 |
| 同一部件历史安装区间不得重叠 | 需要跨行区间重叠检查 |
| 同一飞机同一位置历史安装区间不得重叠 | 需要跨行区间重叠检查 |
| `installed_at >= component.inbound_at` | 跨表规则 |
| 已退役部件禁止安装 | 跨表状态和退役记录检查 |
| 安装事务同步更新 `component.current_status` | 多表事务规则 |
| 并发安装锁定 | 需要事务隔离和锁顺序设计 |
| 同一部件最多一张活动维修工单 | 需要条件唯一、触发器或事务检查 |
| 只有 `maintenance_pending` 可以创建 `open` 工单 | 跨表状态检查 |
| 维修开始后更新部件为 `under_maintenance` | 多表事务规则 |
| `repaired`、`needs_rework`、`irreparable` 对部件状态的影响 | 多表事务规则 |
| 不可修复维修与退役同事务 | 多表事务规则 |
| `source_maintenance_id` 所属部件必须与退役部件一致 | 跨表规则 |
| `source_maintenance_id` 必须引用 `completed + irreparable` 工单 | 跨表规则 |
| 退役后禁止安装和创建维修工单 | 跨表规则 |
| 退役不得遗留活动维修工单 | 跨表规则 |
| 退役时间不得早于完整生命周期事件 | 跨多表时间线规则 |
| 状态字段与历史记录一致性检查 | 跨表规则 |
| 飞行期间拆卸或更换部件 | 飞行区间与安装区间跨表检查 |

## 8. 静态审查结论

阶段 3 SQL 静态审查结论：

- 所有表使用 `ENGINE=InnoDB`。
- 表字符集统一为 `utf8mb4`，排序规则为 `utf8mb4_0900_ai_ci`。
- 主键类型统一为 `BIGINT UNSIGNED`。
- 外键列和目标列类型一致。
- 建表顺序避免循环依赖：基础表先建，历史表后建，退役表最后建。
- 未使用 `ON DELETE CASCADE` 删除核心历史。
- 约束和索引均使用清晰名称。
- `CHECK` 表达式采用 MySQL 8.0.45 支持的行级表达式。
- 未使用 PostgreSQL 部分唯一索引语法。
- 未使用 MySQL 不支持的 `WHERE` 条件索引。
- 未用普通唯一索引伪装解决历史区间重叠。
- 未创建触发器、存储过程或视图。
- seed 数据设计为少量、固定、可解释的合法演示数据，不是性能数据。
- `database/02_core_schema.sql` 仍只包含 9 张核心表。
- 未创建 NACA 表或性能表，未引用 `aviation_maintenance_perf`。
- `database/03_core_seed.sql` 使用 MySQL 8.0.45 支持的插入行别名 `AS new`，避免继续使用旧式 `VALUES(column_name)` 更新写法。

## 9. seed 数据说明

阶段 3 seed 数据为固定演示数据，不是生产数据，也不是性能数据。预计记录数：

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

`maintenance_record` 中新增 `maintenance_id = 3007`，用于补齐 `component_id = 1001` 的解除待维修前因：疑似故障登记送修，维修开始前未复现故障，`open` 工单取消，然后由 `maintenance_release_record = 4001` 独立记录检查确认恢复可用。

`03_core_seed.sql` 只用于固定演示环境初始化，不应在已有正式业务数据的环境中反复执行，因为幂等更新会覆盖同一固定业务编号的演示值。
