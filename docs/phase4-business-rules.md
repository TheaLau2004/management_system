# 阶段 4：数据库业务规则与事务设计

本文档正文使用中文，数据库表名、字段名、存储过程名、触发器名和状态枚举采用英文，以便与 SQL 脚本保持一致。

## 1. 阶段边界

阶段 4 在阶段 3 核心表结构之上补充数据库业务规则、受控事务入口、安全模型、测试夹具和验收材料。本轮只修改脚本与文档，不连接 MySQL，不修改 `aviation_maintenance`、`aviation_maintenance_perf` 或任何账号权限，不开发 FastAPI 或 Vue。

阶段 4 Step A 文件结构如下：

| 文件 | 作用 | 本轮是否执行 |
|---|---|---:|
| `database/07_phase4_precheck.sql` | 只读预检查；发现同名对象时停止人工确认 | 否 |
| `database/08_phase4_schema_extensions.sql` | 生成列、唯一索引和辅助索引 | 否 |
| `database/09_phase4_triggers.sql` | 数据库层硬规则触发器 | 否 |
| `database/10_phase4_procedures.sql` | `SQL SECURITY DEFINER` 业务事务入口 | 否 |
| `database/11_phase4_security.sql` | 受限账号和只读账号授权模板 | 否 |
| `database/12_phase4_test_fixture.sql` | 独立测试库固定 `P4TEST` 数据夹具 | 否 |
| `database/13_phase4_valid_tests.sql` | 合法业务流程测试 | 否 |
| `database/14_phase4_invalid_tests.sql` | 权限、过程入口、直接 DML 非法测试 | 否 |
| `database/14_phase4_invalid_test_plan.md` | 非法测试分组隔离、组件池和记录口径 | 否 |
| `database/15_phase4_concurrency_tests.md` | 双连接并发测试步骤 | 否 |
| `database/16_phase4_verification.sql` | 阶段 4 最终结构与一致性验收查询 | 否 |
| `database/phase4_test/00_create_stage4_test_database.sql` | 测试库专用破坏性重建脚本，只处理 `aviation_maintenance_stage4_test` | 否 |
| `database/phase4_test/01_stage3_schema_for_stage4_test.sql` | 阶段 3 九表结构的测试库副本 | 否 |
| `database/phase4_test/02_stage3_seed_for_stage4_test.sql` | 阶段 3 seed 的测试库副本 | 否 |
| `database/phase4_test/README.md` | 测试库重建顺序和安全边界 | 否 |

## 2. 实现策略

阶段 4 采用“权限模型 + 存储过程事务 + 唯一索引 + 触发器 + 验收查询”的组合方案。

- `aviation_app` 不具备核心表直接写权限，只能调用授权业务过程。
- 存储过程负责安装、拆卸、更换、维修、解除待维修、退役等多表事务。
- 生成列唯一索引实现当前安装唯一和活动维修工单唯一。
- 触发器拦截绕过过程的关键非法 DML，并保护核心历史不可篡改。
- `database/16_phase4_verification.sql` 用于暴露状态漂移和历史冲突。

会话变量只用于存储过程和触发器内部协同，不是安全边界。真正的业务安全边界是最小权限账号与 `SQL SECURITY DEFINER` 过程。

MySQL 不支持真正的嵌套事务。阶段 4 的业务过程内部自行 `START TRANSACTION` 和 `COMMIT`，FastAPI 后续不应在外部开启一个大事务后连续调用多个此类过程，并期待它们像嵌套事务一样整体回滚。一个完整业务动作应对应一个存储过程；如果后续需要组合业务动作，应新增数据库过程，而不是在应用层拼接多个带 `COMMIT` 的过程。

阶段 4 的 DDL 会触发 MySQL 隐式提交。Step B 执行时应逐个执行 `08_phase4_schema_extensions.sql`、`09_phase4_triggers.sql` 和 `10_phase4_procedures.sql`。每个对象脚本执行完成后，应运行 `database/16_phase4_verification.sql` 中对应的结构、触发器或过程检查。任一对象脚本中途失败时应立即停止，记录已经创建的对象和错误信息，不盲目重跑。测试库优先整体重建；正式库不得自动删除对象来“修复”失败迁移。

`database/11_phase4_security.sql` 是权限账号人工授权模板，不作为普通批处理脚本自动执行。它应在 `08_phase4_schema_extensions.sql`、`09_phase4_triggers.sql`、`10_phase4_procedures.sql` 和 `12_phase4_test_fixture.sql` 均完成后，并且即将开始权限测试 Group A 时，由人工按账号存在/不存在两条分支处理。处理该模板时不得写入真实密码，不得处理正式库账号，不得把该文件描述成普通自动迁移脚本。

## 3. 当前安装唯一

`installation_record` 增加：

- `active_component_id`
- `active_aircraft_id`
- `active_position_code`

