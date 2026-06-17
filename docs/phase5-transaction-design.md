# 阶段 5：事务设计说明

本文档正文使用中文，数据库表名、字段名、存储过程名和状态枚举采用英文，以便与 SQL 和后续技术报告保持一致。

## 1. 阶段目标

阶段 5 不重新建立一套业务过程，而是在阶段 4 已通过的数据库规则基础上，审查并验证三个典型事务：

- 部件更换事务：`sp_replace_component`；
- 退役处理事务：`sp_retire_component`，增强分支为 `sp_complete_irreparable_and_retire`；
- 维修完成事务：`sp_complete_maintenance`。

选择这三个事务的原因是它们覆盖课程要求中的多表联动、历史记录保留、状态一致性、失败路径无副作用、事务恢复结构和复杂业务约束。阶段 5 没有新增 `sp_phase5_*` 过程，因为现有阶段 4 过程已经具备事务边界，重复创建过程会增加双重事实来源和维护风险。

## 2. 静态审计结论

| 过程 | 事务边界 | 异常处理 | 锁与复验 | 结论 |
|---|---|---|---|---|
| `sp_replace_component` | 有 `START TRANSACTION` 和 `COMMIT` | `NOT FOUND`、`SQLEXCEPTION` 均 `ROLLBACK`，并清理 guard；`SQLEXCEPTION` 使用 `RESIGNAL` | 锁定飞机，按组件 ID 稳定顺序锁定旧/新部件，并复验旧安装、新部件状态、位置、航班时间 | 可作为部件更换事务 |
| `sp_retire_component` | 有 `START TRANSACTION` 和 `COMMIT` | `NOT FOUND`、`SQLEXCEPTION` 均 `ROLLBACK`，并清理 guard；`SQLEXCEPTION` 使用 `RESIGNAL` | 锁定部件，必要时锁定活动维修工单，复验 active installation、active maintenance、生命周期时间 | 可作为普通退役事务 |
| `sp_complete_irreparable_and_retire` | 有 `START TRANSACTION` 和 `COMMIT` | `NOT FOUND`、`SQLEXCEPTION` 均 `ROLLBACK`，并清理 guard；`SQLEXCEPTION` 使用 `RESIGNAL` | 锁定部件和维修工单，复验 `in_progress` 与 `under_maintenance`，使用 irreparable guard | 可作为不可修复维修退役增强分支 |
| `sp_complete_maintenance` | 有 `START TRANSACTION` 和 `COMMIT` | `NOT FOUND`、`SQLEXCEPTION` 均 `ROLLBACK`，并清理 guard；`SQLEXCEPTION` 使用 `RESIGNAL` | 锁定部件和维修工单，复验 `in_progress` 与 `under_maintenance`，根据结果更新部件状态 | 可作为维修完成事务 |

静态审计没有发现必须修改现有业务过程的事务缺陷，因此阶段 5 不修改 `database/10_phase4_procedures.sql`。

## 3. 部件更换事务

业务目标：在同一事务中关闭旧安装、更新旧部件状态、创建新安装、更新新部件状态，保证任一步失败时没有半成品。

涉及表：

- `aircraft`
- `component`
- `installation_record`
- `operator_user`
- `flight_log`
- `retirement_record`

过程名称：`sp_replace_component`

输入参数：旧安装记录 ID、新部件 ID、更换时间、拆卸原因、拆卸责任人、旧部件拆卸后状态、新安装原因、新安装责任人、输出新安装记录 ID。

锁定顺序：

1. 锁定旧安装对应飞机；
2. 按 `component_id` 从小到大锁定旧部件和新部件；
3. 锁定旧 active 安装记录。

成功路径：

1. 检查旧部件和新部件不同；
2. 检查旧部件仍为 `installed`；
3. 检查新部件为 `available`，且未退役；
4. 检查目标飞机位置未被其他 active 安装占用；
5. 检查更换时间晚于旧安装时间，且不早于新部件入库时间；
6. 检查更换时间不落在飞行区间；
7. 关闭旧安装；
8. 更新旧部件状态为 `available` 或 `maintenance_pending`；
9. 插入新安装记录；
10. 更新新部件状态为 `installed`；
11. `COMMIT`。

失败路径与恢复结构：任何校验失败、触发器失败、唯一索引失败或更新行数异常都会进入异常处理器，执行 `ROLLBACK` 并清理 guard 变量。由于当前过程在写入前已完成大部分业务校验，阶段 5 的 TX02 使用“新部件不可用”验证失败路径没有业务副作用、原状态保持不变、不存在半成品；它不是“写入中途失败后真实恢复”的动态证明。事务具备失败恢复结构的依据来自过程定义中的 `SQLEXCEPTION` handler、`ROLLBACK`、`RESIGNAL` 和 guard 清理。

