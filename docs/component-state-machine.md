# 部件状态机设计

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与后续代码和 SQL 保持一致。

## 文档目的

本文档定义 `component`（部件实例）的生命周期状态机。它是阶段 1 的业务设计文档，不创建数据库表，不编写建表脚本，不开发 FastAPI 接口，也不开发 Vue 页面。

## 设计原则

部件状态机描述一个物理部件实例的当前业务状态。

`component.current_status` 是部件当前业务状态的直接记录；`installation_record`、`maintenance_record` 和 `retirement_record` 是对应安装、维修和退役业务事件及历史的权威记录。当前状态与历史事件必须在同一事务中同步维护。任何冲突都表示数据一致性遭到破坏，系统不能简单长期容忍这种冲突。

必须区分：

- “现在处于什么状态”：主要读取 `component.current_status`。
- “过去发生过什么”：读取安装、维修、退役等历史记录。
- 当前状态变化必须由对应业务事务触发。
- 普通用户或普通接口不得脱离业务流程随意直接修改 `current_status`。
- 状态与历史记录冲突时，应触发一致性检查、报错或管理员纠正流程。

本项目不设置：

- `in_stock`：成功入库后直接进入 `available`。
- `scrap_pending`：不可修复时通过完整退役事务直接进入 `retired`。
- `removed`：拆卸是关闭 `installation_record` 的业务事件，不是部件状态。

## 状态总览

修订后的部件状态枚举只有以下 5 个：

```text
available
installed
maintenance_pending
under_maintenance
retired
```

| 状态枚举 | 中文名称 | 含义 | 可以从哪些状态进入 | 可以转向哪些状态 | 禁止的操作 | 简单业务示例 |
|---|---|---|---|---|---|---|
| `available` | 可用 | 当前未安装、未维修、未退役，可以安装 | 新部件入库、`installed` 正常拆卸、`under_maintenance` 完成维修且 `repaired`、`maintenance_pending` 经独立“解除待维修/恢复可用”操作 | `installed`、`maintenance_pending`、`retired` | 已存在当前有效安装记录时不得再次安装；已退役部件不得回到该状态 | 新部件成功入库后直接为 `available`，可被安装到飞机 |
| `installed` | 已安装 | 当前存在有效安装记录 | `available` 安装成功 | `available`、`maintenance_pending` | 不得直接普通维修；不得直接退役；不得再次安装到另一架飞机 | 部件安装到飞机 A 后进入 `installed` |
| `maintenance_pending` | 待维修 | 当前未安装，已确定需要维修或等待维修 | `installed` 因维修需要拆卸、`available` 确认需要维修、`under_maintenance` 完成但 `needs_rework`、取消 `open` 工单后仍保持该状态 | `under_maintenance`、`available`、`retired` | 不得安装；不得通过取消工单自动伪装为可用 | 故障部件从飞机上拆下后等待维修 |
| `under_maintenance` | 维修中 | 存在正在执行的维修工单 | `maintenance_pending` 的工单从 `open` 开始维修为 `in_progress` | `available`、`maintenance_pending`、`retired` | 不得安装；不得重复开始另一个普通维修工单 | 维修人员开始处理待维修部件 |
| `retired` | 已退役 | 已完成退役流程，终态 | `available`、`maintenance_pending`、`under_maintenance` 经正式退役事务进入 | 无 | 不得新建安装记录；不得新建维修工单；不得与退役后飞行建立使用关联 | 部件达到寿命上限或不可修复，经审批退役 |

## 核心状态流转

新部件入库：

```text
新部件入库
→ available
```

安装：

```text
available
→ 安装
→ installed
```

正常拆卸：

```text
installed
→ 正常拆卸
→ available
```

因维修需要拆卸：

```text
installed
→ 因维修需要拆卸
→ maintenance_pending
```

未安装部件确认需要维修：

```text
available
→ 确认需要维修
→ maintenance_pending
```

开始维修：

