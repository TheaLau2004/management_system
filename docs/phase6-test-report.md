# 阶段 6 复杂查询测试报告

本文档正文使用中文，数据库表名、字段名、过程名和状态枚举采用英文，以便与后续 SQL、FastAPI 和报告保持一致。

## 1. 执行结论

阶段 6 已在独立测试库 `aviation_maintenance_stage4_test` 中完成执行并通过验收。

已完成内容包括：重建测试库、装载阶段 3 基线、装载阶段 4 生成列/索引/触发器/过程、装载阶段 4 fixture、执行阶段 6 precheck、写入确定性 `QTEST fixture`、执行 Q01-Q10 复杂查询、执行严格 verification。

最终结论：

```text
阶段 6 可验收。
database/23_phase6_query_verification.sql 中所有 anomaly_count 均为 0。
```

## 2. 执行环境

目标数据库：

```text
aviation_maintenance_stage4_test
```

允许使用的连接方式：

```text
mysql --login-path=phase3_local
```

执行要求：

```text
使用 MySQL 默认遇错停止模式；
禁止 mysql --force；
目标库 guard 失败必须停止；
不得修改 aviation_maintenance；
不得修改 aviation_maintenance_perf。
```

## 3. 执行流程

阶段 6 按以下顺序执行：

```text
phase4_test/00
phase4_test/01
phase4_test/02
07
08
09
10
12
20
21
22
23
```

`20_phase6_query_precheck.sql` 是 `21_phase6_query_fixture.sql` 的人工放行关口。只有核心表、依赖字段、阶段 4 对象、QTEST 保留范围和 NACA 排除检查均通过时，才继续执行 fixture。

执行说明：`database/07_phase4_precheck.sql`、`database/10_phase4_procedures.sql`、`database/12_phase4_test_fixture.sql` 已确认可按仓库源文件直接执行，不再需要对输入流做临时断行或编码修正。旧的注释粘连问题不再作为执行依赖存在。

`20_phase6_query_precheck.sql` 实际结果：

```text
core_table_check = OK, existing_count = 9
required_column_check = OK, existing_count = 42
phase4 generated columns = OK, existing_count = 4
phase4 triggers = OK, existing_count = 17
phase4 lifecycle procedures = OK, existing_count = 10
QTEST reserved ranges used_count 全部为 0
phase6 views status = OK, existing_view_count = 0
no separated project data tables = OK, existing_count = 0
phase6_precheck_result = PHASE6_PRECHECK_OK
```

`20_phase6_query_precheck.sql` 已将 42 个必要字段检查和 `v_phase6_%` 视图数量检查纳入最终放行条件；任一字段缺失或存在旧阶段 6 视图时，都不会输出 `PHASE6_PRECHECK_OK`。

## 4. QTEST 数据行数

执行后记录：

| 表 | 预期 QTEST 行数 | 实际 QTEST 行数 |
|---|---:|---:|
| `aircraft` | 3 | 3 |
| `component_model` | 3 | 3 |
| `operator_user` | 6 | 6 |
| `component` | 11 | 11 |
| `installation_record` | 8 | 8 |
| `maintenance_record` | 8 | 8 |
| `maintenance_release_record` | 1 | 1 |
| `flight_log` | 12 | 12 |
| `retirement_record` | 2 | 2 |

fixture 失败处理规则：`21_phase6_query_fixture.sql` 的基础资料插入和后续业务过程调用并非一个覆盖全部步骤的单一事务。如果脚本中途失败，可能留下部分 QTEST 数据。此时不得直接续跑或再次执行 fixture，必须重建 `aviation_maintenance_stage4_test` 后从完整链路开头重新执行。

## 5. QTEST 业务故事

`QTEST-C-M1-MULTI` 覆盖多次安装、拆卸、维修后恢复、跨飞机转移和当前安装。

`QTEST-C-M1-INTERVAL` 覆盖同一部件两次 completed 维修，用于验证 `LAG()` 平均维修间隔。

`QTEST-C-M1-REWORK` 覆盖 `needs_rework` 后仍处于 `maintenance_pending` 且无活动工单。

`QTEST-C-M2-OPEN` 和 `QTEST-C-M2-INPROG` 覆盖维修积压风险。

`QTEST-C-M3-IRREP` 覆盖不可修复维修与同事务退役。

`QTEST-C-M3-NORMAL-RET` 覆盖普通主动退役。

## 6. Q01-Q10 真实结果记录

执行 `database/22_phase6_complex_queries.sql` 后，将关键结果记录在本节。

