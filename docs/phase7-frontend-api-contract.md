# 阶段 7.5 前端 API 对接契约

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与后续代码和 SQL 保持一致。

从本文档完成后，阶段 8 Vue 前端开发应尽量不要再修改接口路径和核心字段名。若后续确需调整，应先同步更新本文档、后端测试和前端调用代码，避免出现前后端契约漂移。

## 统一约定

基础地址：

```text
http://127.0.0.1:8000
```

统一成功响应：

```json
{
  "success": true,
  "message": "ok",
  "data": {},
  "meta": {}
}
```

统一错误响应：

```json
{
  "success": false,
  "message": "错误说明",
  "error_code": "ERROR_CODE",
  "details": null
}
```

时间参数使用 ISO 8601，例如：

```text
2026-08-01T00:00:00
```

`as_of_time` 表示统计截止时刻。阶段 8 前端演示建议显式传入固定值：

```text
2026-08-01T00:00:00
```

## 首页仪表盘

### 页面用途

展示系统总体入口和关键指标摘要，包括部件、飞机、维修风险、退役与责任统计的概览。该页面不需要新增专用接口，可组合已有统计接口。

### 调用接口

```text
GET /api/v1/health
GET /api/v1/components?page=1&page_size=20
GET /api/v1/maintenance/backlog?as_of_time=2026-08-01T00:00:00
GET /api/v1/analytics/maintenance/models
GET /api/v1/analytics/retirements?as_of_time=2026-08-01T00:00:00
GET /api/v1/analytics/operators
```

### 请求参数

| 参数 | 位置 | 说明 |
| --- | --- | --- |
| `page` | query | 页码，默认 1 |
| `page_size` | query | 每页数量，1 到 100 |
| `as_of_time` | query | 统计截止时刻 |

### 关键响应字段

| 字段 | 说明 |
| --- | --- |
| `database` | 健康检查中的数据库连接状态 |
| `meta.total` | 列表总数，可用于显示部件数量概览 |
| `risk_category` | 维修风险类别 |
| `retired_count` | 退役数量 |
| `total_responsibility_count` | 操作员责任事件总数 |

### 前端展示建议

- 顶部显示数据库连接状态和系统名称；
- 使用小卡片展示部件总数、维修风险数量、退役数量和责任事件总数；
- 风险列表只展示前几条，点击跳转到维修管理页面；
- 不在首页执行写操作。

## 飞机装配页面

### 页面用途

按飞机展示某一时刻的当前装配清单，包括位置、部件、型号、安装时长、飞行使用和寿命比例。

### 调用接口

```text
GET /api/v1/aircraft
GET /api/v1/aircraft/{aircraft_no}
GET /api/v1/aircraft/{aircraft_no}/assembly?as_of_time=2026-08-01T00:00:00
```

### 请求参数

| 参数 | 位置 | 说明 |
| --- | --- | --- |
| `aircraft_no` | path/query | 飞机业务编号 |
| `aircraft_model` | query | 飞机型号筛选 |
| `service_status` | query | 飞机状态筛选 |
| `page`、`page_size` | query | 分页参数 |
| `as_of_time` | query | 装配快照时刻 |

### 关键响应字段

| 字段 | 说明 |
| --- | --- |
| `data.aircraft.aircraft_no` | 飞机编号 |
| `data.aircraft.aircraft_model` | 飞机型号 |
| `data.assembly[].position_code` | 装配位置 |
| `data.assembly[].component_no` | 部件编号 |
| `data.assembly[].model_code` | 部件型号 |
| `data.assembly[].current_installation_hours` | 截至 `as_of_time` 的当前安装时长 |
| `data.assembly[].current_installation_flight_hours` | 当前安装区间飞行小时 |
| `data.assembly[].lifetime_flight_hours` | 部件生命周期飞行小时 |
| `data.assembly[].life_usage_ratio` | 设计寿命使用比例 |

### 前端展示建议

- 左侧为飞机列表，右侧为装配表格；
- 装配表格按 `position_code` 排序显示；
- `life_usage_ratio` 可用进度条展示；
- 页面顶部提供 `as_of_time` 时间选择器，但演示默认使用固定值。

