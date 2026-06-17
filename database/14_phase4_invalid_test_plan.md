# 阶段 4 非法测试分组隔离计划

本文档正文使用中文，数据库名、表名、字段名、账号名、过程名和状态枚举采用英文，以便与 SQL 脚本保持一致。

`database/14_phase4_invalid_tests.sql` 是非法测试清单，不是可以从头到尾顺序执行的批处理脚本。非法测试的目标是证明权限、过程入口、触发器、唯一索引、外键和 `CHECK` 约束能够拒绝错误操作，因此每个测试组必须在可重建的独立测试库中执行，不能通过关闭约束、删除历史或污染正式数据来凑结果。

## 1. 标准隔离流程

每个测试组执行前，按以下流程重建隔离环境：

1. 人工确认只处理 `aviation_maintenance_stage4_test`。
2. 执行 `database/phase4_test/00_create_stage4_test_database.sql`，整体重建测试库。
3. 执行 `database/phase4_test/01_stage3_schema_for_stage4_test.sql`，重建阶段 3 已验收九表结构。
4. 执行 `database/phase4_test/02_stage3_seed_for_stage4_test.sql`，导入阶段 3 必要 seed。
5. 执行阶段 4 对象脚本：`08_phase4_schema_extensions.sql`、`09_phase4_triggers.sql`、`10_phase4_procedures.sql`。
6. 执行 `12_phase4_test_fixture.sql`。
7. 如测试组涉及权限账号，再按 `11_phase4_security.sql` 人工创建或重置测试库账号，并记录 `SHOW GRANTS`。
8. 只执行当前测试组或当前子组的准备块、非法 SQL 和残留检查。
9. 记录账号、login-path、预置查询、非法 SQL、错误码、错误信息、回滚情况和目标记录是否保持不变。
10. 丢弃并重建测试库，再进入下一组。

不得通过禁用 no-delete 触发器、删除核心历史、清空正式库或关闭约束来“清理”非法测试残留。
阶段 1-3 原始文件保持冻结；`database/phase4_test/` 中的脚本只是阶段 4 测试库专用副本，不用于正式库。
`database/11_phase4_security.sql` 是权限测试前的人工授权模板，不作为普通批处理脚本自动执行；它的位置是 `08-10` 和 `12_phase4_test_fixture.sql` 之后、权限测试 Group A 之前。

## 2. 可执行子组口径

每个子组开始前都必须重建 `aviation_maintenance_stage4_test`，并重新执行阶段 1-3、阶段 4 的 `08`、`09`、`10` 和 `12_phase4_test_fixture.sql`。涉及权限测试的子组再人工执行 `11_phase4_security.sql` 的测试账号授权分支。下表中的“残留”指准备阶段已经由正式过程提交，即使目标非法 SQL 失败也不会被外层 `ROLLBACK` 清除。

