# 阶段 7 API 测试报告

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与后续代码和 SQL 保持一致。

## 测试数据库策略

自动化测试只连接 `aviation_maintenance_stage4_test`。必须显式设置：

```powershell
$env:ALLOW_TEST_DB_REBUILD="true"
```

pytest session 开始时才会按以下顺序重建测试库并加载 fixture：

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
```

测试不连接正式库 `aviation_maintenance`，不连接性能库 `aviation_maintenance_perf`。写操作测试使用 `APITEST-` 编号，QTEST 固定数据只用于查询断言。

## 测试命令

```powershell
cd C:\management_system
$env:ALLOW_TEST_DB_REBUILD="true"
.\.venv\Scripts\python.exe -m pytest -q backend\tests
Remove-Item Env:ALLOW_TEST_DB_REBUILD
```

没有 `ALLOW_TEST_DB_REBUILD=true` 时，pytest 不会重建测试库。

## 实际结果

```text
16 passed, 4 warnings
```

警告来自当前 FastAPI/Starlette TestClient 对 `httpx` 的兼容提示，以及 Starlette 对 422 常量名称的弃用提示，不影响阶段 7 API 功能。

## 查询接口覆盖

| 覆盖项 | 结果 |
| --- | --- |
| `/api/v1/health` 使用测试库 | PASS |
| `/docs` 可访问 | PASS |
| `/openapi.json` 可访问 | PASS |
| Q01 生命周期事件数与类型 | PASS |
| cancelled 工单不生成时间线事件 | PASS |
| Q02 飞机当前装配 | PASS |
| Q05 型号维修统计 | PASS |
| Q06 维修间隔 | PASS |
| Q07 更换分析 | PASS |
| Q08 维修风险 | PASS |
| Q09 退役分析 | PASS |
| Q10 操作员责任统计 | PASS |
| 404 和参数校验 | PASS |
| 历史 `as_of_time` 生命周期快照 | PASS |
| Q03 历史区间截断 | PASS |
| Q02 半开区间边界 | PASS |
| Q04 指定飞行区间 5 次/8.5 小时 | PASS |
| Q09 三类时间指标 | PASS |
| Q10 无历史责任时间为 `null` | PASS |
| OpenAPI 核心接口响应 schema | PASS |

## 写操作覆盖

| API | 存储过程 | 结果 |
| --- | --- | --- |
| `/api/v1/operations/install` | `sp_install_component` | PASS |
| `/api/v1/operations/remove` | `sp_remove_component` | PASS |
| `/api/v1/operations/replace` | `sp_replace_component` | PASS |
| `/api/v1/operations/maintenance/create` | `sp_create_maintenance_order` | PASS |
| `/api/v1/operations/maintenance/start` | `sp_start_maintenance` | PASS |
| `/api/v1/operations/maintenance/complete` | `sp_complete_maintenance` | PASS |
| `/api/v1/operations/maintenance/cancel` | `sp_cancel_maintenance` | PASS |
| `/api/v1/operations/maintenance/release` | `sp_release_maintenance_pending` | PASS |
| `/api/v1/operations/retire` | `sp_retire_component` | PASS |
| `/api/v1/operations/maintenance/complete` irreparable 分支 | `sp_complete_irreparable_and_retire` | PASS |

`irreparable` 分支在接口实现中调用 `sp_complete_irreparable_and_retire`，不会先单独完成维修再单独退役。

## 业务冲突覆盖

| 场景 | 结果 |
| --- | --- |
| 重复安装同一已安装部件 | HTTP 409 |
| 同一飞机同一 active position 被占用 | HTTP 409 |
| 退役部件再次安装 | HTTP 409 |

错误响应使用稳定 `DATABASE_BUSINESS_CONFLICT`，未知数据库错误不向前端泄露原始 SQL 或连接信息。

## 数据安全结论

- 未输出真实数据库密码；
- 未提交 `.env`；
- 未修改正式库；
- 未修改性能库；
- 未引入 NACA；
- 未进入 Vue 前端开发；
- 未生成性能测试数据。
