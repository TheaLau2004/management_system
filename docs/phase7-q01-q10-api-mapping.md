# 阶段 7 Q01-Q10 到 API 映射

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与后续代码和 SQL 保持一致。

| 查询 | 后端接口 | 前端模块 | 说明 |
| --- | --- | --- | --- |
| Q01 | `GET /api/v1/components/{component_no}/lifecycle` | 部件生命周期页 | 返回生命周期时间线，不生成 `MAINTENANCE_CANCELLED` |
| Q02 | `GET /api/v1/aircraft/{aircraft_no}/assembly` | 飞机装配页 | 当前装配清单，统计截止到同一个 `as_of_time` |
| Q03 | `GET /api/v1/components/{component_no}/lifecycle` | 部件生命周期页 | 作为 `usage_summary` 中的装机时长摘要，按 `as_of_time` 截断 |
| Q04 | `GET /api/v1/components/{component_no}/lifecycle` | 部件生命周期页 | 飞行次数与飞行小时，使用完整覆盖规则 |
| Q05 | `GET /api/v1/analytics/maintenance/models` | 维修分析 | 型号维修统计，比例分母为 0 时返回 `null` |
| Q06 | `GET /api/v1/analytics/maintenance/intervals` | 维修分析 | 第一次 completed 维修不构成间隔样本 |
| Q07 | `GET /api/v1/analytics/replacements` | 综合统计 | 返回位置维度和新装入型号维度 |
| Q08 | `GET /api/v1/maintenance/backlog` | 维修管理 | `missing_order.waiting_since` 标记为近似值 |
| Q09 | `GET /api/v1/analytics/retirements` | 综合统计 | `as_of_time` 筛选已发生退役，每个退役部件统计截止到自身 `retired_at` |
| Q10 | `GET /api/v1/analytics/operators` | 综合统计 | inactive 操作员历史责任仍保留 |

`/api/v1/components/{component_no}/lifecycle` 是主要聚合接口，组合 Q01、Q03、Q04 和部件相关退役信息，避免前端生命周期详情页连续请求多个碎片接口。

历史查询中，生命周期接口的 `current_location` 表示 `as_of_time` 时刻的位置；`component.database_current_status` 表示数据库当前业务状态直接记录，不伪造任意历史状态。
