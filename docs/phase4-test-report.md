# 阶段 4：测试报告

本文档正文使用中文，数据库表名、字段名、脚本名、存储过程名和状态枚举采用英文，以便与 SQL 和后续技术报告保持一致。

## 1. 当前状态

阶段 4 Step B 已在独立测试库 `aviation_maintenance_stage4_test` 中完成对象迁移、权限测试、合法流程、非法测试、飞行边界测试、人工双连接并发测试和最终干净一致性验收。已确认：

- 阶段 4 结构扩展、触发器和存储过程已在测试库执行；
- `aviation_app_stage4_test` 与 `aviation_readonly_stage4_test` 两个测试账号已由用户人工创建，并已按最小权限授权测试库；
- Group A 权限测试、Group B-F 非法测试、VT01-VT17 合法流程、B01 飞行边界测试、C01-C04 人工双连接并发测试均已实际执行；
- 所有已执行目标测试均为预期失败或预期成功，未出现 `PRECONDITION_FAILED`、`UNEXPECTED_SUCCESS` 或 `UNEXPECTED_ERROR`；
- `database/16_phase4_verification.sql` 已在最终干净测试库状态下执行，自动异常计数均为 0。

C01-C04 双连接并发测试由人工在两个独立 MySQL 会话中完成，结果均为 `PASS`。报告只记录用户提供的真实观察结论，不伪造未保存的连接 ID、COMMIT 时间或完整错误原文。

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

第 3-13 节保留为 Step B 复现模板/检查清单，供后续人工复现时逐项核对；表格中的“参见第16节真实执行记录”表示本轮实测结果不在模板中重复抄写，最终事实来源以第 16 节为准。

## 3. 执行前检查记录（复现模板/检查清单）

人工执行前记录：

```sql
SELECT VERSION();
SELECT DATABASE();
SHOW DATABASES LIKE 'aviation_maintenance';
SHOW DATABASES LIKE 'aviation_maintenance_perf';
SHOW DATABASES LIKE 'aviation_maintenance_stage4_test';
```

正式库执行前还应记录核心表数量，但不得执行 `database/06_core_cleanup.sql`，不得清空或重建正式库阶段 3 数据。

## 4. 预检查结果记录（复现模板/检查清单）

执行 `database/07_phase4_precheck.sql` 后填写：

| 检查项 | 期望 | 实际结果 |
|---|---|---|
| MySQL 版本 | 8.0.x | 参见第16节真实执行记录 |
| 目标库名称 | Step B 测试阶段必须为 `aviation_maintenance_stage4_test` | 参见第16节真实执行记录 |
| 目标库保护 | `ALLOWED_TARGET` | 参见第16节真实执行记录 |
| Step B 测试库保护 | `TEST_TARGET_OK` | 参见第16节真实执行记录 |
| 阶段 3 核心表 | 9 张均存在 | 参见第16节真实执行记录 |
| 阶段 4 同名生成列 | 新库为 `MISSING` | 参见第16节真实执行记录 |
| 阶段 4 同名索引 | 新库为 `MISSING` | 参见第16节真实执行记录 |
| 阶段 4 同名触发器 | 新库为 `MISSING` | 参见第16节真实执行记录 |
| 阶段 4 同名过程 | 新库为 `MISSING` | 参见第16节真实执行记录 |
| 当前安装冲突 | 0 行 | 参见第16节真实执行记录 |
| 活动维修工单冲突 | 0 行 | 参见第16节真实执行记录 |
| 航班局部重叠 | 0 行 | 参见第16节真实执行记录 |

## 5. 结构迁移验收记录（复现模板/检查清单）

执行 `08_phase4_schema_extensions.sql` 后，用 `16_phase4_verification.sql` 第 1 节记录：

| 对象 | 期望结果 | 实际结果 |
|---|---|---|
| `installation_record.active_component_id` | 存在 | 参见第16节真实执行记录 |
| `installation_record.active_aircraft_id` | 存在 | 参见第16节真实执行记录 |
| `installation_record.active_position_code` | 存在 | 参见第16节真实执行记录 |
| `maintenance_record.active_maintenance_component_id` | 存在 | 参见第16节真实执行记录 |
| `uk_installation_active_component` | 存在 | 参见第16节真实执行记录 |
| `uk_installation_active_aircraft_position` | 存在 | 参见第16节真实执行记录 |
| `uk_maintenance_active_component` | 存在 | 参见第16节真实执行记录 |

## 6. 触发器验收记录（复现模板/检查清单）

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

## 7. 存储过程验收记录（复现模板/检查清单）

执行 `10_phase4_procedures.sql` 后，应确认以下过程存在且为 `SQL SECURITY DEFINER`：

| 过程 | 实际结果 |
|---|---|
| `sp_install_component` | 参见第16节真实执行记录 |
| `sp_remove_component` | 参见第16节真实执行记录 |
| `sp_replace_component` | 参见第16节真实执行记录 |
| `sp_create_maintenance_order` | 参见第16节真实执行记录 |
| `sp_start_maintenance` | 参见第16节真实执行记录 |
| `sp_complete_maintenance` | 参见第16节真实执行记录 |
| `sp_cancel_maintenance` | 参见第16节真实执行记录 |
| `sp_complete_irreparable_and_retire` | 参见第16节真实执行记录 |
| `sp_release_maintenance_pending` | 参见第16节真实执行记录 |
| `sp_retire_component` | 参见第16节真实执行记录 |

`sp_complete_maintenance` 的签名不再包含返修工单 OUT 参数。`needs_rework` 只把部件置为 `maintenance_pending`，不自动创建 `rework` 工单。

## 8. 安全模型验收记录（复现模板/检查清单）

`11_phase4_security.sql` 是模板。Step B 需要手工设置账号密码，并记录测试库账号与正式库账号两套结果。执行 `CREATE USER IF NOT EXISTS` 和 `GRANT` 前，必须先检查账号是否已经存在和是否带有旧权限。