| 子组 | 范围 | 主要目标 | 专用组件或数据 | 子组边界 |
|---|---|---|---|---|
| Group A | IT01-IT10 | 权限绕过测试 | `9211-9220`；IT03 只读 fixture 历史；IT05 用固定 `fault_description` | 单独重建；目标账号自行执行前置 `SELECT` |
| Group B1 | IT11-IT17 | 安装/拆卸入口基本参数 | 主要使用缺失 ID、`9206` pending、`9207` available | 无提交型准备数据 |
| Group B2 | IT18-IT21 | 拆卸非法参数 | IT18=`9221`，IT19=`9222`，IT20=`9223`，IT21=`9224` | 同子组内不得复用组件；每条会残留 active 安装 |
| Group B3 | IT43-IT45 | 更换非法参数 | IT43 old/new=`9226`；IT44 old=`9227` new=`9228`；IT45 old=`9229` new=`9230` | 同子组内不得复用 old 组件；每条会残留 active old 安装 |
| Group B4 | IT46 | 更换缺少新安装原因 | 重建后复用 old=`9227` new=`9228` | 必须独立重建，不能接在 B3 后执行 |
| Group B5 | IT47 | 飞行中安装边界 | 重建后复用 `9221` | 必须独立重建，不能接在 B2 后执行 |
| Group C1 | IT22-IT28 | 创建/开始维修入口规则 | IT27=`9231`，其余无提交型准备数据或使用 fixture | IT27 通过正式安装/拆卸构造 pending，并会残留 open 工单 |
| Group C2 | IT29-IT33 | 完成/取消维修非法参数 | IT29=`9232`，IT30=`9233`，IT32=`9234`，IT33=`9235` | 每条先构造 pending，再构造 open/in_progress；不得复用组件 |
| Group C3 | IT41-IT42 | 不可修复退役入口 | IT42=`9236` | 必须独立重建；IT42 会残留 in_progress 工单 |
| Group D1 | IT34-IT40 | release/retire 过程入口 | IT40=`9225`；其他使用 fixture 或 available 部件 | IT40 会残留 active 安装；必要时拆出单测 |
| Group D2 | IT68-IT70 | release 直接插入非法字段 | `9206` fixture pending、`9207` available | 不提交准备数据 |
| Group D3 | IT71 | release 历史不可变 | `9206` | 必须独立重建；准备会把 `9206` release 为 available |
| Group D4 | IT72 | 退役时间早于入库 | `9207` | 不提交准备数据 |
| Group D5 | IT73 | active 维修时直接插入退役 | `9239` | 必须独立重建；准备会残留 open 工单 |
| Group D6 | IT74 | 退役历史不可更新 | `9245` | 必须独立重建；准备会提交 retirement |
| Group D7 | IT75 | 退役历史不可删除 | `9246` | 必须独立重建；准备会提交 retirement |
| Group E1 | IT48-IT56 | 安装直接 DML 与历史保护 | IT51=`9241`，IT52=`9242`，IT53=`9243`，IT54=`9244` | IT51-IT54 各自残留 active 安装；同子组不得复用 |
| Group E2 | IT57-IT61 | 新维修工单必须从干净 `open` 开始 | `9206` fixture pending | 直接非法 INSERT，不提交准备数据 |
| Group E3 | IT62-IT65 | 维修状态和业务字段直接 UPDATE | IT62=`9237`，IT63=`9238`，IT64=`9239`，IT65=`9240` | 每条先构造 pending，再构造 open/in_progress；不得复用组件 |
| Group E4 | IT66 | completed 终态历史不可更新 | 重建后复用 `9237` | 必须独立重建，不能接在 E3 后执行 |
| Group E5 | IT67 | 维修历史不可删除 | 重建后复用 `9238` | 必须独立重建，不能接在 E3/E4 后执行 |
| Group F | IT76-IT79 | 飞行与安装区间、飞行历史保护 | 读取 fixture flight；必要时使用 `9247-9250` | 独立重建；不与 B/E 污染子组混跑 |

同一子组内如果某条测试会留下合法准备数据，例如 active 安装、open 工单、in_progress 工单、completed 工单、release 记录或 retirement 记录，必须使用独立组件。若组件池不足，则拆成新的子组并重建测试库，不得在同一数据库状态下连续复用。

## 3. 前置条件规则

每条 IT 在执行非法 SQL 前必须先运行前置查询，确认目标记录存在且处于预期状态。例如：

- 删除 closed 安装历史前，先确认目标 `installation_record` 存在且 `removed_at IS NOT NULL`。
- 更新维修工单前，先确认目标 `maintenance_record` 存在且状态为预期的 `open` 或 `in_progress`。
- 权限测试切换账号后，必须由目标账号自己执行 `SELECT` 查询确认目标行，不能依赖 DBA 连接里的 `@session_variable`。

如果前置查询无结果、匹配 0 行、变量为 `NULL` 或状态不符合预期，本条测试记录为 `PRECONDITION_FAILED`，不能记为通过。

## 4. 权限测试记录要求

IT01-IT10 必须记录：

- 测试账号；
- login-path；
- 目标账号执行的 `SELECT` 前置查询结果；
- 实际尝试的 `INSERT`、`UPDATE`、`DELETE`、`CALL` 或 DDL；
- MySQL 错误码和错误信息；
- 是否因为权限被拒绝；
- 目标记录是否保持不变。

由于 `@session_variable` 只在当前连接有效，权限测试不能依赖 DBA 连接中设置的 `@fixture_pending_installation_id`、`@it05_open_maintenance_id` 等变量。目标账号必须用固定业务字段或子查询定位目标记录。

## 5. `needs_rework` 专项说明

历史数据查询不能可靠证明“没有自动创建返修工单”，因为人工单独创建的 rework 工单可能与原工单完成时间相同。该规则只用两层证据验收：

1. `13_phase4_valid_tests.sql` 中 VT09 完成 `needs_rework` 后立即查询活动维修工单数，必须为 0；VT10 单独创建 rework 后，活动维修工单数才为 1。
2. `SHOW CREATE PROCEDURE sp_complete_maintenance` 人工确认过程体内没有 `INSERT INTO maintenance_record`。
