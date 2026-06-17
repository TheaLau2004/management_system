# 阶段 4：测试报告模板

本文档正文使用中文，数据库表名、字段名、脚本名、存储过程名和状态枚举采用英文，以便与 SQL 和后续技术报告保持一致。

## 1. 当前状态

当前完成阶段 4 Step A 的第五次执行前精修：SQL 脚本和说明文档已经按非法测试子组隔离、安全账号存在/不存在分支、`verification` C10 表述边界进一步修正。

本轮未连接 MySQL，未执行任何 SQL，未修改数据库、账号、FastAPI 或 Vue。以下结论不得提前写成已通过：

- 阶段 4 迁移已执行；
- 触发器已在 MySQL 中生效；
- 存储过程已在 MySQL 中创建；
- 权限账号已实际创建；
- 合法、非法、并发测试已实际通过。

这些结论必须等待 Step B 人工执行后，根据真实结果填写。

## 2. Step B 复现执行顺序

阶段 4 Step B 应先在独立测试库 `aviation_maintenance_stage4_test` 完整复现。最终顺序如下：

```text
A. 测试库基线重建
   database/phase4_test/00_create_stage4_test_database.sql
   database/phase4_test/01_stage3_schema_for_stage4_test.sql
   database/phase4_test/02_stage3_seed_for_stage4_test.sql

B. 阶段 4 目标库预检查和对象迁移
   database/07_phase4_precheck.sql
   database/08_phase4_schema_extensions.sql
   database/09_phase4_triggers.sql
   database/10_phase4_procedures.sql

C. 测试夹具与合法流程
   database/12_phase4_test_fixture.sql
   database/13_phase4_valid_tests.sql

D. 权限测试账号人工授权
   database/11_phase4_security.sql

E. 权限测试 Group A
   database/14_phase4_invalid_test_plan.md
   database/14_phase4_invalid_tests.sql

F. 其他非法测试子组
   database/14_phase4_invalid_test_plan.md
   database/14_phase4_invalid_tests.sql

G. 并发测试
   database/15_phase4_concurrency_tests.md

H. 最终一致性验收
   database/16_phase4_verification.sql
```

说明：

- `database/phase4_test/00-02` 必须先执行，用于获得干净、可重建的阶段 3 测试库基线。
- `07` 是只读检查，任何同名阶段 4 对象存在时都应停止并人工 `SHOW CREATE` 比对。
- `08` 到 `10` 是结构、触发器和业务过程。
- `12` 只用于 `aviation_maintenance_stage4_test`，使用固定 `P4TEST` 合成夹具数据。
- `13`、`14`、`15` 均只在测试库执行。
- `11_phase4_security.sql` 是权限账号人工授权模板，不是普通自动 SQL。它应在 `08`、`09`、`10` 和 `12_phase4_test_fixture.sql` 完成后、权限测试 Group A 开始前手工执行；真实密码必须手工输入，不得提交。
- `14` 不是顺序批处理脚本；非法测试必须按 `14_phase4_invalid_test_plan.md` 分组重建测试库后执行。
- `16` 可用于测试库验收，也可在正式库迁移后做最终审计。
- `database/phase4_test/` 是测试库重建专用目录，不修改阶段 1-3 原始文件，不用于正式库。

`01_stage3_schema_for_stage4_test.sql` 已按“去除空行和注释、统一 `USE` 语句”的口径与 `database/02_core_schema.sql` 做静态比对，结构无差异。允许差异仅为文件注释和目标库名；阶段 3 基线中的 `ck_operator_user_is_active` 与 `ck_maintenance_type` 在测试库副本中均保留，不删除、不弱化。

执行 `02_stage3_seed_for_stage4_test.sql` 时，不得使用遇错继续模式。九张核心表计数必须全部为 0；如果任何 `INSERT` 失败，应立即停止继续发送语句，不得执行 `COMMIT`，必须在同一连接中执行 `ROLLBACK`，记录失败 SQL 与 MySQL 错误后，从 `00_create_stage4_test_database.sql` 重新开始。

MySQL DDL 会隐式提交。Step B 应逐个脚本执行，每个脚本后立即运行 `16_phase4_verification.sql` 的对应检查。任一脚本中途失败时立即停止，记录已创建对象和错误信息，不盲目重跑。测试库优先整体重建；正式库不得自动删除对象修复。