| 账号 | 检查内容 | 实际结果 |
|---|---|---|
| `aviation_app_stage4_test` | 账号是否预先存在 | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 不存在时是否跳过旧 `SHOW GRANTS` | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 存在时是否记录原始 `SHOW GRANTS` | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 是否人工确认并重置旧权限 | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 最终 `SHOW GRANTS` | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 测试库可 `SELECT` 必要表 | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 测试库可 `CALL` 授权业务过程 | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 测试库直接写核心表失败 | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 测试库不能调用内部辅助过程 | 参见第16节真实执行记录 |
| `aviation_app_stage4_test` | 不含核心表直接写或结构权限 | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 账号是否预先存在 | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 不存在时是否跳过旧 `SHOW GRANTS` | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 存在时是否记录原始 `SHOW GRANTS` | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 是否人工确认并重置旧权限 | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 最终 `SHOW GRANTS` | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 测试库可 `SELECT` 必要表 | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 测试库不能调用写业务过程 | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 测试库不能直接写核心表 | 参见第16节真实执行记录 |
| `aviation_readonly_stage4_test` | 不含写过程 `EXECUTE` 或直接写权限 | 参见第16节真实执行记录 |
| `aviation_app` | 正式库账号授权，仅测试库通过后人工验收 | 参见第16节真实执行记录 |
| `aviation_readonly` | 正式库只读账号授权，仅测试库通过后人工验收 | 参见第16节真实执行记录 |

报告可记录 `SHOW GRANTS` 和 `SHOW CREATE PROCEDURE` 的关键信息，但不得记录真实密码。

账号存在时才允许执行旧 `SHOW GRANTS`；账号不存在时必须跳过旧 `SHOW GRANTS` 和 `REVOKE`。`REVOKE ALL PRIVILEGES, GRANT OPTION` 只允许在“账号存在、来源已确认、人工批准重置”三个条件同时满足时执行。

## 9. 测试夹具记录（复现模板/检查清单）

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

## 10. 合法业务流程测试记录（复现模板/检查清单）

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

## 11. 非法操作测试记录（复现模板/检查清单）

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

## 12. 并发测试记录（复现模板/检查清单）

`15_phase4_concurrency_tests.md` 使用两个连接手工执行，不使用跨连接 `@variables`。

| 场景 | 目标 | 实际结果 |
|---|---|---|
| C01 | 同一部件不能同时安装两次 | `PASS` |
| C02 | 同一飞机同一位置不能同时占用 | `PASS` |
| C03 | 同一部件不能同时创建两张活动维修工单 | `PASS` |
| C04 | 安装与退役竞争后只有一个合法结果 | `PASS` |
| B01 | 飞行半开区间边界正确 | 已单连接执行：起飞时刻拆卸被拒绝，落地时刻拆卸允许，最终异常数 0 |

C01 到 C04 的主证明方式是：连接 A 在未提交事务中写入冲突事实，连接 B 调用正式业务过程并等待，连接 A `COMMIT` 后连接 B 醒来并失败。仅观察锁等待后 `ROLLBACK` 不能作为并发一致性证明。

每个并发场景开始前和正常结束后都要清空：

```sql
SET @phase4_inside_lifecycle_procedure = NULL;
SET @phase4_inside_irreparable_retirement = NULL;
```

若发生异常，必须 `ROLLBACK`、清空两个变量、关闭连接，并重建测试库或重新执行一致性检查，不能带着 guard 残留进入下一个场景。

C01-C04 已由用户人工使用两个独立 MySQL 会话执行。人工已确认连接 A 使用 `root@localhost`，连接 B 使用 `aviation_app_stage4_test@localhost`，两个连接的 `CONNECTION_ID()` 不同，两个连接均位于 `aviation_maintenance_stage4_test`。连接 A 保持未提交事务，连接 B 在 A `COMMIT` 前持续等待，A `COMMIT` 后 B 返回目标业务错误；四个场景均无死锁、无锁等待超时、无权限错误，最终一致性检查均符合预期。具体连接 ID、COMMIT 时间和完整错误原文未完整留存，因此本报告不编造具体数值或原文。

人工执行中发现 MySQL 8.0.45 不支持 `SELECT @@in_transaction`，实际改用 `information_schema.innodb_trx` 查询连接 A 的活动 InnoDB 事务。该替换只用于确认事务和锁状态，不改变并发测试逻辑。

## 13. 最终验收查询记录（复现模板/检查清单）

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
- Step B 实测时发现 IT76 原测试向量的 `installed_at` 早于目标部件 `inbound_at`，会先触发入库时间规则；本轮记录该前置条件问题，并用入库之后、起飞之前的安装时间重新隔离验证飞行边界规则。
- 最终干净验收时发现 R01/R02 原 verification 查询会把 release 之后再次安装、再次拆卸或再次维修的未来生命周期事件误判为早期 release 异常；本轮将 R01-R03 收窄为同一待维修周期内、下一次安装之前的事件审计。

## 15. 当前风险

- C01-C04 并发测试已经人工双连接执行通过；后续复现时仍必须使用两个独立 MySQL 会话，单个 SQL 文件或单连接命令不能自动证明全部并发行为。
- `12_phase4_test_fixture.sql` 只能在可重建的独立测试库中执行，不能用于正式库。
- `database/phase4_test/00_create_stage4_test_database.sql` 是破坏性测试库重建脚本，只能人工确认后用于 `aviation_maintenance_stage4_test`。
- `11_phase4_security.sql` 中正式库账号授权仍不属于本次测试库 Step B 范围；测试过程中不得处理正式库账号或真实密码。

## 16. Step B 真实执行记录

实际执行时间：`2026-06-17 17:25:01 +08:00`。

本轮已使用 MySQL DBA `login-path=phase3_local` 成功连接本机 MySQL，未读取 `.env`，未在命令行、SQL、文档或日志中写入真实密码。

