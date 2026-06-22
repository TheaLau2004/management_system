# 阶段 8.6：1 万级 demo 数据扩展与核心查询性能验证

本文档正文使用中文，数据库名、表名、字段名和状态枚举保留英文，以便与 SQL 和现有代码保持一致。

## 1. 阶段目标

本阶段在基础 `DEMO-*` 演示数据之后，追加一组统一使用 `DEMO-SCALE-*` 前缀的确定性合成数据，用于验证约 1 万条业务记录下的多表查询行为。工作范围仅包括规模化数据脚本、只读性能查询和执行说明，不修改前端、后端、表结构、触发器或存储过程。

本阶段不是教师要求的 1 万、10 万、100 万三级正式性能实验的替代品。三级实验仍应在独立性能数据库 `aviation_maintenance_perf` 中按统一口径完成，并至少验证一种真实优化方法；本阶段只为 demo 库提供 1 万级可解释样本和查询测量入口。

## 2. 数据规模设计

| 实体 | 新增数量 | 编号前缀或识别方式 |
| --- | ---: | --- |
| `aircraft` | 30 | `DEMO-SCALE-AC-*` |
| `component_model` | 40 | `DEMO-SCALE-MODEL-*` |
| `operator_user` | 20 | `DEMO-SCALE-OP-*` |
| `component` | 1,500 | `DEMO-SCALE-C-*` |
| `installation_record` | 2,500 | 通过 `DEMO-SCALE-C-*` 部件关联 |
| `maintenance_record` | 1,500 | 通过 `DEMO-SCALE-C-*` 部件关联 |
| `retirement_record` | 300 | 通过 `DEMO-SCALE-C-*` 部件关联 |
| `flight_log` | 4,500 | `DEMO-SCALE-FLT-*` |
| **合计** | **10,390** | 包含 20 名规模化操作员 |

安装记录中包含 1,900 条关闭记录和 600 条当前记录。部件 `0001`—`0400` 有两段关闭安装和一段当前安装，可展示跨飞机流转；其余部件按最终状态保留一段关闭历史或当前装配。

## 3. 状态与结果分布

部件状态设计如下：

| `component.current_status` | 数量 | 一致性依据 |
| --- | ---: | --- |
| `available` | 300 | 无当前安装、无活动工单、无退役记录 |
| `installed` | 600 | 每个部件恰有一条 `removed_at IS NULL` 的安装记录 |
| `maintenance_pending` | 200 | 100 个有 `open` 工单，100 个无活动工单 |
| `under_maintenance` | 100 | 每个部件恰有一张 `in_progress` 工单 |
| `retired` | 300 | 每个部件恰有一条 `retirement_record`，无活动安装或工单 |

维修工单状态预计为：`completed = 1000`、`cancelled = 300`、`open = 100`、`in_progress = 100`。已完成结果预计为：`repaired = 850`、`needs_rework = 50`、`irreparable = 100`。

`needs_rework` 不被当作终止业务链。50 张首次工单完成为 `needs_rework` 后，脚本另建 50 张 `rework` 工单并完成为 `repaired`。100 张 `irreparable` 工单与对应退役记录在同一个脚本事务中生成，并通过 `retirement_record.source_maintenance_id` 建立来源关系。

## 4. 数据来源与解释边界

所有 `DEMO-SCALE-*` 数据均由确定性公式生成，是课程项目使用的合成业务样本，不是真实航空运维记录，也不能用于适航、可靠性或故障率结论。

脚本按固定序号计算型号、飞机、位置、操作员和时间，因此同一份干净 demo 库会得到相同数量和相同业务分布。它不是无约束随机数据：每个编号都可追溯到明确的生成规则，便于复现查询结果和解释异常。

## 5. 不破坏快速填充样例的策略

`04_demo_scale_10k.sql` 不更新或删除已有 `DEMO-*` 数据，新增编号统一使用 `DEMO-SCALE-*`。固定的飞机、部件和 `OP-DEMO-001`—`OP-DEMO-006` 只用于前置存在性检查，不参与规模化数据写入。

脚本只接受两种状态：

1. 所有规模化实体数量均为 0，此时执行完整插入；
2. 所有规模化实体均已达到预期数量，此时跳过插入并重新输出检查结果。

若发现只生成了一部分数据，脚本故意报错并停止，要求从 `01_demo_reset.sql` 开始重建。由于核心历史表禁止物理删除，脚本不会绕过触发器清理半成品。

## 6. `04_demo_scale_10k.sql` 执行机制

脚本使用 MySQL 8.x 递归 CTE 生成 1—4500 的临时序列，并通过 `INSERT ... SELECT` 批量写入。执行期间仅临时设置现有生命周期过程使用的会话保护变量，以便按合法顺序完成状态迁移；不会删除、禁用或重建任何触发器。脚本结束前调用 `sp_phase4_reset_guards()` 恢复保护变量。

