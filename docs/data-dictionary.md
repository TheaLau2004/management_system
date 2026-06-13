# 阶段 2：数据字典

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与后续代码和 SQL 保持一致。

本文档是逻辑数据字典，不是 SQL DDL。推荐数据类型仅用于后续 MySQL 设计参考；阶段 2 不创建数据库对象、不执行 SQL、不修改数据库。

## 1. 字段说明口径

| 列名 | 含义 |
|---|---|
| 推荐类型 | 阶段 3 可参考的 MySQL 类型方向，不代表本阶段已写 DDL |
| 可空性 | `否` 表示逻辑上必须有值；`条件可空` 表示需根据状态或业务阶段判断 |
| 唯一性 | 说明业务唯一键或建议唯一约束 |
| 引用对象 | 表示逻辑外键目标 |
| 允许值 | 枚举字段的合法取值 |
| 事实地位 | 说明该字段是业务事实、当前业务状态直接记录、派生计算条件还是审计辅助信息 |

## 2. `aircraft`：飞机

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `aircraft_id` | 飞机主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | 后续 DDL 可使用自增或其他主键策略 |
| `aircraft_no` | 飞机编号 | VARCHAR(64) | 否 | 唯一 | - | - | 一架飞机一个唯一编号 | 业务事实 | 用于页面查询和业务展示 |
| `aircraft_model` | 飞机型号 | VARCHAR(100) | 否 | 否 | - | - | 表示飞机型号或机型 | 业务事实 | 不等同于部件型号 |
| `service_status` | 飞机服役状态 | VARCHAR(32) | 否 | 否 | - | 候选：`in_service`、`grounded`、`retired` 等 | 表示飞机自身业务状态，并控制后续是否允许新安装或新飞行 | 状态事实 | 不是部件状态；阶段 2 不冻结最终枚举 |
| `created_at` | 建档时间 | DATETIME | 否 | 否 | - | - | 记录飞机档案创建时间 | 审计辅助 | 后续可默认当前时间 |

有历史安装或飞行记录的飞机不得物理删除；停用、停场或退役后的飞机仍保留历史。飞机只使用 `service_status` 表达业务服役状态，不再另设启停字段形成第二套飞机状态来源。

## 3. `component_model`：部件型号

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `model_id` | 型号主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `model_code` | 型号编码 | VARCHAR(64) | 否 | 唯一 | - | - | 一个型号一个编码 | 业务事实 | 供 `component` 引用 |
| `model_name` | 型号名称 | VARCHAR(100) | 否 | 否 | - | - | 展示型号名称 | 业务事实 | - |
| `category` | 部件类别 | VARCHAR(64) | 否 | 否 | - | 后续确定 | 区分气动类、结构类、航电类等 | 业务分类 | 是否适合关联 NACA 不只由单个字段武断决定 |
| `design_life_hours` | 设计寿命小时 | DECIMAL(10,2) | 条件可空 | 否 | - | 大于 0 | 有寿命要求的型号应填写 | 业务事实 | 累计飞行小时由查询计算，不保存在 `component` |
| `maintenance_interval_hours` | 建议维修间隔小时 | DECIMAL(10,2) | 条件可空 | 否 | - | 大于 0 | 用于统计和预警分析 | 业务事实 | 加分统计可使用 |
| `description` | 型号说明 | TEXT | 是 | 否 | - | - | 说明型号用途 | 说明信息 | - |

## 4. `component`：具体部件

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `component_id` | 部件主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `component_no` | 部件编号 | VARCHAR(64) | 否 | 唯一 | - | - | 每个实物部件编号唯一 | 业务事实 | 生命周期追溯入口 |
| `model_id` | 型号主键 | BIGINT | 否 | 否 | `component_model.model_id` | - | 部件必须属于一个型号 | 外键事实 | - |
| `batch_no` | 批次号 | VARCHAR(64) | 否 | 否 | - | - | 记录生产或入库批次 | 业务事实 | 项目 PDF 要求批次信息 |
| `manufacture_date` | 生产日期 | DATE | 是 | 否 | - | - | 若已知则记录 | 业务事实 | 不作为入库时间 |
| `inbound_at` | 入库时间 | DATETIME | 否 | 否 | - | - | 安装时间不得早于入库时间 | 业务事实 | 部件首次进入系统的时间 |
| `current_status` | 当前状态 | VARCHAR(32) | 否 | 否 | - | `available`、`installed`、`maintenance_pending`、`under_maintenance`、`retired` | 必须与对应业务历史在同一事务中同步维护；不能替代安装、维修和退役历史 | 当前业务状态直接记录 | 只能由安装、拆卸、维修、解除待维修、退役等业务事务维护 |
| `created_at` | 建档时间 | DATETIME | 否 | 否 | - | - | 记录系统建档时间 | 审计辅助 | - |