当 `removed_at IS NULL` 时，这些生成列参与唯一索引；安装关闭后生成列为 `NULL`，历史记录不再参与当前唯一约束。

效果：

- 同一部件最多一条当前安装记录。
- 同一飞机同一位置最多一个当前部件。
- 历史安装区间仍通过触发器和验收查询检查是否重叠。

## 4. 安装与拆卸规则

安装要求：

- 部件必须为 `available`。
- 部件不得已经退役。
- `install_reason` 必须非空。
- `installed_at` 不得早于 `component.inbound_at`。
- `installed_at` 不得落入已有飞行区间 `[takeoff_time, landing_time)`。
- 新安装区间不得与同一部件历史区间重叠。
- 新安装区间不得与同一飞机同一位置历史区间重叠。

拆卸要求：

- 只能关闭 `removed_at IS NULL` 的 active 安装记录。
- `component_id`、`aircraft_id`、`position_code`、`installed_at`、`installed_by`、`install_reason` 为安装身份字段，active 和 closed 记录均不可修改。
- 关闭安装记录时，`removed_at`、`removed_by`、`remove_reason` 必须同时完整记录。
- `removed_at > installed_at`，不允许零时长安装。
- `removed_at` 不得落入已有飞行区间 `[takeoff_time, landing_time)`。
- closed 安装记录完全不可变，不得清空拆卸字段，也不得重新变回 active。

## 5. 飞行与安装区间

`flight_log` 不直接保存 `component_id`。部件飞行统计必须通过飞机相同和时间区间覆盖来判断。

阶段 4 增加双向规则：

- 已有飞行记录时，后续安装和拆卸时间不得落入飞行区间。
- 已有安装历史时，后续插入航班若与安装区间相交，则该安装区间必须完整覆盖航班区间。

局部重叠必须拒绝。例如安装区间为 `[08:00, 11:00)`，航班区间为 `[10:00, 12:00)`，虽然有交集，但安装没有覆盖完整航班，因此不允许。

## 6. 活动维修工单唯一

`maintenance_record.active_maintenance_component_id` 在 `status IN ('open', 'in_progress')` 时等于 `component_id`，通过唯一索引保证一个部件最多一张活动维修工单。

`open` 和 `in_progress` 是活动工单；`completed` 和 `cancelled` 是终态。

新建维修记录必须从干净的 `open` 状态开始：

- `status = 'open'`；
- `result IS NULL`；
- `started_at IS NULL`；
- `completed_at IS NULL`；
- `cancel_reason IS NULL`；
- `created_at`、`sent_at`、`maintenance_type`、`fault_description`、`responsible_by` 必须有效。

即使阶段 3 已有 `CHECK` 约束，阶段 4 触发器仍显式拒绝直接插入 `in_progress`、`completed` 或 `cancelled` 工单，防止绕过“从 open 开始”的业务流程。

“新维修工单必须从干净 `open` 状态开始”不能只靠事后查询终态记录证明，因为 `maintenance_record` 不保存完整状态变化轨迹。阶段 4 的证明材料由三部分组成：

- `SHOW CREATE TRIGGER trg_phase4_maintenance_bi_rules`：确认直接插入新维修记录时强制 `status='open'`，且 `result`、`started_at`、`completed_at`、`cancel_reason` 必须为空；
- `SHOW CREATE PROCEDURE sp_create_maintenance_order`：确认正式建单过程只插入干净的 `open` 工单；
- IT57-IT61 的非法测试结果：直接插入 `in_progress`、`completed`、`cancelled`、带 `started_at` 的 `open`、带 `result` 的 `open` 均被拒绝。

## 7. 维修状态机

允许的维修状态转换只有：

- `open -> in_progress`
- `open -> cancelled`
- `in_progress -> completed`

禁止：

- `open -> completed`
- `in_progress -> open`
- `in_progress -> cancelled`
- `completed` 或 `cancelled` 之后再次修改
- 普通直接 DML 篡改 `open` 或 `in_progress` 的业务字段

`sp_complete_maintenance` 只允许结果为：

- `repaired`：部件恢复 `available`
- `needs_rework`：部件回到 `maintenance_pending`

`needs_rework` 不自动创建返修工单。调用方必须另行调用 `sp_create_maintenance_order(..., maintenance_type='rework', ...)` 创建返修工单。若需要说明来源，只能把来源 `maintenance_id` 写入 `fault_description` 文本；本阶段不新增维修表来源字段，也不声称存在维修工单自引用外键。

该规则不能用长期历史数据中的“返修工单创建时间是否等于原工单完成时间”来证明，因为人工独立创建的返修工单也可能碰巧具有相同时间。阶段 4 采用两层证明：

