# 阶段 2：逻辑结构设计

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与后续代码和 SQL 保持一致。

本文档是阶段 2 的逻辑设计说明，不是可执行 SQL。字段类型、唯一性、可空性和约束均用于指导后续 DDL 设计；阶段 2 不创建业务表、不编写 DDL、不修改数据库。

## 1. 设计依据和边界

### 1.1 设计依据

本阶段以阶段 1 已冻结文档为最高优先级：

1. `docs/requirements-traceability.md`
2. `docs/business-assumptions.md`
3. `docs/component-state-machine.md`
4. `项目1-航空部件生命周期与维修管理系统.pdf`
5. 教师补充实践要求截图
6. 课程提供的 NACA 数据说明和实际数据文件

### 1.2 本阶段边界

本阶段只完成概念设计和逻辑设计：

- 明确核心实体、NACA 支撑实体及其关系。
- 明确主键、外键、基数、可空性、唯一性和状态字段设计。
- 明确生命周期追溯、安装区间、维修工单、退役记录和飞行统计的事实来源。
- 明确哪些规则后续应由数据库约束、触发器、事务或应用层校验实现。

本阶段不做以下工作：

- 不创建业务表。
- 不编写 SQL DDL。
- 不创建触发器、存储过程或视图。
- 不修改 MySQL 数据库。
- 不开发 FastAPI 或 Vue。
- 不导入 NACA 数据。
- 不生成性能测试数据。

### 1.3 与阶段 1 的一致性声明

本设计保持阶段 1 已确认的五个部件状态不变：

- `available`（可用）
- `installed`（已安装）
- `maintenance_pending`（待维修）
- `under_maintenance`（维修中）
- `retired`（已退役）

以下值不作为 `component.current_status`：

- `in_stock`
- `scrap_pending`
- `removed`
- `invalid`
- `voided`
- `inactive`

`component.current_status` 是部件当前业务状态的直接记录。`installation_record`、`maintenance_record`、`retirement_record` 分别是安装、维修、退役业务事件及历史的权威记录。当前状态与对应历史记录必须在同一业务事务中同步维护，不能由普通接口随意直接修改，也不能替代安装、维修和退役历史。如果当前状态与历史记录冲突，应视为严重数据一致性错误。

## 2. 核心生命周期实体

### 2.1 `aircraft`：飞机

`aircraft` 表示可以安装部件并产生飞行记录的飞机实体。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `aircraft_id` |
| 业务唯一键 | `aircraft_no` |
| 主要字段 | `aircraft_no`、`aircraft_model`、`service_status`、`created_at` |
| 主要关系 | 一架飞机可以有多条 `installation_record`；一架飞机可以有多条 `flight_log` |
| 删除策略 | 有历史安装或飞行记录的飞机不得物理删除；停用、停场或退役后的飞机仍保留历史 |

`service_status` 表示飞机自身的业务服役状态，不等同于部件生命周期状态。阶段 2 暂不冻结最终枚举，但可用于表达类似 `in_service`（在役）、`grounded`（停场/停飞）、`retired`（飞机退役）等候选含义。后续是否允许某架飞机继续产生新的安装或飞行记录，应由 `service_status` 相关业务规则控制；本项目不再为飞机另设启停字段形成第二套状态来源。

### 2.2 `component_model`：部件型号

`component_model` 表示部件的型号定义和设计参数。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `model_id` |
| 业务唯一键 | `model_code` |
| 主要字段 | `model_code`、`model_name`、`category`、`design_life_hours`、`maintenance_interval_hours`、`description` |
| 主要关系 | 一个型号可以对应多个 `component`；一个型号可以通过 `component_model_airfoil` 关联零个或多个 `airfoil` |
| NACA 关系 | 只有适用的气动类型号才建立 NACA 翼型关联；非气动类型号不强制关联 |

`design_life_hours` 用于设计寿命判断。部件累计飞行小时数不在 `component` 中手工保存，而是从飞行记录和安装区间计算得到；达到设计寿命后仍需通过正式退役事务退役。

### 2.3 `component`：具体部件

`component` 表示一个可被安装、拆卸、维修和退役的具体实物部件。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `component_id` |
| 业务唯一键 | `component_no` |
| 外键 | `model_id` 引用 `component_model.model_id` |
| 主要字段 | `component_no`、`model_id`、`batch_no`、`manufacture_date`、`inbound_at`、`current_status`、`created_at` |
| 状态字段 | `current_status` 只允许五个阶段 1 已确认状态 |
| 禁止字段 | 不单独设置 `is_retired`；不手工保存 `total_flight_hours` |

