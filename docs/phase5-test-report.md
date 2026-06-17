# 阶段 5：事务测试报告

本文档正文使用中文，数据库表名、字段名、脚本名、存储过程名和状态枚举采用英文，以便与 SQL 和后续技术报告保持一致。

## 1. 当前状态

阶段 5 第一次改进已在独立测试库 `aviation_maintenance_stage4_test` 中完成验收严谨性修正与完整重跑。重跑内容包括：测试库重建、阶段 4 对象迁移、P5TEST 夹具准备、TX01-TX08 事务测试、三条预期失败调用后的残留检查，以及严格版 `database/19_phase5_transaction_verification.sql` 最终验证。

本轮未修改正式库 `aviation_maintenance`，未修改性能库 `aviation_maintenance_perf`，未执行 `git commit` 或 `git push`。

## 2. 本轮修正点

原 `19_phase5_transaction_verification.sql` 的部分检查存在假通过风险：如果目标记录完全不存在，使用 `COUNT(*) FROM ... WHERE target_condition AND NOT(correct_condition)` 可能返回 0，从而被误判为通过。

本轮将关键检查改为“存在性、数量、字段值同时判断”的严格口径：

- 目标记录不存在时，`anomaly_count > 0`；
- 目标记录多于预期时，`anomaly_count > 0`；
- 目标字段错误时，`anomaly_count > 0`；
- 只有目标记录数量和关键字段全部符合预期时，`anomaly_count = 0`。

`database/17_phase5_transaction_precheck.sql` 也补充了总量检查：9 张核心表、4 个事务过程、4 个阶段 4 生成列和 17 个阶段 4 触发器必须全部符合预期。`database/17_phase5_transaction_precheck.sql`、`database/18_phase5_transaction_tests.sql`、`database/19_phase5_transaction_verification.sql` 均增加强制目标库保护，错误目标库会真正中止脚本，而不是只打印警告。

## 3. SQL 执行规范与人工放行

阶段 5 SQL 必须在 MySQL 客户端默认“遇错停止”模式下执行，禁止使用 `mysql --force` 或任何遇错继续选项。当前目标库保护通过故意触发 SQL 错误来中止错误目标库执行；如果客户端启用遇错继续模式，该保护可能被绕过，因此执行规范本身是阶段 5 验收的一部分。本文档不声称这些脚本在任何客户端执行模式下都绝对安全。

`database/17_phase5_transaction_precheck.sql` 是 `database/18_phase5_transaction_tests.sql` 的人工放行关口。只有同时满足以下条件，才能继续执行 `18`：

1. `core_table_check = OK`；
2. `transaction_routine_check = OK`；
3. 生成列检查为 `OK`；
4. 触发器检查为 `OK`；
5. 所有 P5TEST 预留范围 `used_count = 0`；
6. `target_database_check = ALLOWED_TARGET`。

如果任一项不满足，应记录为 `PRECONDITION_FAILED` 并立即停止，不得继续执行 fixture 或事务测试。

## 4. 静态审计结果

| 过程 | 是否作为阶段 5 事务 | 审计结论 |
|---|---|---|
| `sp_replace_component` | 是，部件更换事务 | 已包含 `START TRANSACTION`、`COMMIT`、`ROLLBACK`、`SQLEXCEPTION` handler、`RESIGNAL`、`FOR UPDATE`、加锁后复验、`ROW_COUNT()` 检查和 guard 清理 |
| `sp_retire_component` | 是，普通退役事务 | 已包含完整事务边界、部件锁、活动安装/维修检查、open 工单同事务取消、退役记录插入和状态更新 |
| `sp_complete_irreparable_and_retire` | 是，退役增强分支 | 已在同一事务中完成 irreparable 维修和退役记录插入，使用 irreparable guard |
| `sp_complete_maintenance` | 是，维修完成事务 | 已在同一事务中完成工单状态更新和部件状态更新 |