连接验证结果：

| 项目 | 结果 |
|---|---|
| MySQL 版本 | `8.0.45` |
| `CURRENT_USER()` | `root@localhost` |
| DBA login-path | `phase3_local` |
| 测试库 | `aviation_maintenance_stage4_test` |
| 正式库 | 仅做存在性查询，未写入 |
| 性能库 | 仅做存在性查询，未写入 |

### 16.1 测试库基线重建

执行顺序：

1. `database/phase4_test/00_create_stage4_test_database.sql`
2. `database/phase4_test/01_stage3_schema_for_stage4_test.sql`
3. `database/phase4_test/02_stage3_seed_for_stage4_test.sql`

执行结果：

| 步骤 | 结果 |
|---|---|
| `00` | 成功重建 `aviation_maintenance_stage4_test` |
| `01` | 成功创建阶段 3 九张核心表 |
| seed 前九表计数 | 全部为 0 |
| `02` | 成功提交 seed |

seed 后核心表行数：

| 表 | 行数 |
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

`SELECT DATABASE()` 确认为 `aviation_maintenance_stage4_test`，`SHOW TABLES` 确认仅有九张阶段 3 核心表。

### 16.2 Precheck 和对象迁移

`database/07_phase4_precheck.sql` 执行成功：

| 检查项 | 结果 |
|---|---|
| `target_database_check` | `ALLOWED_TARGET` |
| `step_b_test_target_check` | `TEST_TARGET_OK` |
| 九张核心表 | 全部 `OK` |
| 阶段 4 生成列 | 全部 `MISSING` |
| 阶段 4 索引 | 全部 `MISSING` |
| 阶段 4 触发器 | 全部 `MISSING` |
| 阶段 4 过程 | 全部 `MISSING` |

对象脚本执行结果：

| 脚本 | 结果 | 局部检查 |
|---|---|---|
| `08_phase4_schema_extensions.sql` | 成功 | 生成列、当前安装唯一索引、活动维修唯一索引、辅助索引均存在 |
| `09_phase4_triggers.sql` | 成功 | `trg_phase4_%` 触发器存在，关键 `SHOW CREATE TRIGGER` 可查看 |
| `10_phase4_procedures.sql` | 成功 | 12 个过程存在，`Security_type=DEFINER`，`Definer=root@localhost` |

第一次完整执行 `database/16_phase4_verification.sql` 成功；自动异常类 `anomaly_count` 均为 0，`manual_check` 项保持为后续测试证据说明。

### 16.3 测试夹具与合法流程

`database/12_phase4_test_fixture.sql` 执行成功：

| 检查项 | 结果 |
|---|---:|
| `P4TEST` 飞机 | 2 |
| `P4TEST` 型号 | 1 |
| `P4TEST` 部件 | 50 |
| 部件 ID 范围 | `9201-9250` |
| active 操作员 | 2 |
| inactive 操作员 | `operator_id=9203` |
| `component_id=9206` | `maintenance_pending` |
| fixture flight | 1 |

`database/13_phase4_valid_tests.sql` 执行成功，VT01-VT15、VT17 均返回预期结果。VT16 预期失败单独执行，错误为：

```text
ERROR 1644 (45000): component state changed concurrently or is not available
```

VT16 残留检查：

| 检查项 | 结果 |
|---|---:|
| `component_id=9204` 的 active 安装残留 | 0 |

`needs_rework` 证据：

| 测试 | 结果 |
|---|---|
| VT09 | `needs_rework` 后活动维修工单数为 0 |
| VT10 | 独立创建 `rework` 工单后活动维修工单数为 1 |
| `sp_complete_maintenance` 定义检查 | `INSERT INTO maintenance_record` 位置为 0 |
| `sp_create_maintenance_order` 定义检查 | 包含干净 `open` 工单插入 |

### 16.4 初次暂停原因（已解决）

进入 `database/11_phase4_security.sql` 前，已查询测试账号存在性：

```text
aviation_app_stage4_test@localhost：不存在
aviation_readonly_stage4_test@localhost：不存在
```

根据 Step B 规则，账号不存在且需要创建账号或输入密码时必须停止，由用户人工完成密码输入和测试账号创建。因此初次执行暂停在安全账号步骤：当时未创建测试账号，未执行权限测试 Group A，未执行 IT01-IT79，未执行并发测试，未执行最终干净验收。该阻塞随后已由用户人工创建测试账号并配置 login-path 解决。

### 16.5 测试账号授权结果

用户已人工创建两个测试账号后，本轮继续使用 DBA `login-path=phase3_local` 检查账号和授权。未重置密码，未执行 `REVOKE`，未处理正式库账号。

账号原始授权：

| 账号 | 原始授权 |
|---|---|
| `aviation_app_stage4_test@localhost` | `USAGE` |
| `aviation_readonly_stage4_test@localhost` | `USAGE` |

最小权限授权结果：

| 账号 | 授权范围 | 结果 |
|---|---|---|
| `aviation_app_stage4_test@localhost` | `aviation_maintenance_stage4_test` 九张核心表 `SELECT` | 已授予 |
| `aviation_app_stage4_test@localhost` | 10 个正式业务过程 `EXECUTE` | 已授予 |
| `aviation_app_stage4_test@localhost` | 内部辅助过程 `sp_phase4_reset_guards`、`sp_phase4_assert_active_operator` | 未授权 |
| `aviation_readonly_stage4_test@localhost` | `aviation_maintenance_stage4_test` 九张核心表 `SELECT` | 已授予 |
| `aviation_readonly_stage4_test@localhost` | 写业务过程 `EXECUTE` | 未授权 |
| 两个测试账号 | 正式库 `aviation_maintenance` | 未授权 |
| 两个测试账号 | 性能库 `aviation_maintenance_perf` | 未授权 |

授权后尝试用 `aviation_app_stage4_test` 无密码连接，MySQL 返回：