业务过程内部自行 `START TRANSACTION/COMMIT`。FastAPI 后续不应在外部开启大事务后连续调用多个阶段 4 过程并期待嵌套事务；一个完整业务动作应对应一个存储过程。

## 3. 执行前检查记录

人工执行前记录：

```sql
SELECT VERSION();
SELECT DATABASE();
SHOW DATABASES LIKE 'aviation_maintenance';
SHOW DATABASES LIKE 'aviation_maintenance_perf';
SHOW DATABASES LIKE 'aviation_maintenance_stage4_test';
```

正式库执行前还应记录核心表数量，但不得执行 `database/06_core_cleanup.sql`，不得清空或重建正式库阶段 3 数据。

## 4. 预检查结果记录

执行 `database/07_phase4_precheck.sql` 后填写：

| 检查项 | 期望 | 实际结果 |
|---|---|---|
| MySQL 版本 | 8.0.x | 待填写 |
| 目标库名称 | Step B 测试阶段必须为 `aviation_maintenance_stage4_test` | 待填写 |
| 目标库保护 | `ALLOWED_TARGET` | 待填写 |
| Step B 测试库保护 | `TEST_TARGET_OK` | 待填写 |
| 阶段 3 核心表 | 9 张均存在 | 待填写 |
| 阶段 4 同名生成列 | 新库为 `MISSING` | 待填写 |
| 阶段 4 同名索引 | 新库为 `MISSING` | 待填写 |
| 阶段 4 同名触发器 | 新库为 `MISSING` | 待填写 |
| 阶段 4 同名过程 | 新库为 `MISSING` | 待填写 |
| 当前安装冲突 | 0 行 | 待填写 |
| 活动维修工单冲突 | 0 行 | 待填写 |
| 航班局部重叠 | 0 行 | 待填写 |

## 5. 结构迁移验收记录

执行 `08_phase4_schema_extensions.sql` 后，用 `16_phase4_verification.sql` 第 1 节记录：

| 对象 | 期望结果 | 实际结果 |
|---|---|---|
| `installation_record.active_component_id` | 存在 | 待填写 |
| `installation_record.active_aircraft_id` | 存在 | 待填写 |
| `installation_record.active_position_code` | 存在 | 待填写 |
| `maintenance_record.active_maintenance_component_id` | 存在 | 待填写 |
| `uk_installation_active_component` | 存在 | 待填写 |
| `uk_installation_active_aircraft_position` | 存在 | 待填写 |
| `uk_maintenance_active_component` | 存在 | 待填写 |

## 6. 触发器验收记录

执行 `09_phase4_triggers.sql` 后，记录：

| 类别 | 期望 |
|---|---|
| `component` | 更新状态受控，禁止物理删除 |
| `installation_record` | 插入、关闭、身份字段不可变、删除保护 |
| `maintenance_record` | 活动工单插入条件、状态转换限制、终态不可变、删除保护 |
| `maintenance_release_record` | release 条件、时间检查、更新删除保护 |
| `retirement_record` | 退役条件、不可修复来源检查、更新删除保护 |
| `flight_log` | 插入局部重叠检查、关键字段不可变、删除保护 |

新增触发器 `trg_phase4_flight_bi_rules` 必须存在。

## 7. 存储过程验收记录

执行 `10_phase4_procedures.sql` 后，应确认以下过程存在且为 `SQL SECURITY DEFINER`：

| 过程 | 实际结果 |
|---|---|
| `sp_install_component` | 待填写 |
| `sp_remove_component` | 待填写 |
| `sp_replace_component` | 待填写 |
| `sp_create_maintenance_order` | 待填写 |
| `sp_start_maintenance` | 待填写 |
| `sp_complete_maintenance` | 待填写 |
| `sp_cancel_maintenance` | 待填写 |
| `sp_complete_irreparable_and_retire` | 待填写 |
| `sp_release_maintenance_pending` | 待填写 |
| `sp_retire_component` | 待填写 |

`sp_complete_maintenance` 的签名不再包含返修工单 OUT 参数。`needs_rework` 只把部件置为 `maintenance_pending`，不自动创建 `rework` 工单。

## 8. 安全模型验收记录