### Q01 部件完整生命周期时间线

预期目标部件：`QTEST-C-M1-MULTI`。

预期事件数：9。

真实结果：9 个事件，包括 `INBOUND` 1 次、`INSTALL` 3 次、`REMOVE` 2 次、`MAINTENANCE_CREATED` 1 次、`MAINTENANCE_STARTED` 1 次、`MAINTENANCE_COMPLETED` 1 次。

摘要结果：当前状态 `installed`，当前飞机 `QTEST-AC-A`，当前位置 `QTEST-A-TAIL`，安装次数 3，维修工单数 1，生命周期飞行次数 6，生命周期飞行时长 11.5 小时，未退役。

取消工单处理：Q01 时间线不生成 `MAINTENANCE_CANCELLED` 事件，因为当前 schema 没有 `cancelled_at`，不能用 `sent_at` 伪造取消发生时刻。取消状态与 `cancel_reason` 仍可通过维修工单明细查询，verification 已检查 `QTEST-C-M2-CANCELREL` 的 cancelled 工单和取消原因可查。

### Q02 飞机当前装配清单

预期目标飞机：`QTEST-AC-A`。

预期当前装配：`QTEST-A-LEFT` 和 `QTEST-A-TAIL` 两个位置。

真实结果：`QTEST-AC-A` 当前 2 个位置有部件。

`QTEST-A-LEFT`：`QTEST-C-M2-ACTIVE`，当前安装时长 2920 小时，当前安装区间飞行时长 4.0 小时，生命周期飞行时长 4.0 小时。

`QTEST-A-TAIL`：`QTEST-C-M1-MULTI`，当前安装时长 2200 小时，当前安装区间飞行时长 4.0 小时，生命周期飞行时长 11.5 小时。

`as_of_time` 口径：`as_of_time = 2026-08-01 00:00:00` 表示统计截止时刻，不是本地电脑时间。Q02 的 `current_installation_flight_hours` 与 `lifetime_flight_hours` 均只统计截至该时刻已完成的飞行。verification 使用临时事务插入一条 `as_of_time` 之后的合法未来飞行并回滚，确认该未来飞行不会计入两个指标。

安装时长统一口径：所有 `installation_duration`、`current_installation` 相关统计均以 `as_of_time` 为时间截断边界。closed 安装时长按实际拆卸时间截止，active 安装时长按 `as_of_time` 截止，total 安装时长为二者之和。

### Q03 部件累计装机时长

预期 `QTEST-C-M1-MULTI`：closed 1492 小时，active 2200 小时，total 3692 小时。

真实结果：`QTEST-C-M1-MULTI` 安装次数 3，closed 安装时长 1492 小时，active 安装时长 2200 小时，累计装机时长 3692 小时。

### Q04 部件飞行使用统计

预期查询区间：`[2026-01-01 00:00:00, 2026-06-01 00:00:00)`。

预期 `QTEST-C-M1-MULTI`：5 次飞行，8.5 小时。

真实结果：5 次飞行，8.5 小时。

计入的飞行：`QTEST-F-A-IN-1`、`QTEST-F-A-BOUND`、`QTEST-F-A-IN-2`、`QTEST-F-B-IN`、`QTEST-F-A-ACTIVE-1`。

分组结果：`QTEST-AC-A` 4 次 7.0 小时，`QTEST-AC-B` 1 次 1.5 小时；`test` 2 次 4.0 小时，`training` 2 次 3.0 小时，`transport` 1 次 1.5 小时。

### Q05 部件型号维修统计

预期 `QTEST-MODEL-M1`：4 个部件，4 张工单，completed 4，repaired 3，needs_rework 1，平均维修持续 42 小时。

真实结果：

| 型号 | 部件数 | 工单数 | completed | cancelled | repaired | needs_rework | irreparable | 平均维修持续小时 | needs_rework_ratio | irreparable_ratio |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `QTEST-MODEL-M1` | 4 | 4 | 4 | 0 | 3 | 1 | 0 | 42.0 | 0.25 | 0.0 |
| `QTEST-MODEL-M2` | 5 | 3 | 0 | 1 | 0 | 0 | 0 | `NULL` | `NULL` | `NULL` |
| `QTEST-MODEL-M3` | 2 | 1 | 1 | 0 | 0 | 0 | 1 | 24.0 | 0.0 | 1.0 |

`QTEST-MODEL-M2` 的比例为 `NULL` 是因为 completed 分母为 0。

### Q06 平均维修间隔

预期有效间隔样本数：1。

