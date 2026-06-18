# 项目一 NACA 移除修改计划

本文档依据 `docs/naca-removal-audit.md` 制定。目标是让项目一完全回归“航空部件生命周期与维修管理系统”，不开始项目二，也不修改任何数据库实例。

## 1. 整文件删除清单

本轮不计划删除任何文件。

原因：

- 未发现纯 NACA 专属 SQL、导入器、API、前端页面或测试文件；
- 命中文件主体仍属于项目一，只是混入了 NACA 设计段落或说明；
- 按最小修改原则，采用局部删除或改写。

## 2. 局部修改清单

| 文件 | 修改内容 |
|---|---|
| `AGENTS.md` | 删除项目一基线中的 NACA 数据表述，明确项目一不包含 NACA 模块 |
| `database-class-diagram.puml` | 删除 NACA 类、关系和注释；同步修正早期类图中 `is_retired`、`total_flight_hours` 等过时字段 |
| `docs/requirements-traceability.md` | 删除 NACA 来源和需求项，保留教师性能实验要求；重排后续编号 |
| `docs/business-assumptions.md` | 删除 NACA 定位、关联范围、失败批次清理等项目二内容 |
| `docs/logical-schema.md` | 删除 NACA 逻辑实体、关系、字段、追溯路径和待确认项 |
| `docs/data-dictionary.md` | 删除 NACA 专属表字典、字段和一致性检查 |
| `docs/er-diagram.puml` | 删除 NACA 实体、关系和注释 |
| `docs/ai-audit-log.md` | 将 NACA 关联假设改为项目范围纠偏审计记录 |
| `docs/project-status.md` | 删除 NACA 导入待办，记录项目一最终边界 |
| `database/02_core_schema.sql` | 仅修改头部注释，不改建表语句 |
| `database/phase4_test/01_stage3_schema_for_stage4_test.sql` | 仅修改头部注释，不改建表语句 |
| `database/phase4_test/README.md` | 删除 NACA 数据导入表述 |
| `docs/phase3-ddl-notes.md` | 删除 NACA 表述，改为非核心扩展表 |
| `docs/phase3-test-report.md` | 删除 NACA 表名残留，改为非核心扩展表说明 |
| `docs/phase4-test-report.md` | 删除“NACA 原始数据”表述，改为外部工程数据 |

## 3. 明确保留清单

以下文件未发现 NACA 功能依赖，原则上不改动业务逻辑：

- 阶段 3 核心 schema 与 seed：`database/02_core_schema.sql`、`database/03_core_seed.sql`。其中 `02` 只允许注释修正。
- 阶段 4 对象和测试：`database/07_phase4_precheck.sql` 至 `database/16_phase4_verification.sql`、`database/phase4_test/`。其中测试库结构脚本和 README 只允许注释/说明修正。
- 阶段 5 事务文件和文档：`database/17_phase5_transaction_precheck.sql`、`database/18_phase5_transaction_tests.sql`、`database/19_phase5_transaction_verification.sql`、`docs/phase5-*`。本次不改。
- 后端 `backend/main.py`：未发现 NACA 路由或导入。
- 前端 `frontend/src`：未发现 NACA 页面、菜单或 API 调用。

## 4. 风险清单

- ER 图和类图删除实体后，必须确认没有断开的关系线。
- 数据字典删除章节后，必须确认章节编号和一致性检查不再引用 NACA。
- 需求追踪矩阵删除 R42/R43 后，必须确认后续编号或引用不冲突。
- `component_model.category`、`design_life_hours`、`maintenance_interval_hours` 属于项目一核心设计，不得误删。
- 通用性能实验属于教师硬性要求，不得因删除 NACA 而删除。
- `.env.example`、README、AGENTS 中不得继续引导项目一读取 `NACAdata`。
- 不得修改阶段 4、阶段 5 已验收的触发器、过程和事务语义。
- 本轮不连接数据库；若实际部署库存在 NACA 表，只能记录人工处理建议。

## 5. 阶段 6 前置规划

阶段 6 只规划项目一复杂业务查询，不创建 SQL 文件。建议查询清单：

| 编号 | 查询主题 |
|---|---|
| Q01 | 部件完整生命周期时间线 |
| Q02 | 飞机当前装配清单 |
| Q03 | 部件累计装机时长 |
| Q04 | 部件关联飞行次数与飞行时长 |
| Q05 | 部件型号维修次数、平均维修时长和结果分布 |
| Q06 | 飞机位置或部件型号更换频率排行 |
| Q07 | `maintenance_pending` / `open` / `in_progress` 维修积压清单 |
| Q08 | 退役原因、服役周期和不可修复退役分析 |
| Q09 | 操作员安装、拆卸、维修、审批业务量 |
| Q10 | 生命周期状态异常审计查询 |