`11_phase4_security.sql` 是模板。Step B 需要手工设置账号密码，并记录测试库账号与正式库账号两套结果。执行 `CREATE USER IF NOT EXISTS` 和 `GRANT` 前，必须先检查账号是否已经存在和是否带有旧权限。

| 账号 | 检查内容 | 实际结果 |
|---|---|---|
| `aviation_app_stage4_test` | 账号是否预先存在 | 待填写 |
| `aviation_app_stage4_test` | 不存在时是否跳过旧 `SHOW GRANTS` | 待填写 |
| `aviation_app_stage4_test` | 存在时是否记录原始 `SHOW GRANTS` | 待填写 |
| `aviation_app_stage4_test` | 是否人工确认并重置旧权限 | 待填写 |
| `aviation_app_stage4_test` | 最终 `SHOW GRANTS` | 待填写 |
| `aviation_app_stage4_test` | 测试库可 `SELECT` 必要表 | 待填写 |
| `aviation_app_stage4_test` | 测试库可 `CALL` 授权业务过程 | 待填写 |
| `aviation_app_stage4_test` | 测试库直接写核心表失败 | 待填写 |
| `aviation_app_stage4_test` | 测试库不能调用内部辅助过程 | 待填写 |
| `aviation_app_stage4_test` | 不含核心表直接写或结构权限 | 待填写 |
| `aviation_readonly_stage4_test` | 账号是否预先存在 | 待填写 |
| `aviation_readonly_stage4_test` | 不存在时是否跳过旧 `SHOW GRANTS` | 待填写 |
| `aviation_readonly_stage4_test` | 存在时是否记录原始 `SHOW GRANTS` | 待填写 |
| `aviation_readonly_stage4_test` | 是否人工确认并重置旧权限 | 待填写 |
| `aviation_readonly_stage4_test` | 最终 `SHOW GRANTS` | 待填写 |
| `aviation_readonly_stage4_test` | 测试库可 `SELECT` 必要表 | 待填写 |
| `aviation_readonly_stage4_test` | 测试库不能调用写业务过程 | 待填写 |
| `aviation_readonly_stage4_test` | 测试库不能直接写核心表 | 待填写 |
| `aviation_readonly_stage4_test` | 不含写过程 `EXECUTE` 或直接写权限 | 待填写 |
| `aviation_app` | 正式库账号授权，仅测试库通过后人工验收 | 待填写 |
| `aviation_readonly` | 正式库只读账号授权，仅测试库通过后人工验收 | 待填写 |

报告可记录 `SHOW GRANTS` 和 `SHOW CREATE PROCEDURE` 的关键信息，但不得记录真实密码。

账号存在时才允许执行旧 `SHOW GRANTS`；账号不存在时必须跳过旧 `SHOW GRANTS` 和 `REVOKE`。`REVOKE ALL PRIVILEGES, GRANT OPTION` 只允许在“账号存在、来源已确认、人工批准重置”三个条件同时满足时执行。

## 9. 测试夹具记录

执行 `12_phase4_test_fixture.sql` 后记录：

| 检查项 | 期望 |
|---|---|
| `P4TEST` 飞机 | 2 架 |
| `P4TEST` 型号 | 1 个 |
| `P4TEST` 部件 | 50 个，`component_id=9201-9250` |
| active 操作员 | 2 个 |
| inactive 操作员 | 1 个，`operator_id=9203` |
| 可用部件 | 至少 5 个 |
| 待维修部件 | 1 个，`component_id=9206` |
| 航班记录 | 至少 1 条，用于边界测试 |

该夹具是合成测试数据，不是正式业务数据，也不是 NACA 原始数据。

## 10. 合法业务流程测试记录

`13_phase4_valid_tests.sql` 应在测试库执行。

| 测试项 | 期望 |
|---|---|
| VT01 安装 | 成功创建 active 安装 |
| VT02 拆卸 | 拆卸字段完整，状态进入 `maintenance_pending` |
| VT03 解除待维修 | 部件恢复 `available` |
| VT04 重新安装 | 历史闭合后允许新安装 |
| VT05 更换 | 旧安装关闭，新安装创建 |
| VT06 创建维修工单 | 创建 `open` 工单 |
| VT07 开始维修 | 工单 `in_progress`，部件 `under_maintenance` |
| VT08 repaired | 工单完成，部件 `available` |
| VT09 needs_rework | 部件 `maintenance_pending`，活动维修工单数为 0 |
| VT10 独立 rework | 单独创建一张 `rework` open 工单 |
| VT11 cancel rework | 活动工单数为 0，部件仍 `maintenance_pending` |
| VT12 release | 独立解除后部件 `available` |
| VT13 irreparable retire | 不可修复维修与退役同事务 |
| VT14 normal retire | `available` 部件主动退役 |
| VT15 open order retire | 同事务取消 `open` 工单并退役 |
| VT16 rollback | 故意失败后无半成品 |
| VT17 drift check | 状态漂移为 0 |