```text
ERROR 1045 (28000): Access denied for user 'aviation_app_stage4_test'@'localhost' (using password: NO)
```

这说明目标测试账号需要密码登录。由于 Step B 要求 Group A 必须由目标测试账号自己连接执行，且不得在命令行、SQL、文档或日志中写入真实密码，初次执行暂停在 Group A 之前。用户随后已在本机为两个测试账号配置 login-path，并已连接测试成功。

### 16.6 Group A 权限测试结果

用户已配置并确认两个测试账号 login-path 可连接：

| login-path | `CURRENT_USER()` | `DATABASE()` |
|---|---|---|
| `aviation_app_stage4_test_local` | `aviation_app_stage4_test@localhost` | `aviation_maintenance_stage4_test` |
| `aviation_readonly_stage4_test_local` | `aviation_readonly_stage4_test@localhost` | `aviation_maintenance_stage4_test` |

IT01-IT10 权限测试结果：

| 测试 | 账号 | 目标 SQL | 实际错误 | 结果 |
|---|---|---|---|---|
| IT01 | `aviation_app_stage4_test` | 直接 `INSERT installation_record` | `ERROR 1142`: `INSERT command denied` | `PASS_EXPECTED_FAILURE` |
| IT02 | `aviation_app_stage4_test` | 直接 `UPDATE component` | `ERROR 1142`: `UPDATE command denied` | `PASS_EXPECTED_FAILURE` |
| IT03 | `aviation_app_stage4_test` | 直接 `DELETE installation_record` | `ERROR 1142`: `DELETE command denied` | `PASS_EXPECTED_FAILURE` |
| IT04 | `aviation_app_stage4_test` | 直接 `INSERT maintenance_record` | `ERROR 1142`: `INSERT command denied` | `PASS_EXPECTED_FAILURE` |
| IT05 | `aviation_app_stage4_test` | 直接 `UPDATE maintenance_record` | `ERROR 1142`: `UPDATE command denied` | `PASS_EXPECTED_FAILURE` |
| IT06 | `aviation_app_stage4_test` | 直接 `INSERT retirement_record` | `ERROR 1142`: `INSERT command denied` | `PASS_EXPECTED_FAILURE` |
| IT07 | `aviation_app_stage4_test` | 调用内部过程 `sp_phase4_reset_guards` | `ERROR 1370`: `execute command denied` | `PASS_EXPECTED_FAILURE` |
| IT08 | `aviation_readonly_stage4_test` | 调用写过程 `sp_install_component` | `ERROR 1370`: `execute command denied` | `PASS_EXPECTED_FAILURE` |
| IT09 | `aviation_readonly_stage4_test` | 直接 `UPDATE component` | `ERROR 1142`: `UPDATE command denied` | `PASS_EXPECTED_FAILURE` |
| IT10 | `aviation_app_stage4_test` | 创建触发器 `trg_should_fail` | `ERROR 1419`: 缺少触发器创建所需高级权限 | `PASS_EXPECTED_FAILURE` |

Group A 残留检查：

| 检查项 | 结果 |
|---|---:|
| IT01 直接安装残留 | 0 |
| IT02 目标部件 `9212` 状态 | `available` |
| IT03 fixture closed 安装历史 | 1 |
| IT04 绕过维修记录 | 0 |
| IT05 目标工单状态 | `open` |
| IT06 绕过退役记录 | 0 |
| IT08 只读账号安装残留 | 0 |
| IT09 目标部件 `9215` 状态 | `available` |
| IT10 非法触发器 | 0 |

Group A 未出现 `PRECONDITION_FAILED`、`UNEXPECTED_SUCCESS` 或 `UNEXPECTED_ERROR`。

### 16.7 Group B1-B5 过程入口测试结果

Group B1-B5 每个子组开始前均重新执行 `phase4_test/00-02`、`07`、`08`、`09`、`10`、`12`，并重新确认或补授 `aviation_app_stage4_test` 对新建过程的 `EXECUTE` 权限。未重置密码，未处理正式账号。

| 测试 | 子组 | 目标 | 实际错误 | 结果 |
|---|---|---|---|---|
| IT11 | B1 | 安装不存在部件 | `ERROR 1644`: `target record not found` | `PASS_EXPECTED_FAILURE` |
| IT12 | B1 | 安装到不存在飞机 | `ERROR 1644`: `target record not found` | `PASS_EXPECTED_FAILURE` |
| IT13 | B1 | 使用 inactive 操作员安装 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT14 | B1 | 空 `position_code` | `ERROR 1644`: `position_code is required` | `PASS_EXPECTED_FAILURE` |
| IT15 | B1 | 空 `install_reason` | `ERROR 1644`: `install_reason is required` | `PASS_EXPECTED_FAILURE` |
| IT16 | B1 | 安装 `maintenance_pending` 部件 | `ERROR 1644`: `component state changed concurrently or is not available` | `PASS_EXPECTED_FAILURE` |
| IT17 | B1 | 拆卸不存在安装记录 | `ERROR 1644`: `target record not found or state changed concurrently` | `PASS_EXPECTED_FAILURE` |
| IT18 | B2 | inactive 操作员拆卸 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT19 | B2 | 空拆卸原因 | `ERROR 1644`: `remove_reason is required` | `PASS_EXPECTED_FAILURE` |
| IT20 | B2 | 非法拆卸后状态 | `ERROR 1644`: `next status must be available or maintenance_pending` | `PASS_EXPECTED_FAILURE` |
| IT21 | B2 | 零时长拆卸 | `ERROR 1644`: `removed_at must be strictly later than installed_at` | `PASS_EXPECTED_FAILURE` |
| IT43 | B3 | 更换时旧部件和新部件相同 | `ERROR 1644`: `old and new component must differ` | `PASS_EXPECTED_FAILURE` |
| IT44 | B3 | 更换时 inactive 拆卸责任人 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT45 | B3 | 更换时空拆卸原因 | `ERROR 1644`: `remove_reason is required` | `PASS_EXPECTED_FAILURE` |
| IT46 | B4 | 更换时空新安装原因 | `ERROR 1644`: `new install_reason is required` | `PASS_EXPECTED_FAILURE` |
| IT47 | B5 | 飞行中安装 | `ERROR 1644`: `installed_at cannot fall inside a flight interval` | `PASS_EXPECTED_FAILURE` |