预期 `QTEST-MODEL-M1` 平均维修间隔：696 小时。

真实结果：有效间隔样本数 1，`QTEST-MODEL-M1` 平均维修间隔 696 小时。第一条 completed 维修没有前值，不计入间隔样本。

### Q07 更换频率排行

预期位置维度总更换次数：3。

真实结果：位置维度总更换次数 3。

`QTEST-AC-A / QTEST-A-LEFT` 更换 1 次，`QTEST-AC-A / QTEST-A-TAIL` 更换 1 次，`QTEST-AC-B / QTEST-B-ENG` 更换 1 次。型号维度字段为 `incoming_model_replacement_count`，含义是“作为新装入型号出现的更换次数”：`QTEST-MODEL-M1 = 2`，`QTEST-MODEL-M2 = 1`，`QTEST-MODEL-M3 = 0`。该指标不表示型号故障率、被拆下次数或真实可靠性。

### Q08 维修积压和风险清单

预期风险清单：`missing_order`、`open -> overdue`、`in_progress -> warning`。

真实结果：

| 部件 | backlog_type | age_hours | risk_category |
|---|---|---:|---|
| `QTEST-C-M1-REWORK` | `missing_order` | 3928 | `missing_order` |
| `QTEST-C-M2-OPEN` | `open` | 279 | `overdue` |
| `QTEST-C-M2-INPROG` | `in_progress` | 160 | `warning` |

阈值 `72/168` 小时是演示参数，不是行业标准。

等待起点局限：`missing_order.waiting_since` 当前优先使用最近 completed 维修时间，否则使用 `component.inbound_at`。该值是阶段 6 确定性演示的近似等待起点，不等于部件精确进入 `maintenance_pending` 的时间。当前 `3928` 小时只解释 QTEST fixture，不作为通用生产结论。

### Q09 退役分析

预期 `QTEST-MODEL-M3` 退役数：2，其中普通退役 1，不可修复退役 1。

真实结果：`QTEST-MODEL-M3` 有 2 条退役记录。

不可修复退役：1 条，日历服役 93 天，装机时长 0 小时，飞行时长 0 小时。

普通主动退役：1 条，日历服役 148 天，装机时长 672 小时，飞行时长 1 小时，达到设计寿命阈值。

### Q10 操作员业务责任统计

预期 inactive 操作员 `QTEST-OP-HISTORICAL` 仍保留 1 条历史安装责任。

真实结果：`QTEST-OP-HISTORICAL` 的 `is_active = 0`，仍保留 1 条历史安装责任。

主要统计：`QTEST-OP-MAINT` 维修工单责任 8 条，`QTEST-OP-INSTALL` 安装责任 7 条，`QTEST-OP-REMOVE` 拆卸责任 5 条，`QTEST-OP-APPROVE` 退役审批 2 条，`QTEST-OP-RELEASE` 解除待维修 1 条。

## 7. Verification 结果

执行 `database/23_phase6_query_verification.sql` 后，必须确认所有 `anomaly_count = 0`。

真实结果：全部 `anomaly_count = 0`。

覆盖检查包括：fixture 行数、NACA/airfoil 表不存在、Q01-Q10 关键结果、取消工单不生成伪时间线事件、`as_of_time` 后飞行排除、空结果行为、JOIN 去重、比例分母、窗口函数样本、风险阈值、退役时间概念和状态一致性审计。

重点严格检查已采用“目标数量 + 正确条件”双重判断，包括 Q01 summary、Q02 assembly、Q05 型号统计、Q06 样本、Q07 型号结果、Q08 风险清单、Q09 退役统计和 Q10 操作员统计，避免空结果假通过。

## 8. 正确性边界

本阶段 verification 显式检查：

```text
fixture 行数；
NACA 表未重新出现；
生命周期事件数和事件类型；
当前装配；
装机时长；
飞行统计边界；
JOIN 去重；
维修统计分母；
窗口函数样本数；
更换次数定义；
风险阈值；
退役时间概念；
操作员历史责任；
核心状态一致性。
```

## 9. 数据来源声明

阶段 6 数据来自规则驱动的确定性合成 `QTEST fixture`，不代表真实航空维修规律，不进行现实行业推断。

## 10. 范围声明

阶段 6 未修改正式库 `aviation_maintenance`，未修改性能库 `aviation_maintenance_perf`，未重新引入 NACA 或 airfoil 模块，未生成性能规模数据。

本轮完整重跑未出现 `PRECONDITION_FAILED` 或 `UNEXPECTED_ERROR`。未发现重复计数或空结果假通过。