## 11. 非法操作测试记录

`14_phase4_invalid_tests.sql` 包含 79 条非法测试，必须逐条执行并记录预期失败。该脚本是测试清单，不是从头到尾顺序执行的批处理脚本；必须按 `14_phase4_invalid_test_plan.md` 分组隔离。

| 类别 | 范围 | 预期拦截层 |
|---|---|---|
| 权限绕过 | IT01 到 IT10 | 权限模型 |
| 过程入口规则 | IT11 到 IT47 | 存储过程、唯一索引、触发器 |
| 直接数据库规则 | IT48 到 IT79 | 触发器、外键、检查约束 |

每条记录至少包含：测试账号、SQL 类型、预期拦截层、错误信息、是否回滚、残留检查。

涉及 `installation_id`、`maintenance_id`、`release_id`、`retirement_id` 的测试不得猜测自增值；必须由当前测试准备块的 OUT 参数或固定业务字段查询获得。

每个子组标准流程是：执行 `database/phase4_test/00_create_stage4_test_database.sql` 重建 `aviation_maintenance_stage4_test`，执行 `01_stage3_schema_for_stage4_test.sql` 和 `02_stage3_seed_for_stage4_test.sql` 建立阶段 3 基线，执行阶段 4 的 `08`、`09`、`10`，执行 `12_phase4_test_fixture.sql`。若当前子组涉及权限测试，再人工执行 `11_phase4_security.sql` 的测试账号授权分支，然后只执行当前子组并记录结果，最后丢弃或重建测试库。不得通过禁用触发器或删除核心历史来清理非法测试污染。

重点子组边界：

- B2：IT18-IT21，分别使用 `9221`、`9222`、`9223`、`9224`；
- C1/C2：IT27=`9231`，IT29=`9232`，IT30=`9233`，IT32=`9234`，IT33=`9235`；
- E1：IT51=`9241`，IT52=`9242`，IT53=`9243`，IT54=`9244`；
- E3：IT62=`9237`，IT63=`9238`，IT64=`9239`，IT65=`9240`；
- E4/E5：IT66、IT67 必须独立重建后复用组件；
- D5：IT73 必须独立重建，并用 `9239` 构造 active 维修工单。

权限测试 IT01-IT10 不能依赖 DBA 连接中的 `@session_variable`。目标账号必须先执行 `SELECT` 前置查询确认目标行，再尝试非法 SQL；若前置条件不满足，记录为 `PRECONDITION_FAILED`。

## 12. 并发测试记录

`15_phase4_concurrency_tests.md` 使用两个连接手工执行，不使用跨连接 `@variables`。

| 场景 | 目标 | 实际结果 |
|---|---|---|
| C01 | 同一部件不能同时安装两次 | 待填写 |
| C02 | 同一飞机同一位置不能同时占用 | 待填写 |
| C03 | 同一部件不能同时创建两张活动维修工单 | 待填写 |
| C04 | 安装与退役竞争后只有一个合法结果 | 待填写 |
| B01 | 飞行半开区间边界正确 | 待填写 |

C01 到 C04 的主证明方式是：连接 A 在未提交事务中写入冲突事实，连接 B 调用正式业务过程并等待，连接 A `COMMIT` 后连接 B 醒来并失败。仅观察锁等待后 `ROLLBACK` 不能作为并发一致性证明。

每个并发场景开始前和正常结束后都要清空：

```sql
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;
```

若发生异常，必须 `ROLLBACK`、清空两个变量、关闭连接，并重建测试库或重新执行一致性检查，不能带着 guard 残留进入下一个场景。

## 13. 最终验收查询记录

执行 `16_phase4_verification.sql` 后记录：