残留检查摘要：

| 子组 | 检查结果 |
|---|---|
| B1 | 所有失败安装无残留；`component_id=9206` 仍为 `maintenance_pending`；重复 active 安装数为 0 |
| B2 | `9221-9224` 各保留 1 条准备阶段 active 安装；无重复 active 安装 |
| B3 | 旧部件 `9226`、`9227`、`9229` 保留 active 安装；新部件 `9228`、`9230` 仍为 `available` |
| B4 | 旧部件 `9227` 保留 active 安装；新部件 `9228` 仍为 `available` |
| B5 | `P4TEST-IT47` 安装残留为 0；`component_id=9221` 仍为 `available` |

Group B1-B5 未出现 `PRECONDITION_FAILED`、`UNEXPECTED_SUCCESS` 或 `UNEXPECTED_ERROR`。

### 16.8 Group C1-C3 维修入口测试结果

Group C1-C3 每个子组开始前均重新执行 `phase4_test/00-02`、`07`、`08`、`09`、`10`、`12`，并重新确认或补授 `aviation_app_stage4_test` 对新建过程的 `EXECUTE` 权限。

| 测试 | 子组 | 目标 | 实际错误 | 结果 |
|---|---|---|---|---|
| IT22 | C1 | 对 `available` 部件建维修工单 | `ERROR 1644`: `component state changed concurrently or is not maintenance_pending` | `PASS_EXPECTED_FAILURE` |
| IT23 | C1 | inactive 责任人建单 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT24 | C1 | 非法 `maintenance_type` | `ERROR 1644`: `invalid maintenance_type` | `PASS_EXPECTED_FAILURE` |
| IT25 | C1 | 空 `fault_description` | `ERROR 1644`: `fault_description is required` | `PASS_EXPECTED_FAILURE` |
| IT26 | C1 | 开始不存在工单 | `ERROR 1644`: `maintenance order not found or state changed concurrently` | `PASS_EXPECTED_FAILURE` |
| IT27 | C1 | inactive 操作员开始维修 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT28 | C1 | 完成不存在工单 | `ERROR 1644`: `maintenance order not found or state changed concurrently` | `PASS_EXPECTED_FAILURE` |
| IT29 | C2 | 普通完成过程使用 `irreparable` | `ERROR 1644`: `result must be repaired or needs_rework` | `PASS_EXPECTED_FAILURE` |
| IT30 | C2 | inactive 操作员完成维修 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT31 | C2 | 取消不存在工单 | `ERROR 1644`: `maintenance order not found or state changed concurrently` | `PASS_EXPECTED_FAILURE` |
| IT32 | C2 | inactive 操作员取消工单 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT33 | C2 | 空取消原因 | `ERROR 1644`: `cancel_reason is required` | `PASS_EXPECTED_FAILURE` |
| IT41 | C3 | 不可修复退役不存在工单 | `ERROR 1644`: `maintenance order not found or state changed concurrently` | `PASS_EXPECTED_FAILURE` |
| IT42 | C3 | inactive 审批人不可修复退役 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |

残留检查摘要：

| 子组 | 检查结果 |
|---|---|
| C1 | IT22-IT25 无非法建单残留；IT27 的 open 工单保留；重复活动维修工单数为 0 |
| C2 | IT29、IT30 的 in_progress 工单保留；IT32、IT33 的 open 工单保留；重复活动维修工单数为 0 |
| C3 | IT42 的 in_progress 工单保留；IT41、IT42 无退役记录残留 |

Group C1-C3 未出现 `PRECONDITION_FAILED`、`UNEXPECTED_SUCCESS` 或 `UNEXPECTED_ERROR`。

### 16.9 Group D1-D7 Release 和退役规则测试结果

Group D1-D7 按隔离要求分组重建测试库。D1 使用 `aviation_app_stage4_test` 调用业务过程并重新确认 `EXECUTE` 权限；D2-D7 使用 DBA 测试连接执行直接数据库规则测试。

| 测试 | 子组 | 目标 | 实际错误 | 结果 |
|---|---|---|---|---|
| IT34 | D1 | 对非 `maintenance_pending` 部件 release | `ERROR 1644`: `component state changed concurrently or is not maintenance_pending` | `PASS_EXPECTED_FAILURE` |
| IT35 | D1 | inactive 操作员 release | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT36 | D1 | 空 `release_reason` | `ERROR 1644`: `release_reason is required` | `PASS_EXPECTED_FAILURE` |
| IT37 | D1 | 空 `check_conclusion` | `ERROR 1644`: `check_conclusion is required` | `PASS_EXPECTED_FAILURE` |
| IT38 | D1 | inactive 操作员退役 | `ERROR 1644`: `operator must exist and be active` | `PASS_EXPECTED_FAILURE` |
| IT39 | D1 | 空退役原因 | `ERROR 1644`: `retirement reason is required` | `PASS_EXPECTED_FAILURE` |
| IT40 | D1 | installed 部件直接退役 | `ERROR 1644`: `normal retirement requires available or maintenance_pending component` | `PASS_EXPECTED_FAILURE` |
| IT68 | D2 | 非待维修部件直接插入 release | `ERROR 1644`: `release requires maintenance_pending component and valid released_at` | `PASS_EXPECTED_FAILURE` |
| IT69 | D2 | release 空原因 | `ERROR 1644`: `release_reason and check_conclusion are required` | `PASS_EXPECTED_FAILURE` |
| IT70 | D2 | release 空结论 | `ERROR 1644`: `release_reason and check_conclusion are required` | `PASS_EXPECTED_FAILURE` |
| IT71 | D3 | 更新 release 历史 | `ERROR 1644`: `maintenance release history is immutable` | `PASS_EXPECTED_FAILURE` |
| IT72 | D4 | 退役时间早于入库 | `ERROR 1644`: `retirement time cannot be earlier than inbound time` | `PASS_EXPECTED_FAILURE` |
| IT73 | D5 | 存在 active 维修时直接插入退役 | `ERROR 1644`: `retirement cannot leave active maintenance work order` | `PASS_EXPECTED_FAILURE` |
| IT74 | D6 | 更新退役历史 | `ERROR 1644`: `retirement history is immutable` | `PASS_EXPECTED_FAILURE` |
| IT75 | D7 | 删除退役历史 | `ERROR 1644`: `retirement history cannot be physically deleted` | `PASS_EXPECTED_FAILURE` |