## 部件列表页面

### 页面用途

展示部件基础信息，支持按编号、型号、状态和批次筛选，并进入部件生命周期详情页。

### 调用接口

```text
GET /api/v1/components
GET /api/v1/components/{component_no}
```

### 请求参数

| 参数 | 位置 | 说明 |
| --- | --- | --- |
| `component_no` | query/path | 部件编号 |
| `model_code` | query | 型号编码 |
| `current_status` | query | 当前业务状态 |
| `batch_no` | query | 批次号 |
| `page`、`page_size` | query | 分页参数 |

`current_status` 可选值：

```text
available
installed
maintenance_pending
under_maintenance
retired
```

### 关键响应字段

| 字段 | 说明 |
| --- | --- |
| `component_no` | 部件编号 |
| `model_code` | 型号编码 |
| `model_name` | 型号名称 |
| `category` | 型号类别 |
| `batch_no` | 批次号 |
| `manufacture_date` | 制造日期 |
| `inbound_at` | 入库时间 |
| `current_status` | 数据库当前业务状态 |
| `current_aircraft_no` | 当前飞机，可能为 null |
| `current_position_code` | 当前位置，可能为 null |
| `is_retired` | 是否已有退役记录 |

### 前端展示建议

- 状态字段使用标签颜色区分；
- 列表行点击进入生命周期详情；
- 不在列表页展示完整生命周期事件，避免页面过重；
- 分页使用 `meta.page`、`meta.page_size`、`meta.total`。

## 部件生命周期详情页

### 页面用途

展示单个部件在指定 `as_of_time` 下的生命周期时间线、装机摘要、飞行摘要、维修工单和退役信息。

### 调用接口

```text
GET /api/v1/components/{component_no}/lifecycle?as_of_time=2026-08-01T00:00:00
```

可选飞行区间：

```text
GET /api/v1/components/{component_no}/lifecycle?as_of_time=2026-08-01T00:00:00&flight_start=2026-01-01T00:00:00&flight_end=2026-06-01T00:00:00
```

### 请求参数

| 参数 | 位置 | 说明 |
| --- | --- | --- |
| `component_no` | path | 部件编号 |
| `as_of_time` | query | 生命周期快照时刻 |
| `flight_start` | query | 飞行统计起始时间，必须与 `flight_end` 成对出现 |
| `flight_end` | query | 飞行统计结束时间，必须晚于 `flight_start` |

### 关键响应字段

| 字段 | 说明 |
| --- | --- |
| `data.component.database_current_status` | 数据库当前业务状态，不伪造历史状态 |
| `data.location_as_of.aircraft_no` | `as_of_time` 时刻所在飞机，可能为 null |
| `data.location_as_of.position_code` | `as_of_time` 时刻所在位置，可能为 null |
| `data.usage_summary.installation_count` | 截至 `as_of_time` 参与统计的安装次数 |
| `data.usage_summary.closed_installation_hours` | 已关闭安装区间小时数 |
| `data.usage_summary.active_installation_hours` | `as_of_time` 时刻有效安装区间小时数 |
| `data.usage_summary.total_installation_hours` | 总装机小时数 |
| `data.usage_summary.flight_count` | 飞行次数 |
| `data.usage_summary.flight_hours` | 飞行小时 |
| `data.events[].event_type` | 生命周期事件类型 |
| `data.maintenance_orders[].database_current_status` | 工单数据库当前状态 |
| `data.retirement` | 退役信息，未退役或晚于 `as_of_time` 时为 null |

### 前端展示建议

- 时间线只展示 `events`；
- 不生成 `MAINTENANCE_CANCELLED` 时间线事件；
- 维修工单单独用表格展示 `database_current_status` 和 `cancel_reason`；
- `location_as_of` 是历史快照位置，不是数据库当前实时位置；
- 装机时长摘要可用四个数字块展示。

## 维修管理与风险页面

### 页面用途

展示维修工单列表、维修积压和风险分类，支持筛选工单状态、结果、类型和责任人。

### 调用接口