不设计 `is_retired`，避免形成第二个退役事实来源。不设计 `total_flight_hours`，避免与飞行记录计算结果冲突。

## 5. `installation_record`：安装历史记录

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `installation_id` | 安装记录主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `component_id` | 部件主键 | BIGINT | 否 | 否 | `component.component_id` | - | 一个部件可多次安装 | 业务事实 | 同一部件区间不得重叠 |
| `aircraft_id` | 飞机主键 | BIGINT | 否 | 否 | `aircraft.aircraft_id` | - | 安装到指定飞机 | 业务事实 | 用于飞行统计关联 |
| `position_code` | 安装位置编码 | VARCHAR(64) | 否 | 否 | - | - | 表示飞机上的安装位置 | 业务事实 | 同一飞机同一位置区间不得重叠 |
| `installed_at` | 安装时间 | DATETIME | 否 | 否 | - | - | 不得早于 `component.inbound_at` | 业务事实 | 安装区间开始 |
| `removed_at` | 拆卸时间 | DATETIME | 条件可空 | 否 | - | - | 为空表示当前安装；非空必须严格晚于 `installed_at` | 业务事实 | 安装区间结束 |
| `install_reason` | 安装原因 | VARCHAR(255) | 是 | 否 | - | - | 说明安装背景 | 说明信息 | - |
| `remove_reason` | 拆卸原因 | VARCHAR(255) | 条件可空 | 否 | - | - | 当前仍安装时为空；拆卸完成后必须填写 | 业务事实 | 支撑维修和退役判断 |
| `installed_by` | 安装责任人 | BIGINT | 否 | 否 | `operator_user.operator_id` | - | 必须记录安装责任人 | 责任事实 | 不与拆卸责任人混用 |
| `removed_by` | 拆卸责任人 | BIGINT | 条件可空 | 否 | `operator_user.operator_id` | - | 拆卸完成后必须记录 | 责任事实 | 当前安装时为空 |

安装区间为半开区间 `[installed_at, removed_at)`。如果 `removed_at` 为空，表示当前仍在安装，此时 `removed_by` 和 `remove_reason` 也应为空。安装记录关闭后，必须同时满足 `removed_at IS NOT NULL`、`removed_by IS NOT NULL`、`remove_reason IS NOT NULL`、`removed_at > installed_at`。

## 6. `maintenance_record`：维修工单

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `maintenance_id` | 维修工单主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `component_id` | 部件主键 | BIGINT | 否 | 否 | `component.component_id` | - | 一个部件可有多条历史工单 | 业务事实 | 同一部件最多一张活动工单 |
| `maintenance_type` | 维修类型 | VARCHAR(64) | 否 | 否 | - | 后续确定 | 区分例行检修、故障维修、返修等 | 业务分类 | 阶段 3 前冻结枚举范围 |
| `fault_description` | 故障或维修说明 | TEXT | 否 | 否 | - | - | 说明送修原因或检查内容 | 业务事实 | - |
| `status` | 工单状态 | VARCHAR(32) | 否 | 否 | - | `open`、`in_progress`、`completed`、`cancelled` | 只描述工单流程 | 状态事实 | 与 `result` 分离 |
| `result` | 维修结果 | VARCHAR(32) | 条件可空 | 否 | - | `repaired`、`needs_rework`、`irreparable` | 仅 `completed` 工单应有结果 | 结果事实 | `cancelled` 工单不应有维修结果 |
| `created_at` | 工单创建时间 | DATETIME | 否 | 否 | - | - | 创建维修工单时记录 | 业务事实 | - |
| `sent_at` | 送修时间 | DATETIME | 否 | 否 | - | - | 部件正式送交维修或登记为已送修的时间 | 业务事实 | 必须满足 `created_at <= sent_at` |
| `started_at` | 维修开始时间 | DATETIME | 条件可空 | 否 | - | - | `in_progress` 或 `completed` 工单应有开始时间；若存在则满足 `sent_at <= started_at` | 业务事实 | - |
| `completed_at` | 完成时间 | DATETIME | 条件可空 | 否 | - | - | `completed` 工单必须有值且严格晚于 `started_at` | 业务事实 | 不允许零时长维修 |
| `cancel_reason` | 取消原因 | VARCHAR(255) | 条件可空 | 否 | - | - | `cancelled` 工单必须记录 | 业务事实 | 退役事务取消 `open` 工单时必须填写 |
| `responsible_by` | 维修责任人 | BIGINT | 否 | 否 | `operator_user.operator_id` | - | 记录工单负责人 | 责任事实 | - |