残留检查摘要：

| 子组 | 检查结果 |
|---|---|
| D1 | release/retirement 非法操作无残留；IT40 的 active 安装保留 |
| D2 | release 非法插入残留为 0 |
| D3 | release 记录仍存在且未被直接更新 |
| D4 | 早期退役插入无残留 |
| D5 | active 维修工单保留，退役插入无残留 |
| D6 | 退役记录仍存在且未被直接更新 |
| D7 | 退役记录仍存在，退役后活动维修异常为 0 |

Group D1-D7 未出现 `PRECONDITION_FAILED`、`UNEXPECTED_SUCCESS` 或 `UNEXPECTED_ERROR`。

### 16.10 Group E1-E5 历史不可篡改和维修记录规则测试结果

Group E1-E5 按隔离要求分组重建测试库。E1-E5 均使用 DBA 测试连接执行直接数据库规则测试，未使用正式库、性能库或正式账号。

| 测试 | 子组 | 目标 | 实际错误 | 结果 |
|---|---|---|---|---|
| IT48 | E1 | 直接插入 `maintenance_pending` 部件安装记录 | `ERROR 1644`: `component must be available, inbound, and not retired for installation` | `PASS_EXPECTED_FAILURE` |
| IT49 | E1 | 直接插入空 `install_reason` 安装记录 | `ERROR 1644`: `install_reason is required` | `PASS_EXPECTED_FAILURE` |
| IT50 | E1 | 关闭安装记录缺少 `removed_by` | `ERROR 1644`: `closed installation requires complete removal fields and positive duration` | `PASS_EXPECTED_FAILURE` |
| IT51 | E1 | 直接修改 active 安装的 `aircraft_id` | `ERROR 1644`: `installation identity fields are immutable` | `PASS_EXPECTED_FAILURE` |
| IT52 | E1 | 直接修改 active 安装的 `component_id` | `ERROR 1644`: `installation identity fields are immutable` | `PASS_EXPECTED_FAILURE` |
| IT53 | E1 | 直接修改 active 安装的 `position_code` | `ERROR 1644`: `installation identity fields are immutable` | `PASS_EXPECTED_FAILURE` |
| IT54 | E1 | 直接修改 active 安装的 `installed_at` | `ERROR 1644`: `installation identity fields are immutable` | `PASS_EXPECTED_FAILURE` |
| IT55 | E1 | 直接修改 closed 安装的 `remove_reason` | `ERROR 1644`: `closed installation history is immutable` | `PASS_EXPECTED_FAILURE` |
| IT56 | E1 | 物理删除安装历史 | `ERROR 1644`: `installation history cannot be physically deleted` | `PASS_EXPECTED_FAILURE` |
| IT57 | E2 | 直接插入 `in_progress` 维修工单 | `ERROR 1644`: `new maintenance order must start as open with no result, start, completion, or cancellation fields` | `PASS_EXPECTED_FAILURE` |
| IT58 | E2 | 直接插入 `completed` 维修工单 | `ERROR 1644`: `new maintenance order must start as open with no result, start, completion, or cancellation fields` | `PASS_EXPECTED_FAILURE` |
| IT59 | E2 | 直接插入 `cancelled` 维修工单 | `ERROR 1644`: `new maintenance order must start as open with no result, start, completion, or cancellation fields` | `PASS_EXPECTED_FAILURE` |
| IT60 | E2 | 直接插入 open 工单但带 `started_at` | `ERROR 1644`: `new maintenance order must start as open with no result, start, completion, or cancellation fields` | `PASS_EXPECTED_FAILURE` |
| IT61 | E2 | 直接插入 open 工单但带 `result` | `ERROR 1644`: `new maintenance order must start as open with no result, start, completion, or cancellation fields` | `PASS_EXPECTED_FAILURE` |
| IT62 | E3 | 直接把 open 工单改为 completed | `ERROR 1644`: `maintenance status transitions require controlled procedure` | `PASS_EXPECTED_FAILURE` |
| IT63 | E3 | 直接把 in_progress 工单改回 open | `ERROR 1644`: `maintenance status transitions require controlled procedure` | `PASS_EXPECTED_FAILURE` |
| IT64 | E3 | 直接篡改 open 工单 `sent_at` | `ERROR 1644`: `open maintenance business fields cannot be tampered directly` | `PASS_EXPECTED_FAILURE` |
| IT65 | E3 | 直接篡改 in_progress 工单 `started_at` | `ERROR 1644`: `in_progress maintenance business fields cannot be tampered directly` | `PASS_EXPECTED_FAILURE` |
| IT66 | E4 | 直接篡改 completed 维修历史 | `ERROR 1644`: `terminal maintenance history is immutable` | `PASS_EXPECTED_FAILURE` |
| IT67 | E5 | 物理删除维修历史 | `ERROR 1644`: `maintenance history cannot be physically deleted` | `PASS_EXPECTED_FAILURE` |

