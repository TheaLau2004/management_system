# 阶段 7 API 设计说明

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与后续代码和 SQL 保持一致。

## 设计边界

阶段 7 将阶段 3-6 已验收的九张核心表、触发器、存储过程和复杂查询封装为 FastAPI 服务。后端不修改数据库 schema，不修改阶段 6 查询口径，不引入 NACA、airfoil 或气动数据模块。

数据库访问统一采用 SQLAlchemy Core + PyMySQL。查询接口使用参数绑定 SQL；写操作接口只调用阶段 4 已有存储过程，不在 Python 中拆分事务流程。

## 统一响应

成功响应包含 `success`、`message`、`data` 和 `meta`。错误响应包含 `success=false`、`message`、`error_code` 和 `details`。

## 时间口径

API 接收 ISO 8601 时间，例如 `2026-08-01T00:00:00`。当前数据库字段为无时区 `DATETIME`，按项目约定的统一业务时区解释，不宣称为 UTC。

`as_of_time` 表示统计截止时刻。同一请求只解析一次 `as_of_time`，并传递给相关查询。未传时优先使用 `DEFAULT_AS_OF_TIME`；若该变量为空，则使用服务端当前业务时间。测试环境显式设置 `2026-08-01T00:00:00`。

安装区间统一解释为半开区间 `[installed_at, removed_at)`。某安装记录在 `as_of_time` 有效，当且仅当：

```sql
ir.installed_at <= :as_of_time
AND (
  ir.removed_at IS NULL
  OR :as_of_time < ir.removed_at
)
```

生命周期接口中的 `current_location` 和 `location_as_of` 都表示 `as_of_time` 时刻的位置，不表示数据库真实当前时刻的位置。部件基础详情接口中的 `current_status`、`current_aircraft_no` 和 `current_position_code` 才表示数据库当前状态。生命周期接口不伪造任意历史状态，只返回 `database_current_status`。

## 路由总表

| 路由 | 方法 | 模块 | 数据来源 |
| --- | --- | --- | --- |
| `/` | GET | 根信息 | 应用配置 |
| `/health` | GET | 根健康检查 | 数据库连接 |
| `/api/v1/health` | GET | 健康检查 | `SELECT DATABASE()` |
| `/api/v1/info` | GET | API 信息 | 应用配置 |
| `/api/v1/aircraft` | GET | 飞机列表 | `aircraft` |
| `/api/v1/aircraft/{aircraft_no}` | GET | 飞机详情 | `aircraft` |
| `/api/v1/aircraft/{aircraft_no}/assembly` | GET | 当前装配 | Q02 口径 |
| `/api/v1/components` | GET | 部件列表 | `component` + `component_model` |
| `/api/v1/components/{component_no}` | GET | 部件详情 | 核心表 |
| `/api/v1/components/{component_no}/lifecycle` | GET | 生命周期聚合 | Q01/Q03/Q04/Q09 |
| `/api/v1/maintenance/orders` | GET | 维修工单 | `maintenance_record` |
| `/api/v1/maintenance/backlog` | GET | 维修风险 | Q08 口径 |
| `/api/v1/analytics/maintenance/models` | GET | 型号维修统计 | Q05 口径 |
| `/api/v1/analytics/maintenance/intervals` | GET | 维修间隔 | Q06 口径 |
| `/api/v1/analytics/replacements` | GET | 更换分析 | Q07 口径 |
| `/api/v1/analytics/retirements` | GET | 退役分析 | Q09 口径 |
| `/api/v1/analytics/operators` | GET | 操作员责任 | Q10 口径 |
| `/api/v1/operations/install` | POST | 安装 | `sp_install_component` |
| `/api/v1/operations/remove` | POST | 拆卸 | `sp_remove_component` |
| `/api/v1/operations/replace` | POST | 更换 | `sp_replace_component` |
| `/api/v1/operations/maintenance/create` | POST | 创建维修 | `sp_create_maintenance_order` |
| `/api/v1/operations/maintenance/start` | POST | 开始维修 | `sp_start_maintenance` |
| `/api/v1/operations/maintenance/complete` | POST | 完成维修 | `sp_complete_maintenance` 或 `sp_complete_irreparable_and_retire` |
| `/api/v1/operations/maintenance/cancel` | POST | 取消维修 | `sp_cancel_maintenance` |
| `/api/v1/operations/maintenance/release` | POST | 解除待维修 | `sp_release_maintenance_pending` |
| `/api/v1/operations/retire` | POST | 退役 | `sp_retire_component` |