`open` 和 `in_progress` 属于活动工单。部件退役后不得遗留任何活动维修工单。

维修时间链为：`created_at <= sent_at <= started_at < completed_at`。其中 `started_at`、`completed_at` 按工单状态条件存在；`cancelled` 当前只允许从 `open` 普通取消，因此 `started_at` 原则上为空，`completed_at` 和 `result` 为空。

## 7. `maintenance_release_record`：解除待维修记录

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `release_id` | 解除记录主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `component_id` | 部件主键 | BIGINT | 否 | 否 | `component.component_id` | - | 只能针对 `maintenance_pending` 部件执行 | 业务事实 | 恢复可用的历史依据 |
| `released_at` | 解除时间 | DATETIME | 否 | 否 | - | - | 不得早于相关拆卸或检查事件 | 业务事实 | 执行后部件恢复 `available` |
| `release_reason` | 解除原因 | VARCHAR(255) | 否 | 否 | - | - | 说明为何无需维修 | 业务事实 | 不是取消工单原因 |
| `check_conclusion` | 检查结论 | TEXT | 否 | 否 | - | - | 记录检查结果 | 业务事实 | 满足阶段 1 审计要求 |
| `released_by` | 解除责任人 | BIGINT | 否 | 否 | `operator_user.operator_id` | - | 记录确认恢复可用的人 | 责任事实 | - |
| `remark` | 备注 | TEXT | 是 | 否 | - | - | 补充说明 | 说明信息 | - |

取消 `open` 工单不会自动生成解除待维修记录；必须由独立业务操作触发。

## 8. `flight_log`：飞行记录

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `flight_id` | 飞行记录主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `aircraft_id` | 飞机主键 | BIGINT | 否 | 否 | `aircraft.aircraft_id` | - | 飞行属于某架飞机 | 业务事实 | 关联部件时必须结合安装区间 |
| `mission_no` | 任务编号 | VARCHAR(64) | 条件可空 | 建议唯一 | - | - | 若课程演示有任务号则使用 | 业务事实 | 可用于查询展示 |
| `mission_type` | 任务类型 | VARCHAR(64) | 是 | 否 | - | 后续确定 | 区分训练、测试、运输等 | 业务分类 | - |
| `takeoff_time` | 起飞时间 | DATETIME | 否 | 否 | - | - | 飞行开始时间 | 业务事实 | 用于区间覆盖判断 |
| `landing_time` | 降落时间 | DATETIME | 否 | 否 | - | - | 必须严格晚于 `takeoff_time` | 业务事实 | 不允许零时长飞行 |
| `remark` | 备注 | TEXT | 是 | 否 | - | - | 补充说明 | 说明信息 | - |

不设计 `component_id`，因为飞行属于飞机，部件是否经历该飞行必须由安装区间判断。不设计 `flight_hours`，飞行时长由 `landing_time - takeoff_time` 计算。