残留检查摘要：

| 子组 | 检查结果 |
|---|---|
| E1 | raw 安装残留为 0；IT51-IT54 的 active 安装仍保持准备阶段原值；安装历史行仍存在 |
| E2 | raw 维修插入残留为 0；重复活动维修工单数为 0 |
| E3 | IT62、IT64 保持 `open`；IT63、IT65 保持 `in_progress`；重复活动维修工单数为 0 |
| E4 | `component_id=9237` 保持 `available`；目标维修记录仍为 `completed/repaired`，`fault_description` 未被篡改 |
| E5 | `component_id=9238` 保持 `maintenance_pending`；目标 open 维修记录仍存在 |

Group E1-E5 未出现 `PRECONDITION_FAILED`、`UNEXPECTED_SUCCESS` 或 `UNEXPECTED_ERROR`。

### 16.11 Group F 飞行边界和飞行历史规则测试结果

Group F 使用 DBA 测试连接执行直接数据库规则测试。IT76 原计划中的 `installed_at='2026-06-01 08:00:00'` 早于 `component_id=9207` 的 `inbound_at='2026-06-01 09:06:00'`，首次执行先被入库时间规则拦截。为隔离验证“拆卸时间等于起飞时刻”的目标规则，本轮使用 `installed_at='2026-06-02 08:30:00'` 重新执行 IT76，得到预期飞行边界错误；`database/14_phase4_invalid_tests.sql` 已同步修正为该时间。

| 测试 | 目标 | 实际错误 | 结果 |
|---|---|---|---|
| IT76 | closed 安装记录的 `removed_at` 等于航班 `takeoff_time` | `ERROR 1644`: `removed_at cannot fall inside an existing flight interval` | `PASS_EXPECTED_FAILURE` |
| IT77 | 直接插入与安装区间局部重叠的航班 | `ERROR 1644`: `flight interval cannot partially overlap an installation interval` | `PASS_EXPECTED_FAILURE` |
| IT78 | 直接修改飞行时间 | `ERROR 1644`: `flight aircraft and time interval are immutable` | `PASS_EXPECTED_FAILURE` |
| IT79 | 物理删除飞行历史 | `ERROR 1644`: `flight history cannot be physically deleted` | `PASS_EXPECTED_FAILURE` |

残留检查摘要：

| 检查项 | 实际结果 |
|---|---|
| IT76 安装残留 | 0 |
| IT77 航班残留 | 0 |
| `P4TEST-FLIGHT-BOUNDARY-01` | 仍存在，`takeoff_time='2026-06-02 09:00:00'`，`landing_time='2026-06-02 10:00:00'` |
| 航班局部重叠异常 | 0 |

Group F 未出现 `PRECONDITION_FAILED`、`UNEXPECTED_SUCCESS` 或 `UNEXPECTED_ERROR`。IT76 的首次错误属于测试向量前置条件问题，已在本节单独记录，不作为数据库规则失败。

### 16.12 B01 单连接飞行半开区间测试和中间验收

B01 按 `database/15_phase4_concurrency_tests.md` 中的单连接业务边界步骤执行：

- `component_id=9209` 安装到 `aircraft_id=9201`，位置 `P4TEST-B01-FLIGHT`；
- 插入航班 `P4TEST-B01-FLIGHT`，区间为 `[2026-06-25 10:00:00, 2026-06-25 12:00:00)`；
- 在 `takeoff_time='2026-06-25 10:00:00'` 拆卸被拒绝，错误为 `ERROR 1644`: `removed_at cannot fall inside a flight interval`；
- 在 `landing_time='2026-06-25 12:00:00'` 拆卸成功；
- 最终 `component_id=9209` 为 `maintenance_pending`，安装记录 `removed_at='2026-06-25 12:00:00'`；
- `removed_inside_flight_anomaly=0`。

随后执行 `database/16_phase4_verification.sql` 做中间一致性验收，目标库为 `aviation_maintenance_stage4_test`，MySQL 版本为 `8.0.45`。自动异常计数均为 0，包括当前安装唯一、飞机位置当前唯一、安装状态漂移、安装历史区间重叠、活动维修唯一、退役后活动工单、航班时间和航班局部重叠等检查。

C01-C04 双连接人工并发测试随后已由用户补充完成并通过，因此本节记录保留为并发测试完成前的中间一致性验收历史，不再代表阶段 4 最终验收状态。

### 16.13 C01-C04 人工双连接并发测试结果

C01-C04 每个场景均由用户按隔离流程人工执行：完成上一场景后退出连接 A、B，重建 `aviation_maintenance_stage4_test`，执行 `00`、`01`、`02`、`07`、`08`、`09`、`10`、`12`，确认前一场景业务残留为 0，检查测试账号权限后重新建立两个独立连接。连接 A 使用 DBA `root@localhost`，连接 B 使用 `aviation_app_stage4_test@localhost`，两个连接的 `CONNECTION_ID()` 不同，`DATABASE()` 均为 `aviation_maintenance_stage4_test`。

原人工步骤中的 `SELECT @@in_transaction` 在 MySQL 8.0.45 中返回 `ERROR 1193 (HY000): Unknown system variable 'in_transaction'`。实际测试改用 `information_schema.innodb_trx` 查询连接 A 的活动 InnoDB 事务，能够看到当前连接 A 的活动事务、运行状态、锁定记录或修改记录。该替换只用于观察事务和锁状态，不改变业务 SQL、锁顺序、`COMMIT` 顺序或最终判定条件。