## 聚合接口

- `/api/v1/components/{component_no}/lifecycle` 聚合 Q01、Q03、Q04 和与该部件相关的 Q09 信息。
- `/api/v1/aircraft/{aircraft_no}/assembly` 聚合当前装配、当前安装时长、当前安装飞行时长和生命周期飞行时长。
- `/api/v1/analytics/replacements` 同时返回飞机位置维度和新装入型号维度。

## 生命周期事件类型

API 只输出具有真实时间字段的事件：`INBOUND`、`INSTALL`、`REMOVE`、`MAINTENANCE_CREATED`、`MAINTENANCE_STARTED`、`MAINTENANCE_COMPLETED`、`MAINTENANCE_RELEASED`、`RETIRED`。

`cancelled` 工单仅通过 `database_current_status` 和 `cancel_reason` 展示，不生成 `MAINTENANCE_CANCELLED`，不推导取消时间。历史生命周期查询只返回 `created_at <= as_of_time` 的工单；`started_at`、`completed_at`、`result` 只有在对应时间不晚于 `as_of_time` 时才展示。

## 飞行区间条件

部件飞行统计必须满足完整覆盖规则：

```sql
fl.aircraft_id = ir.aircraft_id
AND ir.installed_at <= fl.takeoff_time
AND (
  ir.removed_at IS NULL
  OR fl.landing_time <= ir.removed_at
)
```

若传入查询范围，还必须满足：

```sql
flight_start <= fl.takeoff_time
AND fl.landing_time <= flight_end
```

## 特殊解释边界

- Q08 `missing_order.waiting_since` 是演示性近似等待起点，响应包含 `waiting_since_is_estimate=true`。
- Q07 `incoming_model_replacement_count` 表示“作为新装入型号出现的更换次数”，不表示故障率、被拆下次数或真实可靠性。
- 维修统计比例分母为 0 时返回 `null`，不返回 `NaN`、`Infinity` 或字符串 `"NULL"`。
- Q09 `as_of_time` 只用于筛选截至该时点已经发生的退役记录；每个退役部件的日历服役、装机时长和飞行使用时长都截止到该部件自己的 `retired_at`。

## Q03 装机时长公式

参与统计前提：

```sql
ir.installed_at <= :as_of_time
```

`closed_installation_hours` 只统计 `removed_at <= as_of_time` 的已关闭区间。

`active_installation_hours` 统计在 `as_of_time` 时刻有效的区间：

```sql
ir.installed_at <= :as_of_time
AND (
  ir.removed_at IS NULL
  OR :as_of_time < ir.removed_at
)
```

`total_installation_hours` 使用：

```sql
TIMESTAMPDIFF(
  HOUR,
  ir.installed_at,
  LEAST(COALESCE(ir.removed_at, :as_of_time), :as_of_time)
)
```

对同一部件，应满足：

```text
closed_installation_hours + active_installation_hours = total_installation_hours
```

## HTTP 错误映射

| 场景 | HTTP | 错误码示例 |
| --- | ---: | --- |
| 资源不存在 | 404 | `COMPONENT_NOT_FOUND` |
| 参数校验失败 | 422 | `REQUEST_VALIDATION_FAILED` |
| 业务参数不合理 | 400 | `INVALID_TIME_RANGE` |
| 数据库业务拒绝 | 409 | `DATABASE_OPERATION_REJECTED` |
| 权限或 SQL 结构异常 | 500 | `DATABASE_STATEMENT_FAILED` |
| 未预期异常 | 500 | `UNEXPECTED_ERROR` |

500 响应不返回 SQL 全文、数据库连接串、密码或 Python 完整堆栈。

## 配置与数据库 URL

数据库 URL 使用 `sqlalchemy.URL.create()` 构造，避免密码中包含 `@`、`:`、`/`、`#`、`%` 时破坏 URL 解析。安全展示 URL 使用 `***` 隐藏密码。

环境变量优先级为：

```text
系统环境变量 > backend/.env > 根目录 .env
```

`backend/.env` 是局部覆盖文件；正式推荐使用根目录 `.env`。