| 审计类别 | 期望 |
|---|---|
| 当前安装唯一 | 异常数 0 |
| 飞机位置当前唯一 | 异常数 0 |
| 安装状态漂移 | 异常数 0 |
| 安装历史区间重叠 | 异常数 0 |
| 活动维修唯一 | 异常数 0 |
| open 工单携带终态字段 | 异常数 0 |
| 新工单初始状态检查 | 人工确认触发器、过程，并记录 IT57-IT61 |
| `needs_rework` 不自动建单 | VT09 即时断言活动工单数为 0，VT10 独立建单后才为 1 |
| `sp_complete_maintenance` 结构检查 | `SHOW CREATE PROCEDURE` 确认无 `INSERT INTO maintenance_record` |
| C10 终态字段一致性 | 只证明当前终态字段组合一致，不证明最初从 `open` 创建 |
| release 时间早于历史事件 | 异常数 0 |
| 退役后活动工单 | 异常数 0 |
| 航班局部重叠 | 异常数 0 |
| 并发测试 active installation 数量 | 无重复 |
| 并发测试 active maintenance 数量 | 无重复 |

`maintenance_pending` 且无活动工单是人工复核项，不一定是错误。

## 14. AI 审计记录草稿

- 本轮修正 `sp_complete_maintenance` 自动创建返修工单的问题，恢复为“完成原工单后由调用方独立创建 rework 工单”。
- 本轮补充独立 `P4TEST` 测试夹具，避免合法和非法测试依赖阶段 3 seed 的动态状态。
- 本轮将 precheck 的过程检查从模糊前缀改为显式过程清单，避免漏检业务过程。
- 本轮补强安装身份字段不可变、维修状态跃迁、release 时间、退役后活动工单和航班局部重叠规则。
- 本轮重写并发测试，避免错误地假设存储过程返回后仍持有事务锁，也避免跨连接共享 `@variables`。
- 本轮修正非法测试中猜测自增主键的问题，改为 OUT 参数或业务字段查询。
- 本轮补强过程锁后复验、`ROW_COUNT()` 检查和 `NOT FOUND` 显式失败。
- 本轮拆分测试库账号与正式库账号，避免用正式库账号承担测试库验收。
- 本轮将非法测试改为分组隔离执行，不再假设 IT01-IT79 可以在同一测试库顺序运行。
- 本轮修正权限测试跨连接变量问题，IT03 改为目标账号子查询定位安装记录，IT05 改为固定 `fault_description` 定位维修工单。
- 本轮补充旧账号授权检查，避免已有账号保留历史写权限导致权限测试假阳性。
- 本轮移除 `needs_rework` 的历史时间相等模式查询，改用 VT09/VT10 即时断言和过程定义检查。
- 本轮补充并发测试 guard 清理与异常恢复步骤。
- 本轮补充 Step B 严格目标库检查，测试阶段必须为 `aviation_maintenance_stage4_test`。
- 本轮将非法测试隔离计划真实落实到 `14_phase4_invalid_tests.sql`：污染性准备数据改用专用组件或独立子组。
- 本轮明确安全账号存在/不存在两条分支，避免账号不存在时误执行旧 `SHOW GRANTS`。
- 本轮修正 verification C10：它只审计终态字段一致性，不再声称能证明维修记录初始状态。
- 本轮修正 Step B 复现顺序：先执行 `phase4_test/00-02` 建立阶段 3 测试库基线，再执行 `07-10`、`12`、测试和验收；`11_phase4_security.sql` 仅作为权限测试前的人工授权模板。
- 本轮补充 seed 失败停止规则：任一 `INSERT` 失败后不得继续 `COMMIT`，必须 `ROLLBACK`、记录错误并重建测试库。

## 15. 当前风险

- 本轮未连接 MySQL，SQL 语法和运行行为仍需 Step B 验证。
- `12_phase4_test_fixture.sql` 只能在可重建的独立测试库中执行，不能用于正式库。
- `database/phase4_test/00_create_stage4_test_database.sql` 是破坏性测试库重建脚本，只能人工确认后用于 `aviation_maintenance_stage4_test`。
- `11_phase4_security.sql` 执行前必须人工替换占位密码，真实密码不得进入仓库。
- 并发测试需要两个独立连接人工执行，单个 SQL 文件不能自动证明全部并发行为。