| 场景 | 人工观察结果 | 最终一致性 | 结论 |
|---|---|---|---|
| C01 | A 锁定飞机 9201 和部件 9207，写入 `P4TEST-C01-A` 并保持未提交；B 调用 `sp_install_component` 后等待；A `COMMIT` 后 B 返回目标业务错误 | 9207 只有 1 条 active installation，状态为 `installed`，不存在 `P4TEST-C01-B` | `PASS` |
| C02 | A 锁定飞机 9202 和部件 9208，安装到 `P4TEST-C02-POS` 并保持未提交；B 竞争同一飞机同一位置后等待；A `COMMIT` 后 B 返回目标业务错误 | 该位置只有 1 条 active installation；9208 为 `installed`，9209 为 `available`，不存在 B 的竞争安装记录 | `PASS` |
| C03 | A 锁定部件 9206，插入 `C03 connection A open order` 并保持未提交；B 调用 `sp_create_maintenance_order` 后等待；A `COMMIT` 后 B 返回目标业务错误 | 9206 最终只有 1 张活动维修工单，仅保留 A 创建的工单，不存在 B 的重复活动工单 | `PASS` |
| C04 | A 锁定飞机 9201 和部件 9210，写入 `P4TEST-C04-A` active installation 并保持未提交；B 调用 `sp_retire_component` 后等待；A `COMMIT` 后 B 返回目标业务错误 | 9210 为 `installed`，存在 `P4TEST-C04-A` active installation，不存在 9210 的 retirement record | `PASS` |

四个场景均无死锁、无锁等待超时、无权限错误。人工已确认 B 在 A `COMMIT` 前持续等待，并在 `COMMIT` 后返回目标业务错误；具体连接 ID、`COMMIT` 时间和完整错误原文未完整留存，本报告不编造具体值。

### 16.14 阶段 4 最终干净验收

最终干净验收执行时间：`2026-06-18 02:39 +08:00`。

执行范围仅限 `aviation_maintenance_stage4_test`，未修改正式库 `aviation_maintenance`，未修改性能库 `aviation_maintenance_perf`，未处理正式账号，未读取或输出真实密码。

最终执行顺序：

1. `database/phase4_test/00_create_stage4_test_database.sql`
2. `database/phase4_test/01_stage3_schema_for_stage4_test.sql`
3. `database/phase4_test/02_stage3_seed_for_stage4_test.sql`
4. `database/07_phase4_precheck.sql`
5. `database/08_phase4_schema_extensions.sql`
6. `database/09_phase4_triggers.sql`
7. `database/10_phase4_procedures.sql`
8. `database/12_phase4_test_fixture.sql`
9. `database/13_phase4_valid_tests.sql`
10. 单独执行 VT16 预期失败调用
11. `database/16_phase4_verification.sql`

执行结果：

| 项目 | 结果 |
|---|---|
| 目标库 | `aviation_maintenance_stage4_test` |
| MySQL 版本 | `8.0.45` |
| `07` 目标库检查 | `ALLOWED_TARGET`、`TEST_TARGET_OK` |
| `08`、`09`、`10` | 均无错误 |
| `12` fixture | `P4TEST` 飞机 2，型号 1，部件 50，`available_count=49`，`pending_count=1`，`inactive_operator_count=1` |
| VT01-VT15、VT17 | 均成功 |
| VT16 | 单独执行，按预期失败：`ERROR 1644`: `component state changed concurrently or is not available` |
| VT16 残留 | `component_id=9204` active installation 残留为 0，状态仍为 `retired` |

最终 `verification` 自动异常计数：

| 检查 | `anomaly_count` |
|---|---:|
| A01 当前部件 active 安装唯一 | 0 |
| A02 飞机位置 active 占用唯一 | 0 |
| A03 `installed` 状态必须有 active installation | 0 |
| A04 active installation 对应部件必须为 `installed` | 0 |
| A05 closed installation 拆卸字段完整 | 0 |
| A06 active installation 身份字段无异常 | 0 |
| B01 同部件安装区间不重叠 | 0 |
| B02 同飞机同位置安装区间不重叠 | 0 |
| C01 活动维修工单唯一 | 0 |
| C02 `under_maintenance` 必须有 `in_progress` 工单 | 0 |
| C03 `in_progress` 工单对应部件必须 `under_maintenance` | 0 |
| C04 completed 维修终态字段和正时长 | 0 |
| C05 cancelled 维修取消原因 | 0 |
| C09 open 维修不携带终态字段 | 0 |
| C10 terminal maintenance 字段一致性 | 0 |
| R01 release 早于同一周期拆卸事件 | 0 |
| R02 release 早于同一周期 completed 维修事件 | 0 |
| R03 release 早于同一周期 cancelled 维修 sent_at | 0 |
| D01 retired 部件必须有 retirement record | 0 |
| D02 retirement record 对应部件必须 retired | 0 |
| D03 retired 部件不得有 active maintenance | 0 |
| D04 retired 部件不得有 active installation | 0 |
| E01 安装开始不得落在飞行区间内 | 0 |
| E02 拆卸时间不得落在飞行区间内 | 0 |
| E03 航班时间有效 | 0 |
| E04 航班不得与安装区间局部重叠 | 0 |

并发残留检查项：

| 检查 | 结果 |
|---|---:|
| `CONC01 P4TEST-C01 active installation count` | 0 |
| `CONC02 P4TEST-C02 position active count` | 0 |
| `CONC03 P4TEST-C03 active maintenance count` | 0 |
| `CONC04 P4TEST-C04` active installation count | 0 |
| `CONC04 P4TEST-C04` retirement count | 0 |

最终干净环境是在人工并发测试之后重新建立的，因此 CONC01-CONC04 查询结果为 0 的含义是：最终验收库中没有遗留并发测试数据。它不能单独作为并发测试证明；C01-C04 是否通过的证据以第 16.13 节人工双连接观察记录为准。

`C06`、`C07`、`C11` 是 `manual_check` 项，已由 VT09/VT10、过程定义检查和 IT57-IT61 证明。`C08 maintenance_pending without active maintenance` 返回 `review_count=1`，它是人工复核项，不属于异常。

最终结论：阶段 4 Step B 在测试库范围内可以正式验收通过。正式库部署未执行，阶段 5 尚未开始。