```text
GET /api/v1/maintenance/orders
GET /api/v1/maintenance/backlog?as_of_time=2026-08-01T00:00:00
```

### 请求参数

| 参数 | 位置 | 说明 |
| --- | --- | --- |
| `component_no` | query | 部件编号 |
| `status` | query | `open`、`in_progress`、`completed`、`cancelled` |
| `result` | query | `repaired`、`needs_rework`、`irreparable` |
| `maintenance_type` | query | `scheduled`、`corrective`、`inspection`、`overhaul`、`rework` |
| `responsible_operator_no` | query | 责任操作员编号 |
| `created_from`、`created_to` | query | 创建时间范围 |
| `warning_threshold_hours` | query | 风险提醒阈值 |
| `overdue_threshold_hours` | query | 逾期阈值，必须大于提醒阈值 |
| `page`、`page_size` | query | 分页参数 |

### 关键响应字段

| 字段 | 说明 |
| --- | --- |
| `maintenance_id` | 维修工单 ID |
| `component_no` | 部件编号 |
| `maintenance_type` | 维修类型 |
| `status` | 工单当前状态 |
| `result` | 维修结果，可能为 null |
| `cancel_reason` | 取消原因，非取消工单可为 null |
| `risk_category` | `missing_order`、`overdue`、`warning`、`normal` |
| `waiting_since_is_estimate` | 等待起点是否为演示性近似值 |

### 前端展示建议

- 工单列表和风险列表分两个 tab；
- `risk_category` 用颜色突出；
- `waiting_since_is_estimate=true` 时显示“近似等待起点”提示；
- 不要在前端伪造取消时间。

## 综合统计分析页面

### 页面用途

展示型号维修统计、维修间隔、更换频率、退役分析和操作员责任统计。

### 调用接口

```text
GET /api/v1/analytics/maintenance/models
GET /api/v1/analytics/maintenance/intervals
GET /api/v1/analytics/replacements
GET /api/v1/analytics/retirements?as_of_time=2026-08-01T00:00:00
GET /api/v1/analytics/operators
```

### 请求参数

| 参数 | 位置 | 说明 |
| --- | --- | --- |
| `model_code` | query | 维修间隔按型号筛选 |
| `component_no` | query | 维修间隔按部件筛选 |
| `as_of_time` | query | 退役统计截止时刻 |

### 关键响应字段

| 接口 | 字段 | 说明 |
| --- | --- | --- |
| `/analytics/maintenance/models` | `completed_count` | completed 工单数 |
| `/analytics/maintenance/models` | `needs_rework_ratio` | 返修比例，分母为 0 时为 null |
| `/analytics/maintenance/models` | `irreparable_ratio` | 不可修复比例，分母为 0 时为 null |
| `/analytics/maintenance/intervals` | `sample_count` | 有效间隔样本数 |
| `/analytics/maintenance/intervals` | `average_interval_hours` | 平均维修间隔小时 |
| `/analytics/replacements` | `replacement_count` | 位置维度更换次数 |
| `/analytics/replacements` | `incoming_model_replacement_count` | 作为新装入型号出现的更换次数 |
| `/analytics/retirements` | `retired_count` | 退役数量 |
| `/analytics/retirements` | `normal_retirement_count` | 普通退役数量 |
| `/analytics/retirements` | `irreparable_retirement_count` | 不可修复来源退役数量 |
| `/analytics/operators` | `maintenance_work_order_responsibility_count` | 维修工单责任数量 |
| `/analytics/operators` | `latest_responsibility_time` | 最近责任时间，无历史责任时为 null |

### 前端展示建议

- 维修统计适合柱状图或表格；
- 更换分析应明确 `incoming_model_replacement_count` 不是故障率；
- 退役分析需区分日历服役、装机时长和飞行使用时长；
- inactive 操作员的历史责任仍应显示。

## 接口冻结说明

阶段 8 前端开发应以本文档为接口契约依据，尽量不要再改以下内容：

```text
接口路径
核心 query 参数
核心响应字段名
状态枚举值
生命周期事件类型
统计字段语义
```

如确需修改，应先完成后端测试、本文档和前端调用的同步修订。