```text
maintenance_pending
→ 创建维修工单 open
→ 开始维修 in_progress
→ under_maintenance
```

维修成功：

```text
under_maintenance
→ completed + repaired
→ available
```

需要返修：

```text
under_maintenance
→ completed + needs_rework
→ maintenance_pending
→ 后续创建新返修工单
```

不可修复并退役：

```text
under_maintenance
→ completed + irreparable
→ 同一事务执行退役
→ retired
```

主动退役：

```text
available 或 maintenance_pending
→ 正式退役事务
→ retired
```

达到设计寿命后的主动退役：

```text
available
→ 达到寿命上限并执行正式退役
→ retired
```

如果寿命到期时部件仍为 `installed`，不得直接退役，必须先拆卸：

```text
installed
→ 先拆卸
→ available 或 maintenance_pending
→ 正式退役
→ retired
```

解除待维修 / 恢复可用：

```text
maintenance_pending
→ 经检查确认无需维修
→ available
```

该操作独立于维修工单取消，后续至少应记录操作时间、责任人、恢复原因或检查结论。

退役时处理活动维修工单：

```text
maintenance_pending + 存在 open 工单
→ 同一事务取消 open 工单并记录取消原因
→ 写入 retirement_record
→ retired
```

如果部件存在 `in_progress` 工单，不允许普通主动退役，只能通过：

```text
in_progress
→ completed + irreparable
→ 同一事务执行退役
→ retired
```

## 禁止的状态转换和操作

| 起始状态 | 禁止目标或操作 | 禁止原因 |
|---|---|---|
| `retired` | 任意非 `retired` 状态 | 退役是终态 |
| `installed` | `under_maintenance` | 普通维修必须先拆卸 |
| `installed` | `retired` | 正在安装的部件不能直接退役，必须先拆卸 |
| `available` | `installed`，但部件已有当前有效安装记录 | 同一部件同一时刻只能安装在一架飞机上 |
| `maintenance_pending` | `installed` | 待维修部件不可安装 |
| `under_maintenance` | `installed` | 维修中部件不可安装 |
| `retired` | 新建安装记录 | 已退役部件不得再次安装 |
| `retired` | 新建维修工单 | 已退役部件不得再进入普通维修 |
| 任意状态 | 覆盖旧安装、维修、退役历史 | 历史记录必须保留，不得伪造当前状态 |

## 状态图

```mermaid
stateDiagram-v2
    [*] --> available: inbound

    available --> installed: install
    installed --> available: remove_no_repair
    installed --> maintenance_pending: remove_for_repair

    available --> maintenance_pending: mark_needs_maintenance
    maintenance_pending --> under_maintenance: start_maintenance
    maintenance_pending --> available: release_maintenance_pending

    under_maintenance --> available: completed_repaired
    under_maintenance --> maintenance_pending: completed_needs_rework
    under_maintenance --> retired: completed_irreparable_and_retire

    available --> retired: retire
    maintenance_pending --> retired: retire
    retired --> [*]
```

## 安装记录合法分类与非法数据规则

`installation_record` 的 active（当前有效）和 closed（已关闭）是根据 `removed_at` 推导出的合法记录分类，不一定需要独立的数据库状态字段。`invalid` 不是可以保存的业务状态，而是必须被拒绝的非法数据。

| 合法分类 | 推导条件 | 含义 |
|---|---|
| active（当前有效） | `removed_at` 为空 | 当前仍安装 |
| closed（已关闭） | `removed_at` 不为空，且 `removed_at` 晚于 `installed_at` | 已完成拆卸 |

规则：

- 一个部件最多只能有一条 active 安装记录。
- 同一部件不能有重叠的历史安装区间。
- [ASSUMPTION] 同一飞机同一位置不能有重叠的安装区间。
- 关闭安装记录时必须记录拆卸时间、拆卸原因和拆卸责任人。
- 已关闭记录不能重复关闭。
- `removed` 不作为部件状态；拆卸完成后根据原因转为 `available` 或 `maintenance_pending`。