静态审计结论：没有发现必须修改现有业务过程的事务缺陷。本轮不新增 `sp_phase5_*` 过程，不修改 `database/10_phase4_procedures.sql`。

## 5. 真实执行环境

| 项目 | 结果 |
|---|---|
| 重新执行时间 | `2026-06-18 04:45:06 +08:00` |
| 目标库 | `aviation_maintenance_stage4_test` |
| MySQL 版本 | `8.0.45` |
| DBA login-path | `phase3_local` |
| 是否修改正式库 | 否 |
| 是否修改性能库 | 否 |
| 目标库保护 | `ALLOWED_TARGET` |
| 阶段 5 预检查 | 9 张核心表为 `OK`；4 个事务过程均存在且为 `PROCEDURE`、`SQL SECURITY DEFINER`；P5TEST 预留 ID 区间均为 `used_count=0`；阶段 4 生成列数量 4；阶段 4 触发器数量 17 |

复现备注：第一次自动执行 `07_phase4_precheck.sql` 时未给新的 MySQL 会话指定默认数据库，脚本显示 `STOP_WRONG_DATABASE` 并停止在“无数据库选择”错误处；该次未进入阶段 5 写入。随后从头重建 `aviation_maintenance_stage4_test`，并从 `07` 开始显式指定目标测试库，完整重跑通过。

## 6. TX01-TX08 测试结果

| 测试 | 过程 | 预期 | 实际结果 | 结论 |
|---|---|---|---|---|
| TX01 | `sp_replace_component` | 更换成功，旧安装关闭，新安装建立 | 成功；旧安装 `2007` 关闭，新安装 `2011` 创建 | `PASS` |
| TX02 | `sp_replace_component` | 新部件不可用导致更换失败，且无业务副作用 | 预期失败；旧安装 `2008` 仍 active，新部件未创建竞争安装 | `PASS_EXPECTED_FAILURE` |
| TX03 | `sp_retire_component` | 普通退役成功 | 成功；生成退役记录 `6003`，部件 `9306` 为 `retired` | `PASS` |
| TX04 | `sp_retire_component` | 已安装部件普通退役失败，且无业务副作用 | 预期失败；部件 `9307` 仍 `installed`，active installation `2010` 保留，无退役记录 | `PASS_EXPECTED_FAILURE` |
| TX05 | `sp_complete_irreparable_and_retire` | 不可修复维修完成并退役 | 成功；维修 `3008` 完成为 `irreparable`，退役记录 `6004` 创建，部件 `9308` 为 `retired` | `PASS` |
| TX06 | `sp_complete_maintenance` | `repaired` 完成成功 | 成功；维修 `3009` 完成，部件 `9309` 为 `available` | `PASS` |
| TX07 | `sp_complete_maintenance` | `needs_rework` 完成成功，不自动建返修单 | 成功；维修 `3010` 完成，部件 `9310` 为 `maintenance_pending`，未自动创建 `rework` 活动工单 | `PASS` |
| TX08 | `sp_complete_maintenance` | 完成时间不合法导致维修完成失败，且无业务副作用 | 预期失败；维修 `3011` 仍 `in_progress`，部件 `9311` 仍 `under_maintenance` | `PASS_EXPECTED_FAILURE` |

## 7. 预期失败结果

| 测试 | 真实错误 | 残留检查 |
|---|---|---|
| TX02 | `ERROR 1644 (45000): new component state changed concurrently or is not available` | 旧安装 `2008` 的 `removed_at`、`removed_by`、`remove_reason` 仍为空；旧部件 `9303` 仍为 `installed`；`component_id=9305` 未在 `P5TEST-TX02-POS` 创建新安装；原有 `P5TEST-TX02-NEW-OWN-POS` 安装仍 active |
| TX04 | `ERROR 1644 (45000): normal retirement requires available or maintenance_pending component` | 部件 `9307` 仍为 `installed`；active installation `2010` 保留；`retirement_record` 中 `component_id=9307` 数量为 0 |
| TX08 | `ERROR 1644 (45000): completed_at must be strictly later than started_at` | 维修 `3011` 仍为 `in_progress`，`result` 和 `completed_at` 仍为空；部件 `9311` 仍为 `under_maintenance`；无 release 或 retirement 残留，未新增其他维修记录 |

