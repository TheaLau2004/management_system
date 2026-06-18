# 阶段 6 复杂业务查询设计

本文档正文使用中文，数据库表名、字段名、过程名和状态枚举采用英文，以便与后续 SQL、FastAPI 和报告保持一致。

## 1. 总体原则

阶段 6 查询基于九张核心表，不修改阶段 3-5 已验收的 schema、触发器、存储过程或业务规则。查询只面向 `aviation_maintenance_stage4_test` 中的 `QTEST fixture`，用于验证复杂业务查询正确性。

所有统计使用固定测试参数：

```text
component_no = QTEST-C-M1-MULTI
aircraft_no = QTEST-AC-A
query_start = 2026-01-01 00:00:00
query_end = 2026-06-01 00:00:00
as_of_time = 2026-08-01 00:00:00
warning_threshold_hours = 72
overdue_threshold_hours = 168
```

`as_of_time` 表示查询统计截止时刻，不是浏览器或本地电脑时间。阶段 6 使用固定值是为了保证验收可重复；未来生产环境应由 FastAPI 显式传入查询时刻，通常可使用服务器当前时间，也可以传入历史时刻执行“截至某时点”的查询。

所有 `installation_duration`、`current_installation` 相关统计均以 `as_of_time` 为时间截断边界。closed 安装时长按实际 `removed_at` 截止，active 安装时长按 `as_of_time` 截止，total 安装时长由 closed 与 active 两部分相加，不隐含跨越 `as_of_time` 的未来时间。

后续 FastAPI 应使用参数绑定，不拼接 SQL 字符串。

## 2. Q01 部件完整生命周期时间线

业务问题：给定 `component_no`，展示部件从入库、安装、拆卸、维修、解除待维修到退役的完整历史。

涉及表：`component`、`component_model`、`installation_record`、`aircraft`、`maintenance_record`、`maintenance_release_record`、`retirement_record`、`operator_user`、`flight_log`。

JOIN 路径：以 `component.component_id` 为主线，分别连接安装、维修、解除待维修和退役记录。安装记录拆为 `INSTALL` 与 `REMOVE` 两类事件。

时间口径：所有事件统一输出 `event_time`；维修事件只输出真实存在的 created、started、completed 事件。当前 schema 没有 `cancelled_at`，因此取消工单不生成 `MAINTENANCE_CANCELLED` 时间线事件，不能用 `sent_at` 伪造取消发生时刻。

取消工单展示口径：`status='cancelled'` 和 `cancel_reason` 可在维修工单明细或摘要中展示，并明确“取消准确时间未记录”。

统一规则：cancelled 工单仅以 `status` 和 `cancel_reason` 表达，不参与生命周期时间线事件建模，不生成 `MAINTENANCE_CANCELLED` 时间线事件，不推导取消时间，仅作为状态维度存在。

去重口径：生命周期事件本身不与飞行事实表混合 JOIN；摘要中的飞行统计使用 `COUNT(DISTINCT flight_id)`。

答辩价值：直接证明系统不仅记录当前状态，还能追溯完整生命周期历史。

后续索引候选：`PHASE7_INDEX_CANDIDATE`：`installation_record(component_id, installed_at, removed_at)`、`maintenance_record(component_id, created_at)`。

## 3. Q02 飞机当前装配清单

业务问题：给定 `aircraft_no`，查看该飞机当前每个位置安装了哪个部件，以及当前安装区间和生命周期飞行使用情况。

涉及表：`aircraft`、`installation_record`、`component`、`component_model`、`flight_log`。

时间口径：当前装配只取 `removed_at IS NULL` 且 `installed_at <= as_of_time`。当前装机持续时间使用固定 `as_of_time`，不得产生负数。

聚合口径：分别计算 `current_installation_flight_hours` 和 `lifetime_flight_hours`，避免把当前安装区间飞行时长与部件全生命周期飞行时长混为一谈。两个指标都只统计截至同一 `as_of_time` 已完成的飞行。

空结果：如果飞机没有当前装配，则返回 0 行。

后续索引候选：`PHASE7_INDEX_CANDIDATE`：`installation_record(aircraft_id, removed_at, position_code)`。

## 4. Q03 部件累计装机时长

业务问题：统计每个 QTEST 部件的历史安装次数、closed 安装时长、active 安装时长和累计装机时长。

涉及表：`component`、`component_model`、`installation_record`、`aircraft`。

时间口径：closed 安装使用 `removed_at - installed_at`；active 安装使用 `as_of_time - installed_at`。从未安装的部件显示 0。

去重口径：只聚合 `installation_record`，不与维修或飞行事实表混合 JOIN。

答辩价值：说明“装机时间”和“飞行使用时间”是两个不同概念。

## 5. Q04 部件飞行使用统计

业务问题：统计某部件在给定查询区间内实际经历的飞行次数和累计飞行时长。

涉及表：`component`、`installation_record`、`aircraft`、`flight_log`。

时间口径：飞行必须完整落入查询区间 `[query_start, query_end)`，且完整落入部件安装区间 `[installed_at, removed_at)` 或 active 安装区间。

核心条件：

```sql
fl.aircraft_id = ir.aircraft_id
AND ir.installed_at <= fl.takeoff_time
AND (ir.removed_at IS NULL OR fl.landing_time <= ir.removed_at)
AND @q_start <= fl.takeoff_time
AND fl.landing_time <= @q_end
```