以下情况属于非法数据，数据库或事务应拒绝，不应保存为 `invalid` 状态：

- `removed_at` 不为空且不晚于 `installed_at`；
- 同一部件安装区间重叠；
- 同一飞机同一位置安装区间重叠；
- 一个部件同时存在多条当前有效安装记录；
- 已关闭安装记录被重复关闭。

本阶段不决定是否设置安装记录状态字段。优先表达为由时间字段推导。

## 半开区间 `[start, end)` 说明

半开区间 `[start, end)` 表示包含开始时间，不包含结束时间。

示例：

- 安装区间 `[2026-06-01 08:00, 2026-06-10 12:00)` 表示部件从 6 月 1 日 08:00 开始有效，到 6 月 10 日 12:00 之前有效。
- 另一个部件在 `2026-06-10 12:00` 开始安装，不算重叠。
- 如果另一个安装区间从 `2026-06-09 09:00` 开始，就与前一条记录重叠。

## 维修工单状态和维修结果

维修工单状态和维修结果是两个不同维度。

### 维修工单状态

| 工单状态 | 中文含义 | 说明 |
|---|---|---|
| `open` | 已创建 | 工单已经创建，尚未开始实际维修 |
| `in_progress` | 维修中 | 正在维修 |
| `completed` | 已完成 | 本次维修工单已经结束并形成结果 |
| `cancelled` | 已取消 | 工单在符合规则的情况下被取消 |

### 维修结果

| 维修结果 | 中文含义 | 说明 |
|---|---|---|
| `repaired` | 维修成功 | 部件恢复可用 |
| `needs_rework` | 需要返修 | 本次工单结束，但部件仍需新建返修工单 |
| `irreparable` | 不可修复 | 必须在同一事务中执行退役 |

### 约束规则

- 工单为 `open` 或 `in_progress` 时，维修结果应为空。
- 工单只有进入 `completed` 后，维修结果才允许填写。
- `cancelled` 工单不得填写正常维修结果。
- 维修结果和工单状态不能使用同一个字段表示。

### 活动维修工单唯一性

同一个部件在同一时刻最多只能存在一张活动维修工单。

活动维修工单定义为：

- `open`
- `in_progress`

以下工单不属于活动工单：

- `completed`
- `cancelled`

示例：

```text
部件 CMP-0001 已经存在一张 open 工单，
此时不能再创建第二张 open 或 in_progress 工单。
```

阶段 1 只记录该业务规则，不决定后续使用索引、触发器还是事务实现。

### 取消规则

[ASSUMPTION] 本项目采用以下取消规则：

- `open` 工单允许取消。
- `in_progress` 工单原则上不允许直接取消，必须完成维修，或由受控管理员异常处理。
- `completed` 工单不能取消。
- `cancelled` 为终止状态，不能再次开始。
- 取消 `open` 工单后，部件默认保持 `maintenance_pending`，不得因为工单取消而自动恢复为 `available`。
- 不得仅通过取消工单自动掩盖已经存在的故障事实。

取消流程：

```text
maintenance_pending
→ 创建维修工单 open
→ 取消工单 cancelled
→ component.current_status 仍为 maintenance_pending
```

如需恢复可用，必须执行独立的“解除待维修/恢复可用”业务操作。

### 退役时的活动维修工单处理

退役完成后，一个部件不得遗留任何活动维修工单。

存在 `open` 工单时的主动退役：

- 如果部件处于 `maintenance_pending`，且存在一张 `open` 工单，主动退役必须在同一事务中完成。
- 事务内先将 `open` 工单改为 `cancelled`。
- 必须记录工单取消原因。
- 然后写入 `retirement_record`。
- 最后将 `component.current_status` 更新为 `retired`。
- 如果退役事务失败，工单取消也必须回滚。

存在 `in_progress` 工单时的退役：