TX02、TX04、TX08 证明失败路径不会产生业务副作用，原状态保持不变；结合过程定义中的 `SQLEXCEPTION` handler、`ROLLBACK`、`RESIGNAL` 和 guard 清理，确认事务具备失败恢复结构。本轮未新增 TX09，因此不声称已经动态证明“写入中途失败后真实回滚恢复”。

## 8. 最终 verification

已执行严格版 `database/19_phase5_transaction_verification.sql`。所有自动 `anomaly_count = 0`。

| 检查 | `anomaly_count` |
|---|---:|
| P5TEST aircraft count | 0 |
| P5TEST model count | 0 |
| P5TEST operator count | 0 |
| P5TEST component count | 0 |
| P5TEST installation target count | 0 |
| P5TEST maintenance target count | 0 |
| P5TEST retirement target count | 0 |
| TX01 old installation closed with complete removal fields | 0 |
| TX01 new installation active and new component installed | 0 |
| TX01 aircraft position has exactly one active installation | 0 |
| TX02 old installation still active after failed replace | 0 |
| TX02 failed replacement created no competing new installation | 0 |
| TX02 existing unavailable new component install unchanged | 0 |
| TX03 retired component has one complete retirement record | 0 |
| TX03 retired component has no active installation or maintenance | 0 |
| TX04 installed component still installed after failed retire | 0 |
| TX05 maintenance completed irreparable and component retired | 0 |
| TX05 retirement linked to source maintenance | 0 |
| TX06 repaired completion makes component available and no active maintenance | 0 |
| TX07 needs_rework leaves component maintenance_pending without active maintenance | 0 |
| TX08 failed completion left order in_progress and component under_maintenance | 0 |
| TX08 failure left no release or retirement residue | 0 |
| P5 active installation component status consistency | 0 |
| P5 installed status has active installation | 0 |
| P5 retired components have retirement records | 0 |
| P5 retired components have no active installation or maintenance | 0 |

## 9. ACID 证据边界

阶段 5 直接验证事务的原子性和一致性：成功路径多表变化同时提交，失败路径无业务副作用，严格 verification 全部为 0，说明最终状态满足数据库不变量。

事务隔离性证据主要来自阶段 4 C01-C04 的双连接锁等待与提交后复验；持久性证据来自阶段 5 成功事务 `COMMIT` 后的查询结果。阶段 4 与阶段 5 的证据共同构成项目对 ACID 特性的验证。

## 10. 尚未执行项

未新增 TX09。原因是本轮目标是“验收严谨性修正与重跑”，现有业务过程已经具备事务边界，增加临时触发器式中途失败测试可能引入额外测试对象和阶段 4 语义解释成本。阶段 5 报告已将 TX02、TX04、TX08 的结论收敛为“失败路径无业务副作用”，不再夸大为中途写入失败后的动态回滚证明。

## 11. 阶段 5 结论

- 未发现需要修改现有业务过程的事务缺陷。
- 未新增 `sp_phase5_*` 重复过程。
- 未修改 `database/10_phase4_procedures.sql`。
- TX01、TX03、TX05、TX06、TX07 成功提交证据完整。
- TX02、TX04、TX08 失败路径无业务副作用，原状态保持不变。
- 结构性回滚证据来自过程定义中的异常处理器、`ROLLBACK`、`RESIGNAL` 和 guard 清理。
- 严格 verification 全部自动异常计数为 0。
- 未出现 `PRECONDITION_FAILED`、`UNEXPECTED_SUCCESS` 或阶段 5 业务测试中的 `UNEXPECTED_ERROR`。
- 阶段 5 可以在测试库范围内验收通过，建议人工审查后再进入下一阶段。