维修记录严格按 `open -> in_progress -> completed` 或 `open -> cancelled` 迁移，避免直接插入伪造终态。所有规模化写入位于同一事务中；使用默认遇错停止模式时，任一步失败都不应继续执行后续 SQL。

脚本末尾提供：

- 总表数量和 `DEMO-SCALE-*` 单独数量；
- 五种部件状态分布；
- 维修状态与结果分布；
- 当前安装冲突、位置占用冲突和时间倒置检查；
- `installed`、`available`、`under_maintenance`、`retired` 状态一致性检查；
- 七个主要规模指标的 `OK/MISMATCH` 自动判定。

## 7. `05_demo_perf_queries.sql` 查询清单

| 查询 | 业务问题 | 主要表 | 测量重点 |
| --- | --- | --- | --- |
| Query 1 | 单个部件完整生命周期追溯 | `component`、`component_model`、安装、维修、飞行、退役、操作员 | 多个事件分支合并、单部件索引定位 |
| Query 2 | 指定时间段内的起止状态和事件 | 安装、维修、飞行、退役 | 时间过滤、区间连接、窗口聚合 |
| Query 3 | 某架飞机当前装配清单 | 飞机、安装、部件、型号 | 当前安装过滤和连接返回行数 |
| Query 4 | 部件飞行次数与累计小时 | 部件、安装、飞行 | `aircraft_id + installation interval` 区间推导 |
| Query 5 | 按型号和类别的维修统计 | 型号、部件、维修 | 条件聚合和维修耗时计算 |
| Query 6 | 退役原因及来源统计 | 退役、部件、型号 | 普通退役与不可修复来源退役分组 |

`flight_log` 不保存 `component_id`。Query 1、2、4 均使用以下业务条件推导部件飞行经历：

```sql
ir.aircraft_id = fl.aircraft_id
AND ir.installed_at <= fl.takeoff_time
AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
```

这保证只统计被安装区间完整覆盖的飞行，而不是把飞机全部历史飞行错误地算给部件。

## 8. 执行顺序

基础 seed 的冻结验证器 `03_demo_verify.sql` 含有基础数据的精确总数预期。扩展 10,390 条记录后再运行它，数量项会按设计显示 `MISMATCH`，因此本阶段采用以下顺序：

1. `01_demo_reset.sql`；
2. `01a_demo_schema.sql`；
3. `02_demo_seed.sql`；
4. `03_demo_verify.sql`，确认基础快速填充样例全部通过；
5. `04_demo_scale_10k.sql`，由脚本末尾检查扩展后的规模与一致性；
6. `05_demo_perf_queries.sql`，保存执行计划和实际查询结果。

不得使用 `mysql --force`。若 `04` 中途失败，应保留首次错误并从重置开始完整重建，不得从失败行续跑。

## 9. 性能结果记录方法

`EXPLAIN ANALYZE` 会实际执行查询并返回估算成本、实际首行/总耗时、实际行数和循环次数；紧随其后的普通 `SELECT` 用于核对业务结果。执行时至少记录：

- MySQL 具体版本、操作系统、CPU、内存和存储；
- 各相关表总记录数与 `DEMO-SCALE-*` 记录数；
- 完整 SQL 和参数；
- 是否预热以及可能的缓存影响；
- 首次执行耗时；
- 多次执行的平均值或中位数、最快值和最慢值；
- `EXPLAIN ANALYZE` 输出、所用索引、扫描行数和返回行数；
- 每次改动的唯一主要变量；
- 优化前后结果是否一致。

建议每条查询先记录一次首次执行，再在不改参数的情况下重复至少 5 次，报告中使用中位数并同时保留最小值和最大值。不得只挑选最快一次作为结论。

可以在 PowerShell 中保存原始输出：

```powershell
cd C:\management_system
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/05_demo_perf_queries.sql" |
  Tee-Object -FilePath docs/phase8.6-perf-result.txt
```

本轮未执行 SQL，因此本文档不填写任何毫秒数，也不声称某个索引或查询改写已经提升性能。实际优化结论必须由优化前后耗时和执行计划共同证明。

## 10. 已知边界与后续工作

- 本数据集约 1 万条，只验证 demo 规模下的核心查询，不代表高并发压力测试；
- `03_demo_verify.sql` 是基础 seed 精确数量验证器，扩展后的验收以 `04` 末尾检查为准；
- 若前端页面当前一次性拉取全部部件或飞行记录，1 万级数据可能暴露分页需求；本阶段只记录风险，不修改前端；
- 正式三级性能实验仍需在 `aviation_maintenance_perf` 中分别构建 1 万、10 万、100 万统一口径数据，完整重跑相同查询；
- 正式实验至少实施并验证一种优化方法，并保留优化前后结果一致性证据。