- 如果维修工单已经是 `in_progress`，不得通过普通主动退役流程直接退役。
- `in_progress` 工单不能先取消再直接退役。
- 正在维修的部件必须形成维修结果。
- 只有结果为 `irreparable` 时，才执行不可修复退役事务。

无活动工单时的主动退役：

- `available` 部件可以直接执行正式退役事务。
- `maintenance_pending` 且没有 `open` 或 `in_progress` 工单的部件，可以直接执行正式退役事务。

## 不可修复退役事务的一致性要求

当维修结果为 `irreparable` 时，不允许只把工单写成不可修复却不产生退役记录。

必须在同一事务中完成：

- 当前维修工单状态变为 `completed`；
- 当前维修结果写为 `irreparable`；
- 写入 `retirement_record`；
- 记录退役时间；
- 记录退役原因；
- 记录审批责任人；
- 将 `component.current_status` 更新为 `retired`。

如果缺少退役原因、审批人或其他必需信息，应拒绝整个不可修复退役事务。

## 飞行和安装区间关联规则

飞行使用不能只按飞机和部件简单关联。

必须同时判断：

- `flight_log` 的飞机与 `installation_record` 的飞机相同；
- 飞行区间被部件安装区间完整覆盖。

区间约定：

- 安装区间：`[installed_at, removed_at)`。
- 飞行区间：`[takeoff_time, landing_time)`。

精确判断条件：

```text
installed_at <= takeoff_time
AND
(
    removed_at IS NULL
    OR landing_time <= removed_at
)
```

合法覆盖示例：

```text
安装区间：[08:00, 12:00)
飞行区间：[10:00, 12:00)
```

该飞行计入，因为飞行结束时刻 `12:00` 不属于飞行区间，也不超过拆卸边界。

非法冲突示例：

```text
安装区间：[08:00, 11:00)
飞行区间：[10:00, 12:00)
```

该飞行不能计入，并应标记为异常数据，因为安装记录表示部件在飞行结束前已被拆卸。

业务假设：

- 飞行期间原则上不允许更换部件。

## 飞行时长和累计时长

本项目当前决定：

- `flight_hours` 不作为用户手工填写或独立持久化的业务事实字段。
- 飞行时长查询时根据 `takeoff_time` 和 `landing_time` 计算。
- `component.total_flight_hours` 暂不保存。
- 部件累计飞行时长通过 `flight_log` 与 `installation_record` 的时间区间关联查询得到。

原因：

- 避免起飞时间、降落时间和手工飞行时长出现矛盾。
- 避免累计值与历史记录产生双重事实来源。
- 项目重点是利用数据库查询进行生命周期和使用统计。

扩展：

- 如果后续性能实验能够证明实时统计成为明确瓶颈，可以再评估汇总表或缓存字段。
- 汇总表或缓存字段必须说明一致性维护成本，并通过实验验证。

## 达到设计寿命后的退役判定

部件是否达到设计寿命，应通过部件累计飞行使用时长与 `component_model` 中的设计寿命进行比较。建议使用的概念名称为 `component_model.design_life_hours`，但阶段 1 不提前确定最终字段名。

累计飞行时长仍然通过 `flight_log` 与 `installation_record` 的时间区间关联查询得到，不保存 `component.total_flight_hours` 作为当前阶段的独立事实字段。

寿命判定逻辑：

```text
累计飞行时长 >= 型号设计寿命
→ 部件达到或超过寿命上限
→ 可以执行正式退役事务
```

说明：

- 达到寿命上限不等于数据库自动静默修改状态。
- 本项目默认通过查询、提醒或业务校验发现寿命到期。
- 最终仍需执行正式退役事务，写入 `retirement_record`，记录时间、原因和审批责任人。
- 退役原因可记录为“达到设计寿命上限”。
- 当前不要求自动退役。

## 时间合理性规则

对于已经结束的安装、飞行和维修记录，结束时间必须严格晚于开始时间；尚未结束的记录允许结束时间为空。