## 9. `retirement_record`：退役记录

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `retirement_id` | 退役记录主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `component_id` | 部件主键 | BIGINT | 否 | 唯一 | `component.component_id` | - | 一个部件最多一条有效退役记录 | 业务事实 | 退役事实来源 |
| `source_maintenance_id` | 来源维修工单 | BIGINT | 条件可空 | 非空时唯一 | `maintenance_record.maintenance_id` | - | 因 `irreparable` 维修结果退役时必须填写；非维修原因退役时为空 | 来源事实 | 被引用工单必须属于同一部件，且为 `completed + irreparable` |
| `retired_at` | 退役时间 | DATETIME | 否 | 否 | - | - | 不得早于部件已有生命周期事件 | 业务事实 | 退役事务时间 |
| `reason` | 退役原因 | VARCHAR(255) | 否 | 否 | - | - | 必须说明退役原因 | 业务事实 | 可用于退役原因分布统计 |
| `approved_by` | 审批人 | BIGINT | 否 | 否 | `operator_user.operator_id` | - | 必须记录审批责任人 | 责任事实 | - |
| `remark` | 备注 | TEXT | 是 | 否 | - | - | 补充说明 | 说明信息 | - |

退役完成后，`component.current_status` 应为 `retired`，且不得存在 `open` 或 `in_progress` 维修工单。

当 `source_maintenance_id` 非空时，不可修复维修完成、退役记录写入和部件状态更新必须在同一事务中完成；事务失败时三者全部回滚。同一维修工单不得触发多条退役记录。

## 10. `operator_user`：业务操作人员

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `operator_id` | 人员主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `operator_no` | 人员编号 | VARCHAR(64) | 否 | 唯一 | - | - | 每名操作人员编号唯一 | 业务事实 | - |
| `name` | 姓名 | VARCHAR(100) | 否 | 否 | - | - | 展示姓名 | 业务事实 | - |
| `role` | 角色说明 | VARCHAR(64) | 否 | 否 | - | 后续确定 | 说明人员主要角色 | 说明信息 | 责任事实仍由业务记录外键表达 |
| `is_active` | 是否启用 | BOOLEAN | 否 | 否 | - | `true`、`false` | 离职或停用时不物理删除 | 管理辅助 | - |
| `created_at` | 建档时间 | DATETIME | 否 | 否 | - | - | 记录人员建档时间 | 审计辅助 | - |

同一 `operator_user` 可在不同记录中承担安装人、拆卸人、维修负责人、解除待维修责任人或退役审批人。

## 11. `naca_import_batch`：NACA 导入批次

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `import_batch_id` | 导入批次主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `source_path` | 来源路径 | VARCHAR(500) | 否 | 否 | - | - | 记录文件或目录来源 | 数据血缘 | 不在报告中泄露敏感路径时可脱敏展示 |
| `source_kind` | 来源类型 | VARCHAR(32) | 否 | 否 | - | `original`、`cleaned_demo`、`synthetic_test`、`manual_demo` 等 | 区分原始 NACA、正式演示清洗数据、合成测试数据和手工演示数据 | 数据血缘 | 不得把合成数据称为真实工程数据 |
| `imported_at` | 导入时间 | DATETIME | 否 | 否 | - | - | 记录导入时间 | 审计辅助 | - |
| `status` | 批次状态 | VARCHAR(32) | 否 | 否 | - | 后续确定 | 表示导入成功、失败或已清理 | 状态说明 | 非部件生命周期状态 |
| `note` | 备注 | TEXT | 是 | 否 | - | - | 记录导入说明 | 说明信息 | - |

所有进入系统的 NACA 工程数据都必须属于一个导入批次。`airfoil`、`airfoil_coordinate`、`airfoil_polar_condition`、`airfoil_polar_point` 的 `import_batch_id` 均不可空。即使是手工演示数据，也必须先创建 `source_kind = manual_demo` 之类的批次。失败批次后续可以按批次清理，但清理失败批次不得误删其他成功批次。

