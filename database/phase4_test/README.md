# 阶段 4 测试库重建说明

本文档正文使用中文，数据库名、脚本名、表名、字段名和状态枚举采用英文，以便与 SQL 脚本保持一致。

本目录只服务于 `aviation_maintenance_stage4_test`。这里的脚本是阶段 4 Step B 测试库专用副本，不修改阶段 1-3 原始脚本，不用于正式库 `aviation_maintenance`，也不用于性能库 `aviation_maintenance_perf`。

## 完整重建顺序

1. 人工确认只处理 `aviation_maintenance_stage4_test`。
2. 执行 `database/phase4_test/00_create_stage4_test_database.sql`。
3. 执行 `database/phase4_test/01_stage3_schema_for_stage4_test.sql`。
4. 执行 `database/phase4_test/02_stage3_seed_for_stage4_test.sql`。
5. 执行 `database/07_phase4_precheck.sql`。
6. 只有 `step_b_test_target_check = TEST_TARGET_OK` 才能继续。
7. 执行 `database/08_phase4_schema_extensions.sql`。
8. 执行 `database/09_phase4_triggers.sql`。
9. 执行 `database/10_phase4_procedures.sql`。
10. 执行 `database/12_phase4_test_fixture.sql`。
11. 若要执行权限测试，再按 `database/11_phase4_security.sql` 人工处理测试账号授权。
12. 再进行合法、非法、并发和 `database/16_phase4_verification.sql` 测试。

`database/11_phase4_security.sql` 是人工授权模板，不属于 `00-10` 或 `12-16` 的普通自动执行链。它应在 `08`、`09`、`10` 和 `12_phase4_test_fixture.sql` 已完成后，由人工替换占位密码并按账号存在/不存在分支执行；权限测试 Group A 开始前必须先记录授权结果。

## 阶段 3 结构副本一致性

`01_stage3_schema_for_stage4_test.sql` 必须与 `database/02_core_schema.sql` 在结构上保持一致。允许差异只有：

- 文件注释；
- `USE aviation_maintenance;` 改为 `USE aviation_maintenance_stage4_test;`。

不得在该副本中私自删除、弱化或新增阶段 3 已验收的表、字段、主外键、唯一约束、`CHECK` 约束或索引。若发现阶段 3 基线和测试库副本不一致，应先停止，记录差异，再决定是否重新从阶段 3 基线复制。

## seed 失败处理规则

执行 `02_stage3_seed_for_stage4_test.sql` 前，九张核心表的计数检查必须全部为 0。执行 seed 时不得使用“遇错继续”或类似 error-continue 模式。

如果任意一条 `INSERT` 失败，必须立即停止继续发送后续语句，不得继续执行 `COMMIT`。处理流程固定为：

1. 停止当前 seed 执行。
2. 在同一连接中执行 `ROLLBACK`。
3. 记录失败的 SQL、MySQL 错误码和错误信息。
4. 丢弃当前测试库状态，重新从 `00_create_stage4_test_database.sql` 开始重建。

只有所有 `INSERT` 均成功后，才允许执行 `COMMIT`，然后再记录九张核心表的计数结果。

## 安全边界

- `database/11_phase4_security.sql` 是人工账号授权模板，不是自动执行脚本。
- 权限测试前再处理测试账号，并按账号存在/不存在分支记录 `SHOW GRANTS`。
- 每个非法测试子组开始前，可重新执行本目录的 `00-02`，再执行阶段 4 的 `08-10` 和 `12`；涉及权限测试的子组在 `12` 之后、Group A 之前人工处理 `11`。
- 不通过禁用触发器、删除历史数据或清空正式库来清理测试污染。
- 测试库可以整体重建；正式库不可按此流程重建。
- 本目录不得导入 NACA 大数据或性能扩增数据。

## 与阶段 3 的关系

`01_stage3_schema_for_stage4_test.sql` 和 `02_stage3_seed_for_stage4_test.sql` 来自阶段 3 已验收脚本的测试库副本，只将目标库改为 `aviation_maintenance_stage4_test`。阶段 1-3 原始文件保持冻结，不因阶段 4 测试库重建流程而修改。