去重口径：使用 `DISTINCT flight_id`，防止 JOIN 膨胀导致同一飞行重复计数。

答辩价值：解释为什么不能只按 `aircraft_id` 把飞机所有飞行都算给部件。

## 6. Q05 部件型号维修统计

业务问题：按型号统计部件数量、维修工单数、完成数、取消数、维修结果分布、平均维修持续时间和比例。

涉及表：`component_model`、`component`、`maintenance_record`。

聚合口径：先分别聚合 `component` 和 `maintenance_record`，再按 `model_id` JOIN，避免把 `installation_record` 混入同一事实 JOIN 后造成行数膨胀。

比例口径：`needs_rework_ratio = needs_rework_count / completed_count`，`irreparable_ratio = irreparable_count / completed_count`。分母为 0 时返回 `NULL`，不伪造 0%。

样本边界：统计结果只描述 QTEST 合成样本，不代表真实型号可靠性。

## 7. Q06 平均维修间隔

业务问题：计算同一部件相邻两次 `completed` 维修之间的时间间隔，并按型号求平均。

涉及表：`component`、`component_model`、`maintenance_record`。

窗口函数：使用 `LAG(completed_at) OVER (PARTITION BY component_id ORDER BY completed_at, maintenance_id)`。

样本口径：第一条 completed 维修没有前值，不计入维修间隔样本；`open`、`in_progress`、`cancelled` 不参与。

解释边界：维修间隔不等于维修持续时间，也不代表真实可靠性指标。

## 8. Q07 更换频率排行

业务问题：按飞机位置统计更换次数，并按新装入部件的型号统计“作为新装入型号出现的更换次数”。

涉及表：`installation_record`、`aircraft`、`component`、`component_model`。

定义：同一 `aircraft_id + position_code` 按 `installed_at` 排序，第一条安装不算更换，后续安装均计为该位置的一次部件更换。若上一条 `removed_at = 当前 installed_at`，同时计入 `immediate_replacement_count`。

型号维度字段：`incoming_model_replacement_count`，中文含义为“作为新装入型号出现的更换次数”。它统计的是位置发生后续安装时，新装入部件所属型号出现的次数，不表示型号故障率、型号被拆下次数或真实可靠性。

窗口函数：使用 `ROW_NUMBER()`、`LAG()` 和 `DENSE_RANK()`。

答辩价值：明确“安装次数”不等于“更换次数”。

## 9. Q08 维修积压和风险清单

业务问题：找出 `maintenance_pending` 但无活动工单、`open` 工单和 `in_progress` 工单，并按演示阈值分类风险。

涉及表：`component`、`component_model`、`maintenance_record`、`operator_user`。

阈值口径：`warning_threshold_hours = 72`，`overdue_threshold_hours = 168`，只是演示参数，不是行业标准。

风险类别：`missing_order`、`normal`、`warning`、`overdue`。

等待起点局限：`missing_order.waiting_since` 当前优先使用最近 completed 维修时间，否则使用 `component.inbound_at`。该值是阶段 6 为确定性演示设计的近似等待起点，不等于部件精确进入 `maintenance_pending` 的时间。

生产改进方向：如果部件因拆卸进入 `maintenance_pending`，精确等待起点可能应取最近拆卸时间；如果因 `needs_rework` 进入 `maintenance_pending`，可取对应维修完成时间。当前 schema 没有统一的状态进入时间字段，后续生产级风险分析可综合最近拆卸、`needs_rework` 完成事件或新增状态历史记录。

答辩价值：体现查询可以服务业务管理，而不只是查当前状态。

## 10. Q09 退役分析

业务问题：按型号和退役原因统计普通退役、不可修复退役、日历服役周期、装机时长、飞行时长和设计寿命达成情况。

涉及表：`component`、`component_model`、`retirement_record`、`maintenance_record`、`installation_record`、`flight_log`。

时间概念必须区分：

```text
calendar_service_duration：从 inbound_at 到 retired_at 的日历时间；
installation_duration：部件处于安装区间的累计时间；
flight_usage_duration：部件实际经历的飞行时长。
```

解释边界：退役原因分布只描述 QTEST 合成数据，不推断真实航空退役规律。

## 11. Q10 操作员业务责任统计

业务问题：按操作员统计安装、拆卸、维修工单责任、解除待维修和退役审批次数。

涉及表：`operator_user`、`installation_record`、`maintenance_record`、`maintenance_release_record`、`retirement_record`。

schema 限制：`maintenance_record.responsible_by` 表示维修工单负责人，不能严格证明谁实际执行了开始维修或完成维修动作。因此报告中只能称为“维修工单责任数量”，不能写成“维修完成操作人次数”。

历史规则：即使 `operator_user.is_active = 0`，其历史责任记录仍应保留并可统计。

## 12. 进入后续 API 的边界

阶段 6 只完成 SQL 查询设计和正确性验证。后续 FastAPI 封装时应复用这些查询口径，并使用参数绑定、分页和统一 JSON 响应；不得在接口层改变数据库事实口径。

## 13. 进入性能阶段的边界

阶段 6 不生成 1 万、10 万、100 万数据，不做耗时结论，不做 `EXPLAIN ANALYZE` 对比，不创建性能索引。本文列出的 `PHASE7_INDEX_CANDIDATE` 仅作为后续性能阶段的候选，不表示当前已验证其性能收益。