安装记录：

- `removed_at` 为空表示当前仍在安装。
- 如果已经拆卸，必须满足 `removed_at > installed_at`。
- 不允许 `removed_at = installed_at`。
- 不允许 `removed_at < installed_at`。

飞行记录：

- 必须满足 `landing_time > takeoff_time`。
- 不允许零时长飞行。

维修记录：

- 如果维修尚未开始或尚未完成，相应结束时间可以为空。
- 如果维修已经完成，必须满足 `completed_at > started_at`。
- 如果后续字段名称不同，也必须保持“完成时间严格晚于开始时间”的语义。

退役时间：

- 不早于部件入库时间。
- 不早于该部件已发生的相关安装、拆卸、维修活动时间。
- 不得早于正在关闭的业务事件时间。

## 事实来源与当前状态

| 数据项 | 作用 | 地位 |
|---|---|---|
| `component.current_status` | 表示部件现在处于什么状态 | 当前业务状态的直接记录 |
| `installation_record` | 安装和拆卸历史 | 安装业务事件及历史的权威记录 |
| `maintenance_record` | 维修工单、维修过程和维修结果 | 维修业务事件及历史的权威记录 |
| `retirement_record` | 退役原因、时间和审批责任人 | 退役业务事件及历史的权威记录 |
| `flight_log` | 飞机飞行使用记录 | 飞行事件记录，结合安装区间计算部件使用情况 |

说明：

- 当前状态和历史记录必须同步维护。
- 不允许普通接口直接修改 `current_status` 来绕过安装、维修、退役流程。
- 出现状态与历史冲突时，应触发一致性检查、报错或管理员纠正流程。

## 后续阶段需要检查的状态漂移问题

后续测试应检查以下不一致情况：

- 部件状态是 `installed`，但没有 active 安装记录。
- 部件有 active 安装记录，但状态不是 `installed`。
- 部件有退役记录，但状态不是 `retired`。
- 部件状态是 `retired`，但没有退役记录。
- 部件状态是 `retired`，但仍存在 `open` 维修工单。
- 部件状态是 `retired`，但仍存在 `in_progress` 维修工单。
- 部件状态是 `under_maintenance`，但没有 `in_progress` 维修工单。
- 维修工单已完成，但部件仍为 `under_maintenance`。
- 同一部件存在重叠安装区间。
- 同一飞机同一位置存在重叠安装区间。
- 飞行时间区间不合理。
- 飞行时间和安装/拆卸时间冲突。

## 阶段 2 前检查清单

进入概念设计和逻辑设计前，应确认模型能够支持：

- 部件型号和部件实例分离。
- 状态枚举仅包含 `available`、`installed`、`maintenance_pending`、`under_maintenance`、`retired`。
- 新部件入库后直接进入 `available`。
- 安装责任人和拆卸责任人分离。
- 安装历史用时间区间表达。
- 当前唯一和历史区间不重叠都能被设计出来。
- 维修工单状态和维修结果分离。
- 同一部件最多一张活动维修工单。
- 退役完成后不得遗留 `open` 或 `in_progress` 活动维修工单。
- `needs_rework` 必须新建返修工单，不复用旧工单。
- `irreparable` 必须在同一事务中执行退役。
- 取消 `open` 工单后部件仍保持 `maintenance_pending`，恢复为 `available` 必须通过独立业务操作。
- `removed` 不作为部件状态。
- 安装记录的 active/closed 由时间字段推导，非法数据不得保存为 `invalid` 状态。
- `is_retired` 不作为独立事实字段。
- 飞行使用按安装区间计算。
- 不保存 `flight_hours` 和 `component.total_flight_hours` 作为业务事实字段。
- 达到设计寿命后可执行正式退役事务，但不自动静默退役。
- 已结束安装、飞行和维修记录的结束时间必须严格晚于开始时间。
- 性能测试数据与正式业务数据隔离。