部件入库后默认进入 `available`。本项目不单独建模 `in_stock`，避免把“刚入库”和“可安装”拆成两个缺少课程材料依据的状态。

### 2.4 `installation_record`：安装历史记录

`installation_record` 表示部件被安装到某架飞机某个位置，以及后续拆卸的历史事实。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `installation_id` |
| 外键 | `component_id`、`aircraft_id`、`installed_by`、`removed_by` |
| 主要字段 | `component_id`、`aircraft_id`、`position_code`、`installed_at`、`removed_at`、`install_reason`、`remove_reason`、`installed_by`、`removed_by` |
| 当前安装 | `removed_at IS NULL` 表示当前仍在安装 |
| 已结束安装 | `removed_at > installed_at`，不允许零时长安装 |
| 半开区间 | 安装区间采用 `[installed_at, removed_at)`，包含安装时间，不包含拆卸时间 |

同一部件在时间线上不得存在重叠安装区间。同一飞机同一 `position_code` 在时间线上也不得存在重叠安装区间。拆卸责任人 `removed_by` 与安装责任人 `installed_by` 分开记录，避免把两个不同业务动作混为一个责任字段。

安装记录关闭规则：

- active 安装记录：`removed_at IS NULL`，同时 `removed_by IS NULL`、`remove_reason IS NULL`。
- closed 安装记录：`removed_at IS NOT NULL`、`removed_by IS NOT NULL`、`remove_reason IS NOT NULL`，且 `removed_at > installed_at`。
- 已关闭记录不得缺少拆卸时间、拆卸责任人或拆卸原因。

### 2.5 `maintenance_record`：维修工单

`maintenance_record` 表示部件从待维修、维修中到维修完成或取消的工单历史。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `maintenance_id` |
| 外键 | `component_id`、`responsible_by` |
| 主要字段 | `maintenance_type`、`fault_description`、`status`、`result`、`created_at`、`sent_at`、`started_at`、`completed_at`、`cancel_reason`、`responsible_by` |
| 工单状态 | `status` 只描述流程：`open`、`in_progress`、`completed`、`cancelled` |
| 维修结果 | `result` 只描述结果：`repaired`、`needs_rework`、`irreparable` |
| 活动工单 | `open` 和 `in_progress` 属于活动工单 |

一个部件最多只能存在一张活动维修工单。取消 `open` 工单后，部件仍保持 `maintenance_pending`，不会自动恢复 `available`。恢复 `available` 必须通过独立的解除待维修操作记录在 `maintenance_release_record`。

如果 `result = needs_rework`，当前工单已经完成，后续返修必须新建维修工单。如果 `result = irreparable`，维修完成和正式退役必须在同一事务中完成。

维修时间字段职责必须分离：

- `created_at`：工单创建时间，不可空。
- `sent_at`：部件正式送交维修或登记为已送修的时间，不可空。
- `started_at`：实际维修开始时间，按工单状态条件可空。
- `completed_at`：实际维修完成时间，按工单状态条件可空。

状态与时间字段的对应规则：

| `status` | `created_at` | `sent_at` | `started_at` | `completed_at` | `result` | 其他要求 |
|---|---|---|---|---|---|---|
| `open` | 必填 | 必填 | 可空 | 为空 | 为空 | 表示已送修登记但尚未开始维修 |
| `in_progress` | 必填 | 必填 | 必填 | 为空 | 为空 | 表示实际维修已经开始 |
| `completed` | 必填 | 必填 | 必填 | 必填 | 必填 | 必须形成 `repaired`、`needs_rework` 或 `irreparable` 结果 |
| `cancelled` | 必填 | 必填 | 原则上为空 | 为空 | 为空 | 当前设计只允许 `open` 工单普通取消，且必须记录 `cancel_reason` |

维修时间顺序规则：

- `created_at <= sent_at`
- 如果维修已经开始：`sent_at <= started_at`
- 如果维修已经完成：`started_at < completed_at`

不允许零时长维修。

### 2.6 `maintenance_release_record`：解除待维修记录

`maintenance_release_record` 是阶段 1 规则要求的辅助历史实体，用于记录“经检查确认无需维修，恢复可用”的独立业务操作。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `release_id` |
| 外键 | `component_id`、`released_by` |
| 主要字段 | `component_id`、`released_at`、`release_reason`、`check_conclusion`、`released_by`、`remark` |
| 业务含义 | `maintenance_pending` 经过检查确认无需维修后，才能通过该记录恢复为 `available` |
| 关键限制 | 该操作不是取消 `open` 工单的自动副作用 |