## 12. `airfoil`：翼型

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `airfoil_id` | 翼型主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `airfoil_code` | 翼型编码 | VARCHAR(64) | 否 | 唯一 | - | - | 例如 NACA 编码 | 工程数据事实 | 具体命名以真实文件为准 |
| `airfoil_name` | 翼型名称 | VARCHAR(100) | 条件可空 | 否 | - | - | 若文件提供则记录 | 工程数据事实 | - |
| `series_type` | 系列类型 | VARCHAR(64) | 条件可空 | 否 | - | - | 如四位数、五位数等 | 工程数据分类 | 不根据文件名想当然解析 |
| `thickness_percent` | 厚度百分比 | DECIMAL(8,4) | 条件可空 | 否 | - | 大于 0 | 若可可靠解析则记录 | 工程数据事实 | 阶段 7 冻结 |
| `source_note` | 来源说明 | TEXT | 是 | 否 | - | - | 记录来源或解析说明 | 数据血缘 | - |
| `import_batch_id` | 导入批次主键 | BIGINT | 否 | 否 | `naca_import_batch.import_batch_id` | - | 所有翼型数据必须关联导入批次 | 数据血缘 | 手工演示数据也必须先创建批次 |

## 13. `airfoil_coordinate`：翼型坐标点

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `coordinate_id` | 坐标点主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `airfoil_id` | 翼型主键 | BIGINT | 否 | 否 | `airfoil.airfoil_id` | - | 坐标点属于某个翼型 | 工程数据事实 | - |
| `point_order` | 点序号 | INT | 否 | 同一翼型内唯一 | - | 大于 0 | 保持坐标顺序 | 工程数据事实 | 便于重建曲线 |
| `x_coord` | X 坐标 | DECIMAL(12,8) | 否 | 否 | - | - | 保存坐标值 | 工程数据事实 | 精度阶段 7 冻结 |
| `y_coord` | Y 坐标 | DECIMAL(12,8) | 否 | 否 | - | - | 保存坐标值 | 工程数据事实 | 精度阶段 7 冻结 |
| `surface` | 表面标记 | VARCHAR(16) | 条件可空 | 否 | - | `upper`、`lower` 等 | 若文件可区分上下表面则记录 | 工程数据分类 | 不强行从文件名推断 |
| `import_batch_id` | 导入批次主键 | BIGINT | 否 | 否 | `naca_import_batch.import_batch_id` | - | 所有坐标点必须关联导入批次 | 数据血缘 | 不允许无来源批次的 NACA 数据 |

## 14. `airfoil_polar_condition`：极线工况

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `condition_id` | 工况主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `airfoil_id` | 翼型主键 | BIGINT | 否 | 否 | `airfoil.airfoil_id` | - | 工况属于某个翼型 | 工程数据事实 | - |
| `reynolds_number` | 雷诺数 | DECIMAL(14,4) | 条件可空 | 否 | - | 大于 0 | 若文件提供则记录 | 工程数据事实 | - |
| `mach_number` | 马赫数 | DECIMAL(8,5) | 条件可空 | 否 | - | 大于等于 0 | 若文件提供则记录 | 工程数据事实 | - |
| `ncrit` | 转捩参数 | DECIMAL(8,4) | 条件可空 | 否 | - | - | 若文件提供则记录 | 工程数据事实 | - |
| `source_file` | 来源文件 | VARCHAR(255) | 否 | 否 | - | - | 记录极线数据来源文件 | 数据血缘 | 阶段 7 根据真实文件确定 |
| `import_batch_id` | 导入批次主键 | BIGINT | 否 | 否 | `naca_import_batch.import_batch_id` | - | 所有极线工况必须关联导入批次 | 数据血缘 | 便于失败批次清理 |

## 15. `airfoil_polar_point`：极线数据点

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `point_id` | 极线点主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `condition_id` | 工况主键 | BIGINT | 否 | 否 | `airfoil_polar_condition.condition_id` | - | 数据点属于某组工况 | 工程数据事实 | - |
| `alpha` | 攻角 | DECIMAL(10,5) | 否 | 同一工况内建议唯一 | - | - | 同一工况下按攻角查询 | 工程数据事实 | 精度阶段 7 冻结 |
| `cl` | 升力系数 | DECIMAL(12,6) | 条件可空 | 否 | - | - | 若文件提供则记录 | 工程数据事实 | - |
| `cd` | 阻力系数 | DECIMAL(12,6) | 条件可空 | 否 | - | - | 若文件提供则记录 | 工程数据事实 | - |
| `cdp` | 压差阻力系数 | DECIMAL(12,6) | 条件可空 | 否 | - | - | 若文件提供则记录 | 工程数据事实 | - |
| `cm` | 俯仰力矩系数 | DECIMAL(12,6) | 条件可空 | 否 | - | - | 若文件提供则记录 | 工程数据事实 | - |
| `import_batch_id` | 导入批次主键 | BIGINT | 否 | 否 | `naca_import_batch.import_batch_id` | - | 所有极线点必须关联导入批次 | 数据血缘 | 清理失败批次不得误删其他成功批次 |