- 合法测试 VT09 在 `sp_complete_maintenance(..., 'needs_rework')` 之后立即查询活动维修工单数，必须为 0；
- 合法测试 VT10 另行调用 `sp_create_maintenance_order(..., 'rework', ...)` 后，活动维修工单数才允许变为 1；
- `SHOW CREATE PROCEDURE sp_complete_maintenance` 人工确认过程体内没有 `INSERT INTO maintenance_record`。

`irreparable` 必须通过 `sp_complete_irreparable_and_retire`，与退役同一事务完成。

## 8. 解除待维修

`sp_release_maintenance_pending` 是独立业务操作，不是取消 `open` 工单的自动副作用。

插入 `maintenance_release_record` 必须满足：

- 部件当前为 `maintenance_pending`。
- 无 active 安装。
- 无 `open` 或 `in_progress` 工单。
- 无退役记录。
- `release_reason` 和 `check_conclusion` 非空。
- `released_at` 不早于入库时间、最近拆卸时间、最近维修完成时间和最近取消工单的 `sent_at`。

取消 `open` 工单后，部件仍保持 `maintenance_pending`，必须再通过 release 操作才能恢复 `available`。

## 9. 退役规则

退役完成后，一个部件不得遗留任何 `open` 或 `in_progress` 工单。

主动退役：

- `available` 可直接退役。
- `maintenance_pending` 且无活动工单，可直接退役。
- `maintenance_pending` 且存在 `open` 工单，`sp_retire_component` 必须在同一事务中取消工单、记录取消原因、写入 `retirement_record` 并更新 `component.current_status='retired'`。
- `maintenance_pending` 且存在 `in_progress` 工单，不能普通主动退役。

不可修复退役：

- `in_progress` 工单必须形成维修结果。
- 只有 `completed + irreparable` 可以通过 `sp_complete_irreparable_and_retire` 同事务退役。
- 不允许先取消 `in_progress` 工单再直接退役。

## 10. 历史保护

以下核心历史不允许普通更新或物理删除：

- `installation_record`
- `maintenance_record`
- `maintenance_release_record`
- `retirement_record`
- `flight_log`

`component.current_status` 是当前业务状态的直接记录；安装、维修、退役等历史表是对应事件与历史的权威记录。当前状态和历史记录必须在同一业务事务中同步维护。一旦冲突，应视为严重一致性错误。

阶段 4 的关键业务过程采用统一并发安全模式：

- 先按固定锁顺序锁定父资源；
- 使用 `SELECT ... FOR UPDATE` 锁定目标记录；
- 加锁后重新验证状态；
- 执行关键 `UPDATE`；
- 用 `ROW_COUNT()` 检查是否正好更新 1 行或预期行数；
- 查不到目标记录时明确报错，不允许静默继续。

## 11. 测试库边界

`database/12_phase4_test_fixture.sql` 只服务于 `aviation_maintenance_stage4_test`。它使用固定 ID `9201-9250` 和 `P4TEST` 编号，并明确属于合成测试数据，不是正式航空运维数据。

正式库不应执行合法、非法、并发测试脚本，也不应为测试清空核心历史。性能库属于后续阶段，本阶段不使用。

Step B 测试阶段必须要求 `database/07_phase4_precheck.sql` 返回：

```text
step_b_test_target_check = TEST_TARGET_OK
```

如果只看到 `target_database_check = ALLOWED_TARGET`，但当前库不是 `aviation_maintenance_stage4_test`，仍必须停止，不得执行 `08-16` 测试脚本。正式库迁移是单独部署动作，需要另行人工确认。

非法测试不得在同一个被污染的测试库中从头到尾顺序执行。应按 `database/14_phase4_invalid_test_plan.md` 将 IT01-IT79 拆为可执行子组，例如 B1-B5、C1-C3、D1-D7、E1-E5、F。每个子组执行前重建测试库、执行夹具，只运行当前子组并记录结果。若前置查询不满足目标状态，应记录 `PRECONDITION_FAILED`，不能把非法 SQL 的失败误记为测试通过。

测试库重建统一使用 `database/phase4_test/`：

1. `00_create_stage4_test_database.sql` 只允许删除并重建 `aviation_maintenance_stage4_test`；
2. `01_stage3_schema_for_stage4_test.sql` 复制阶段 3 已验收九表结构，但目标库为测试库；
3. `02_stage3_seed_for_stage4_test.sql` 复制阶段 3 必要 seed，并提供核心表计数查询。

`01_stage3_schema_for_stage4_test.sql` 应与 `database/02_core_schema.sql` 保持结构一致，允许差异只有注释和目标库名。执行 `02_stage3_seed_for_stage4_test.sql` 时，九张核心表必须为空；任意 `INSERT` 失败后必须停止、`ROLLBACK`、记录错误并重建测试库，不得继续执行 `COMMIT`。

阶段 1-3 原始 SQL 文件保持冻结。`phase4_test` 下的文件是测试库专用副本，不用于正式库 `aviation_maintenance`，也不用于性能库 `aviation_maintenance_perf`。