增加该实体的原因是：阶段 1 已明确“解除待维修/恢复可用”必须记录操作时间、责任人、恢复原因或检查结论。若不保留该记录，后续审计无法证明部件为何从 `maintenance_pending` 回到 `available`。

### 2.7 `flight_log`：飞行记录

`flight_log` 表示飞机执行一次飞行任务的事实。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `flight_id` |
| 外键 | `aircraft_id` |
| 主要字段 | `aircraft_id`、`mission_no`、`mission_type`、`takeoff_time`、`landing_time`、`remark` |
| 时间规则 | `landing_time > takeoff_time`，不允许零时长飞行 |
| 禁止字段 | 不直接保存 `component_id`；不手工保存 `flight_hours` |

部件飞行经历通过 `aircraft_id` 和安装时间区间推导。查询一个部件的飞行次数和累计时长时，必须同时满足飞机相同，并且飞行时间完整落在该部件安装区间内。不能把飞机全年所有飞行都算给曾经短暂安装过的部件。

### 2.8 `retirement_record`：退役记录

`retirement_record` 表示部件正式退役的业务事实。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `retirement_id` |
| 业务唯一约束 | 一个部件最多一条有效退役记录 |
| 外键 | `component_id`、`approved_by`、`source_maintenance_id` |
| 主要字段 | `component_id`、`source_maintenance_id`、`retired_at`、`reason`、`approved_by`、`remark` |
| 退役后限制 | 不允许再次安装、不允许创建新维修工单、不允许遗留活动维修工单 |

如果部件处于 `maintenance_pending` 且存在 `open` 工单，主动退役必须在同一事务中取消该工单、记录取消原因、写入 `retirement_record` 并更新 `component.current_status = retired`。如果工单已经 `in_progress`，不能通过普通主动退役流程直接退役；必须形成 `completed + irreparable` 维修结果，并在同一事务中完成退役。

`source_maintenance_id` 用于直接表达“哪一张不可修复维修工单触发了退役”。因维修结果 `irreparable` 退役时，必须填写 `source_maintenance_id`；因达到设计寿命、行政决定或其他非维修原因主动退役时，`source_maintenance_id` 为空。一条退役记录最多来源于一张维修工单，一张维修工单最多触发一条退役记录，因此 `source_maintenance_id` 在非空时应逻辑唯一。

当 `source_maintenance_id` 非空时，必须满足：

- 被引用的 `maintenance_record.component_id` 与 `retirement_record.component_id` 相同。
- 被引用工单必须满足 `status = completed` 且 `result = irreparable`。
- 不得引用 `open`、`in_progress`、`cancelled` 或非 `irreparable` 工单。
- 不可修复维修完成、退役记录写入和 `component.current_status = retired` 必须在同一事务中完成。
- 如果事务失败，维修完成、退役记录和状态更新必须全部回滚。

### 2.9 `operator_user`：业务操作人员

`operator_user` 表示系统中承担安装、拆卸、维修、解除待维修和退役审批责任的人员。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `operator_id` |
| 业务唯一键 | `operator_no` |
| 主要字段 | `operator_no`、`name`、`role`、`is_active`、`created_at` |
| 责任关系 | 可作为 `installed_by`、`removed_by`、`responsible_by`、`released_by`、`approved_by` |

`role` 只作为人员角色说明，不作为某条业务事实的责任来源。某次安装、拆卸、维修或审批的责任人，应以对应业务记录中的外键为准。

## 3. NACA 工程数据支撑实体

### 3.1 NACA 模块定位

NACA 模块用于保存课程提供的翼型工程数据，并与适用的气动类 `component_model` 建立可解释关联。它不能取代部件生命周期主线，也不能把复制扩增数据称为真实工程数据。

阶段 2 只进行逻辑设计。具体字段是否完全覆盖实际文件格式，需要在阶段 7 先展示真实文件样例和解析结论后再冻结。

### 3.2 `naca_import_batch`：NACA 导入批次