字段 `cl`、`cd`、`cdp`、`cm` 是 NACA 极线数据的初步逻辑字段，最终仍需在阶段 7 依据真实文件样例确认。

## 16. `component_model_airfoil`：型号-翼型关联

| 字段名 | 中文名称 | 推荐类型 | 可空性 | 唯一性 | 引用对象 | 允许值 | 业务规则 | 事实地位 | 备注 |
|---|---|---:|---|---|---|---|---|---|---|
| `model_airfoil_id` | 关联主键 | BIGINT | 否 | 主键 | - | - | 系统内部标识 | 主键 | - |
| `model_id` | 型号主键 | BIGINT | 否 | 组合唯一建议 | `component_model.model_id` | - | 关联气动类部件型号 | 业务关联事实 | 非气动类型号可以无关联 |
| `airfoil_id` | 翼型主键 | BIGINT | 否 | 组合唯一建议 | `airfoil.airfoil_id` | - | 关联 NACA 翼型 | 工程关联事实 | - |
| `usage_position` | 使用位置 | VARCHAR(64) | 条件可空 | 组合唯一建议 | - | - | 表示翼型用于哪个气动位置 | 业务说明 | 如主翼、尾翼等，后续按演示数据确定 |
| `is_primary` | 是否主要翼型 | BOOLEAN | 否 | 否 | - | `true`、`false` | 标记主要参考翼型 | 说明信息 | 一个型号是否只能一个主要翼型，阶段 7 后确认 |
| `relation_note` | 关联说明 | TEXT | 是 | 否 | - | - | 解释型号与翼型的关联依据 | 说明信息 | 防止把 NACA 数据强行关联所有部件 |

## 17. 跨表一致性检查清单

| 检查项 | 涉及表 | 一致性规则 |
|---|---|---|
| 当前安装唯一 | `component`、`installation_record` | `installed` 部件应有且仅有一条当前安装记录 |
| 安装历史不重叠 | `installation_record` | 同一部件、同一飞机位置的历史区间不得重叠 |
| 待维修与活动工单 | `component`、`maintenance_record` | `maintenance_pending` 可有 `open` 工单，也可无活动工单等待解除或退役 |
| 维修中与工单 | `component`、`maintenance_record` | `under_maintenance` 应对应一张 `in_progress` 工单 |
| 退役无活动工单 | `component`、`maintenance_record`、`retirement_record` | `retired` 部件不得存在 `open` 或 `in_progress` 工单 |
| 退役事实唯一 | `component`、`retirement_record` | 一个部件最多一条有效退役记录 |
| 不可修复退役来源 | `maintenance_record`、`retirement_record`、`component` | `completed + irreparable` 工单触发退役时，必须通过 `source_maintenance_id` 直接关联退役记录 |
| 飞行统计 | `installation_record`、`flight_log` | 仅统计完整落在安装区间内的飞行 |
| NACA 关联范围 | `component_model`、`component_model_airfoil`、`airfoil` | 只有适用的气动类型号建立翼型关联 |

## 18. 阶段 3 前需要复核的字段

| 字段或设计 | 复核原因 |
|---|---|
| `aircraft.service_status` | 需要确定演示所需的飞机状态范围 |
| `component_model.category` | 需要确定哪些类别适合关联 NACA |
| `maintenance_record.maintenance_type` | 需要确定演示和统计使用的维修类型 |
| NACA 极线点字段 | 必须在阶段 7 查看真实文件样例后冻结 |
| `naca_import_batch.source_kind` | 需要与后续正式数据、合成数据和性能测试数据隔离方案保持一致 |