最终不变量：

- 同一部件最多一条 active installation；
- 同一飞机同一位置最多一个 active 部件；
- active installation 的部件状态必须为 `installed`；
- closed installation 必须有完整拆卸字段。

答辩演示建议：展示 TX01 成功前后旧安装关闭和新安装建立成对出现，再展示 TX02 失败后旧安装仍 active、新安装不存在。

## 4. 退役处理事务

业务目标：在同一事务中写入退役历史并更新部件状态，禁止已安装部件或正在维修部件被普通退役流程绕过。

涉及表：

- `component`
- `installation_record`
- `maintenance_record`
- `retirement_record`
- `operator_user`

普通过程名称：`sp_retire_component`

增强分支过程：`sp_complete_irreparable_and_retire`

普通退役成功路径：

1. 锁定部件；
2. 检查审批人有效；
3. 检查部件状态为 `available` 或 `maintenance_pending`；
4. 检查没有 active installation；
5. 检查没有 `in_progress` 工单；
6. 若存在 `open` 工单，要求取消原因并在同一事务中取消；
7. 检查退役时间不早于生命周期已有事件；
8. 插入 `retirement_record`；
9. 更新 `component.current_status='retired'`；
10. `COMMIT`。

不可修复维修退役成功路径：

1. 锁定维修工单和部件；
2. 检查维修工单为 `in_progress`；
3. 检查部件为 `under_maintenance`；
4. 完成维修，`result='irreparable'`；
5. 插入带 `source_maintenance_id` 的退役记录；
6. 更新部件状态为 `retired`；
7. `COMMIT`。

失败路径：已安装部件普通退役会被拒绝，事务失败后不得新增退役记录，部件状态和 active installation 保持原样。

最终不变量：

- `retired` 部件必须有且只有一条退役记录；
- 退役部件不得有 active installation；
- 退役部件不得有 active maintenance；
- 不可修复退役必须关联同部件 completed irreparable 工单。

答辩演示建议：展示 TX03 普通退役成功、TX04 已安装部件退役失败后无业务副作用、TX05 不可修复维修完成并退役同事务提交。

## 5. 维修完成事务

业务目标：在同一事务中完成维修工单并根据维修结果更新部件当前状态。

涉及表：

- `component`
- `maintenance_record`
- `operator_user`

过程名称：`sp_complete_maintenance`

输入参数：维修工单 ID、完成时间、完成人、结果。

锁定顺序：

1. 读取工单基本信息；
2. 锁定部件；
3. 锁定 `in_progress` 工单；
4. 加锁后复验部件状态。

成功路径：

1. 检查结果只能为 `repaired` 或 `needs_rework`；
2. 检查完成人有效；
3. 检查完成时间严格晚于开始时间；
4. 检查工单为 `in_progress`；
5. 检查部件为 `under_maintenance`；
6. 更新工单为 `completed`，写入 `result` 和 `completed_at`；
7. `repaired` 时部件变为 `available`；
8. `needs_rework` 时部件变为 `maintenance_pending`；
9. `COMMIT`。

失败路径与恢复结构：非法结果、完成时间不晚于开始时间、工单状态不匹配、部件状态漂移或操作员无效都会进入异常处理流程。TX08 的失败点位于写入前时间校验，证明失败路径不会产生业务副作用，工单不得出现部分 `result` 或 `completed_at`；事务具备失败恢复结构的依据来自过程定义中的异常处理器和 `ROLLBACK`。

最终不变量：

- `completed` 工单必须有合法 `result` 和正时长；
- `repaired` 后部件为 `available`；
- `needs_rework` 后部件为 `maintenance_pending`；
- `needs_rework` 不自动创建新的 `rework` 工单，后续返修必须由独立业务操作创建。

答辩演示建议：展示 TX06 repaired、TX07 needs_rework 的不同状态结果，再展示 TX08 时间错误导致工单仍为 `in_progress`。

## 6. 对应课程要求

阶段 5 对应课程中“跑通运行、数据库硬核能力、事务失败处理、完整系统设计和技术报告”的要求。阶段 5 重点验证事务的原子性和一致性：成功路径中的多表变化同时提交，失败路径不产生业务副作用，最终状态满足数据库不变量。TX02、TX04、TX08 证明失败路径不会产生业务副作用；结构性失败恢复证据来自过程定义中的异常处理器、`ROLLBACK`、`RESIGNAL` 和 guard 清理。本轮未新增 TX09，因此不声称已经动态证明“写入中途失败后真实回滚恢复”。

事务隔离性主要由阶段 4 的 C01-C04 双连接并发测试提供证据；持久性由 `COMMIT` 后再次查询仍能获得已提交数据的结果体现。阶段 4 与阶段 5 的证据共同构成项目对 ACID 特性的验证。