`naca_import_batch` 记录一次 NACA 数据导入的来源和状态，用于区分原始数据、清理后的演示数据和合成测试数据。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `import_batch_id` |
| 主要字段 | `source_path`、`source_kind`、`imported_at`、`status`、`note` |
| 来源类型 | `source_kind` 可区分 `original`、`cleaned_demo`、`synthetic_test`、`manual_demo` 等概念 |
| 后续用途 | 支持重复导入幂等性、错误批次回滚或清理 |

所有进入系统的 NACA 工程数据都必须属于一个 `naca_import_batch`。即使是手工演示数据，也必须先创建导入批次；不允许出现无来源批次的 NACA 数据。原始数据、清洗演示数据、合成性能数据、手工演示数据必须可区分，且合成数据不得描述为真实工程数据。失败批次后续可以按批次清理，但清理失败批次不得误删其他成功批次。

### 3.3 `airfoil`：翼型

`airfoil` 表示一个翼型定义。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `airfoil_id` |
| 业务唯一键 | `airfoil_code` |
| 外键 | `import_batch_id` 不可空，追溯到 `naca_import_batch` |
| 主要字段 | `airfoil_code`、`airfoil_name`、`series_type`、`thickness_percent`、`source_note` |

### 3.4 `airfoil_coordinate`：翼型坐标点

`airfoil_coordinate` 保存翼型几何坐标。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `coordinate_id` |
| 外键 | `airfoil_id`、`import_batch_id`，其中 `import_batch_id` 不可空 |
| 主要字段 | `point_order`、`x_coord`、`y_coord`、`surface` |
| 唯一性建议 | 同一 `airfoil_id` 下 `point_order` 不重复 |

### 3.5 `airfoil_polar_condition`：极线工况

`airfoil_polar_condition` 表示一组极线实验或计算条件，例如雷诺数、马赫数等。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `condition_id` |
| 外键 | `airfoil_id`、`import_batch_id`，其中 `import_batch_id` 不可空 |
| 主要字段 | `reynolds_number`、`mach_number`、`ncrit`、`source_file` |
| 关系 | 一个翼型可对应多组极线工况 |

### 3.6 `airfoil_polar_point`：极线数据点

`airfoil_polar_point` 保存某个工况下不同攻角对应的气动数据点。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `point_id` |
| 外键 | `condition_id`、`import_batch_id`，其中 `import_batch_id` 不可空 |
| 主要字段 | `alpha`、`cl`、`cd`、`cdp`、`cm` |
| 唯一性建议 | 同一 `condition_id` 下 `alpha` 不重复，最终以实际文件精度规则确认 |

### 3.7 `component_model_airfoil`：型号与翼型关联

`component_model_airfoil` 表示部件型号与翼型之间的多对多关系。

| 设计项 | 逻辑说明 |
|---|---|
| 主键 | `model_airfoil_id` |
| 外键 | `model_id`、`airfoil_id` |
| 主要字段 | `usage_position`、`is_primary`、`relation_note` |
| 业务含义 | 说明某个气动类部件型号使用或参考某个 NACA 翼型 |
| 非强制性 | 非气动类 `component_model` 可以没有翼型关联 |

## 4. 关系基数审查

| 关系 | 基数 | 说明 |
|---|---:|---|
| `component_model` 到 `component` | 1 : N | 一个型号可生产多个具体部件 |
| `component` 到 `installation_record` | 1 : N | 一个部件可多次安装和拆卸 |
| `aircraft` 到 `installation_record` | 1 : N | 一架飞机可安装多个部件，也可有历史更换 |
| `aircraft` 到 `flight_log` | 1 : N | 一架飞机可产生多次飞行记录 |
| `component` 到 `maintenance_record` | 1 : N | 一个部件可经历多次维修 |
| `component` 到 `maintenance_release_record` | 1 : N | 一个部件可多次从待维修恢复可用 |
| `component` 到 `retirement_record` | 1 : 0..1 | 一个部件最多一条有效退役记录 |
| `maintenance_record` 到 `retirement_record` | 0..1 : 0..1 | 不可修复维修工单最多触发一条退役记录；非维修原因退役可没有来源工单 |
| `operator_user` 到业务记录 | 1 : N | 同一人员可负责多次安装、拆卸、维修、解除待维修或审批 |
| `airfoil` 到 `airfoil_coordinate` | 1 : N | 一个翼型包含多个坐标点 |
| `airfoil` 到 `airfoil_polar_condition` | 1 : N | 一个翼型可有多组极线工况 |
| `airfoil_polar_condition` 到 `airfoil_polar_point` | 1 : N | 一组工况下有多个攻角数据点 |
| `component_model` 到 `airfoil` | M : N | 通过 `component_model_airfoil` 实现 |

