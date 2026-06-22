# 阶段 8.5：部件时间段追溯查询

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与代码和 SQL 保持一致。

## 1. 功能定位

生命周期追溯分为三个层次：

1. 完整生命周期：现有 `GET /api/v1/components/{component_no}/lifecycle` 展示从入库到当前或退役的全过程。
2. 查询时点追溯：`as_of_time` 是查询时点，用于重建某一时刻的位置和历史结果；默认值只用于保证 demo 稳定。
3. 时间段追溯：新增 `GET /api/v1/components/{component_no}/timeline-range`，根据 `start_time` 和 `end_time` 返回区间起止快照、区间事件和飞行统计。

新增能力只执行 `SELECT`，不修改数据库 schema、触发器、存储过程、fixture、demo 数据或写入事务。

## 2. 接口契约

```text
GET /api/v1/components/{component_no}/timeline-range
```

必填查询参数：

| 参数 | 类型 | 规则 |
|---|---|---|
| `start_time` | ISO 8601 datetime | 必填 |
| `end_time` | ISO 8601 datetime | 必填，且必须严格晚于 `start_time` |

响应 `data` 包含：

- `component`：部件编号、型号代码、型号名称和批次；
- `range`：实际查询起止时间；
- `start_snapshot`、`end_snapshot`：状态、飞机、位置、安装记录、维修状态和重建依据；
- `summary`：事件数、飞行次数和小时、安装/拆卸/维修/放行数量及区间内是否退役；
- `events`：按 `event_time` 和固定 `event_order` 排序的事件列表；

## 3. 时间区间口径

点事件采用半开区间 `[start_time, end_time)`：包含开始时间，不包含结束时间。

飞行必须完整落入查询区间，并完整落入部件安装区间：

```text
flight.takeoff_time >= start_time
flight.landing_time <= end_time
installation.installed_at <= flight.takeoff_time
installation.removed_at IS NULL
  OR flight.landing_time <= installation.removed_at
```

`flight_log` 不保存 `component_id`。部件飞行经历只能通过相同 `aircraft_id` 和安装时间区间推导。

## 4. 快照重建规则

起点和终点快照均从已记录的生命周期事件重建，主要顺序为：

```text
INBOUND -> available
REMOVE -> available（估计值，原因见下文）
INSTALL -> installed
MAINTENANCE_CREATED -> maintenance_pending
MAINTENANCE_STARTED -> under_maintenance
MAINTENANCE_COMPLETED(repaired) -> available
MAINTENANCE_COMPLETED(needs_rework) -> maintenance_pending
MAINTENANCE_RELEASED -> available
RETIREMENT -> retired
```

若该时点落入安装半开区间，状态固定为 `installed`，同时返回飞机和位置。若退役事件已经发生，则状态为 `retired`。

`installation_record` 没有保存拆卸事务的 `next_status`。因此，在拆卸后且下一条明确状态事件发生前，快照暂按 `available` 重建，并设置 `status_is_estimated = true`。这项标记用于避免把缺少历史字段支撑的推断冒充确定事实。

## 5. 事件类型

当前返回：

```text
INBOUND
INSTALL
FLIGHT
REMOVE
MAINTENANCE_CREATED
MAINTENANCE_STARTED
MAINTENANCE_COMPLETED
MAINTENANCE_RELEASED
RETIREMENT
```

不生成 `MAINTENANCE_CANCELLED` 时间线事件。当前 `maintenance_record` 只有 `status = cancelled` 和 `cancel_reason`，没有 `cancelled_at`；`completed_at` 在取消状态下必须为空。系统保留取消状态和原因，但不使用 `created_at`、`sent_at` 或其他字段伪造取消时间。

## 6. 错误和只读保证

- 时间格式不合法：HTTP 422，`REQUEST_VALIDATION_FAILED`；
- `start_time >= end_time`：HTTP 422，`INVALID_TIME_RANGE`；
- 部件不存在：HTTP 404，`RESOURCE_NOT_FOUND`；
- 未知数据库异常由统一异常处理器转换，不向前端暴露原始 SQL 或连接信息；
- 自动测试在查询前后比较 `component`、`installation_record`、`maintenance_record`、`flight_log` 和 `retirement_record` 记录数，证明查询没有写入副作用。

## 7. 前端展示

`Lifecycle.vue` 保留原有完整生命周期展示，并新增“时间段追溯查询”区域：

- 部件编号、开始时间和结束时间输入；
- 区间起点和终点状态；
- 区间统计摘要；
- 区间事件时间线；
- 取消事件时间不可用等查询口径说明。

页面明确标注：本查询为只读查询，不改变数据库数据。