## 5. 唯一性、可空性和状态字段审查

### 5.1 必须唯一的业务编号

| 表 | 字段 | 说明 |
|---|---|---|
| `aircraft` | `aircraft_no` | 飞机编号唯一 |
| `component_model` | `model_code` | 部件型号编码唯一 |
| `component` | `component_no` | 具体部件编号唯一 |
| `operator_user` | `operator_no` | 操作人员编号唯一 |
| `airfoil` | `airfoil_code` | 翼型编码唯一 |

### 5.2 条件可空字段

| 表 | 字段 | 可空规则 |
|---|---|---|
| `installation_record` | `removed_at` | 当前仍在安装时为空；已拆卸时必须非空且严格晚于 `installed_at` |
| `installation_record` | `removed_by` | 当前仍在安装时为空；拆卸完成后必须记录 |
| `installation_record` | `remove_reason` | 当前仍在安装时为空；拆卸完成后必须填写 |
| `maintenance_record` | `sent_at` | 不可空，表示部件正式送交维修或登记为已送修的时间 |
| `maintenance_record` | `started_at` | `open` 工单可空；`in_progress` 或 `completed` 应非空 |
| `maintenance_record` | `completed_at` | 未完成工单可空；`completed` 工单必须非空且严格晚于 `started_at` |
| `maintenance_record` | `result` | 仅 `completed` 工单应有结果 |
| `maintenance_record` | `cancel_reason` | 仅 `cancelled` 工单必须记录取消原因 |
| `retirement_record` | `source_maintenance_id` | 因 `irreparable` 维修结果退役时必须填写；非维修原因退役时为空 |

### 5.3 状态字段职责

| 字段 | 允许值 | 职责 | 不能承担的职责 |
|---|---|---|---|
| `component.current_status` | `available`、`installed`、`maintenance_pending`、`under_maintenance`、`retired` | 当前业务状态的直接记录 | 不能替代安装、维修、退役历史，必须由安装、拆卸、维修、解除待维修、退役等业务事务维护 |
| `maintenance_record.status` | `open`、`in_progress`、`completed`、`cancelled` | 工单流程状态 | 不能表示维修结果 |
| `maintenance_record.result` | `repaired`、`needs_rework`、`irreparable` | 维修结果 | 不能表示工单是否活动 |
| `naca_import_batch.status` | 后续阶段确定 | 导入批次处理状态 | 不能表示部件生命周期状态 |

## 6. 关键业务规则到逻辑结构的映射

### 6.1 当前安装唯一

逻辑规则：

- 同一 `component_id` 最多只能存在一条 `removed_at IS NULL` 的安装记录。
- 同一 `aircraft_id + position_code` 最多只能存在一条 `removed_at IS NULL` 的安装记录。

后续实现位置：

- 阶段 3 和阶段 4 通过数据库约束、触发器或事务检查实现。

### 6.2 历史安装区间不得重叠

逻辑规则：

- 对同一 `component_id`，任意两条安装区间不得重叠。
- 对同一 `aircraft_id + position_code`，任意两条安装区间不得重叠。
- 安装区间采用半开区间 `[installed_at, removed_at)`。

示例：

- `[2026-06-01 08:00, 2026-06-10 12:00)` 与 `[2026-06-10 12:00, 2026-06-20 12:00)` 不重叠。
- `[2026-06-01 08:00, 2026-06-10 12:00)` 与 `[2026-06-10 11:59, 2026-06-20 12:00)` 重叠。

### 6.3 时间合理性

统一规则：

- 安装、飞行和已完成维修的结束时间必须严格晚于开始时间。
- 未结束记录允许结束时间为空。
- 退役时间不得早于部件已有生命周期事件。

具体到表：

- `installation_record.removed_at > installation_record.installed_at`
- closed 安装记录必须同时具备 `removed_at`、`removed_by`、`remove_reason`
- `flight_log.landing_time > flight_log.takeoff_time`
- `maintenance_record.created_at <= maintenance_record.sent_at`
- 已开始维修时：`maintenance_record.sent_at <= maintenance_record.started_at`
- 已完成维修时：`maintenance_record.completed_at > maintenance_record.started_at`
- `retirement_record.retired_at` 不早于入库、安装、拆卸、维修等已发生事件时间。

### 6.4 退役后不得遗留活动维修工单

逻辑规则：

- `component.current_status = retired` 时，不得存在 `maintenance_record.status IN (open, in_progress)` 的工单。
- `maintenance_pending` 且有 `open` 工单时主动退役，必须在同一事务中取消工单并记录原因。
- `in_progress` 工单不能普通主动退役；必须形成 `completed + irreparable` 结果，并与退役同事务完成。
- 因 `irreparable` 退役时，`retirement_record.source_maintenance_id` 必须直接指向触发退役的 `completed + irreparable` 工单。

后续状态漂移检查：

- 部件为 `retired`，但存在 `open` 工单：严重一致性错误。
- 部件为 `retired`，但存在 `in_progress` 工单：严重一致性错误。

### 6.5 飞行统计不直接关联部件

逻辑规则：

- `flight_log` 不保存 `component_id`。
- 部件飞行次数和累计时长通过 `installation_record` 与 `flight_log` 的飞机和时间区间计算。

必须同时满足：

- `flight_log.aircraft_id = installation_record.aircraft_id`
- `installation_record.installed_at <= flight_log.takeoff_time`
- `flight_log.landing_time <= installation_record.removed_at`，若 `removed_at` 为空则表示当前安装仍有效

## 7. 生命周期追溯路径

通过 `component.component_no` 追溯完整生命周期时，逻辑路径如下：

1. 从 `component` 获取部件编号、批次、入库时间和当前状态。
2. 通过 `component.model_id` 查询 `component_model`，获取型号和设计参数。
3. 通过 `installation_record.component_id` 查询安装和拆卸历史，并联接 `aircraft` 与 `operator_user`。
4. 通过 `maintenance_record.component_id` 查询维修工单历史。
5. 通过 `maintenance_release_record.component_id` 查询解除待维修历史。
6. 通过 `retirement_record.component_id` 查询退役事实；若 `retirement_record.source_maintenance_id` 非空，可从 `maintenance_record` 直接追溯到触发退役的不可修复维修工单。
7. 若需要统计飞行经历，通过安装区间与 `flight_log` 联接计算。
8. 若型号适用，可通过 `component_model_airfoil` 查询关联的 NACA 翼型和气动数据。

## 8. 阶段 2 覆盖检查

| 要求 | 本设计中的体现 |
|---|---|
| 完整生命周期管理 | `component`、`installation_record`、`maintenance_record`、`maintenance_release_record`、`retirement_record` |
| 安装和拆卸历史保留 | `installation_record` 使用半开区间，安装人与拆卸人分开 |
| 维修过程与结果分离 | `maintenance_record.status` 与 `maintenance_record.result` 分离 |
| 退役事实唯一 | `retirement_record` 与 `component` 为 1 : 0..1；不可修复维修可通过 `source_maintenance_id` 直接追溯 |
| 飞行统计严格按安装区间 | `flight_log` 不直接关联部件，通过飞机和时间区间计算 |
| 责任人可追溯 | `operator_user` 与安装、拆卸、维修、解除待维修、退役审批关联 |
| NACA 数据支撑 | `airfoil`、`airfoil_coordinate`、`airfoil_polar_condition`、`airfoil_polar_point`、`component_model_airfoil` |
| 原始数据与合成数据区分 | `naca_import_batch.source_kind` 提供逻辑区分 |
| 性能实验准备 | 核心事实表具备后续生成 1 万、10 万、100 万性能数据的稳定口径，但本阶段不生成数据 |

## 9. 暂缓设计项

以下内容不进入阶段 2 的实体设计，留到后续阶段按实际需要处理：

- `operation_audit_log`：可在事务和 API 稳定后设计。
- `performance_dataset`、`performance_test_result`：留到性能实验阶段设计，避免污染正式业务库。
- FastAPI 请求/响应模型：留到 API 阶段。
- Vue 页面状态模型：留到前端阶段。

## 10. 待后续确认但不阻塞阶段 2 的事项

| 事项 | 当前处理 |
|---|---|
| NACA 实际文件列名和精度 | 阶段 7 先检查真实文件样例后再冻结导入字段 |
| `aircraft.service_status` 的枚举范围 | 阶段 3 前可根据演示数据简化确定 |
| `operator_user.role` 是否需要多角色表 | 当前只作为说明字段，责任事实由业务记录外键表达 |
| `maintenance_record.maintenance_type` 的枚举范围 | 阶段 3 前根据演示场景确定 |
| 性能实验规模口径 | 阶段 10 以独立性能数据库和一致统计口径实现 |
