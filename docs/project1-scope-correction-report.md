# 项目一范围纠偏报告

## 1. 错误来源

早期执行计划曾误以为项目一和项目二都需要使用 NACA 翼型气动数据，因此在项目一的需求、逻辑设计、ER 图、类图和数据字典中加入了翼型、坐标、极线、气动性能和型号-翼型关联等内容。

经教师确认：

- 项目一：航空部件生命周期与维修管理系统；
- 项目二：NACA 翼型数据相关项目。

因此，NACA 数据只属于项目二，不属于项目一。

## 2. 正确项目边界

项目一当前唯一业务边界为：

- 飞机基础资料；
- 部件型号；
- 具体部件；
- 部件安装、拆卸、更换历史；
- 维修工单与维修状态；
- 维修解除；
- 飞行记录；
- 部件退役；
- 操作员与权限；
- 生命周期追溯；
- 事务、并发、约束、审计、复杂查询和数据库查询性能测试。

项目一不再包含翼型库、翼型坐标、极线条件、极线点、气动系数、型号-翼型映射、相关导入脚本、接口、页面或性能实验。

## 3. 全仓库审计范围

审计范围覆盖 `C:\management_system` 下的 SQL、Markdown、PlantUML、后端、前端、配置和项目说明文件。审计时排除了 `.git/`、`.venv/`、`node_modules/`、`dist/`、`build/`、`__pycache__/` 等缓存或构建产物，并且没有读取 `.env`。

新增审计材料：

- `docs/naca-removal-audit.md`
- `docs/naca-removal-plan.md`

## 4. 删除的文件

本轮未删除任何文件。

原因：没有发现纯 NACA 专属实现文件；命中文件主体仍属于项目一，只是混入了错误设计段落或说明，适合局部修改。

## 5. 局部修改的文件

| 文件 | 修改内容 |
|---|---|
| `AGENTS.md` | 将项目一范围改为只聚焦生命周期与维修管理，不再提及单独数据模块 |
| `database-class-diagram.puml` | 移除 NACA 类与关系，修正为项目一核心类图 |
| `docs/requirements-traceability.md` | 移除 NACA 来源和需求项 |
| `docs/business-assumptions.md` | 移除 NACA 定位、关联范围和数据真实性要求 |
| `docs/logical-schema.md` | 移除 NACA 逻辑实体、关系、追溯路径和待确认项 |
| `docs/data-dictionary.md` | 移除 NACA 专属表和字段字典 |
| `docs/er-diagram.puml` | 移除 NACA 实体、关系和说明 |
| `docs/ai-audit-log.md` | 将原 NACA 关联假设改为项目范围纠偏审计事项 |
| `docs/project-status.md` | 移除 NACA 导入待办，改为阶段 6 项目一查询规划 |
| `database/02_core_schema.sql` | 仅将注释改为“不创建非核心扩展表” |
| `database/phase4_test/01_stage3_schema_for_stage4_test.sql` | 仅将注释改为“不创建非核心扩展表” |
| `database/phase4_test/README.md` | 移除 NACA 数据导入表述 |
| `docs/phase3-ddl-notes.md` | 移除 NACA 表述，改为非核心扩展表 |
| `docs/phase3-test-report.md` | 移除 NACA 表名残留，改为非核心扩展表说明 |
| `docs/phase4-test-report.md` | 移除“NACA 原始数据”表述，改为项目外部工程数据 |

## 6. 明确保留的文件

以下阶段 3-5 核心文件未发现 NACA 功能依赖，保持业务逻辑有效：

- `database/03_core_seed.sql`
- `database/04_core_valid_tests.sql`
- `database/05_core_invalid_tests.sql`
- `database/06_core_cleanup.sql`
- `database/07_phase4_precheck.sql`
- `database/08_phase4_schema_extensions.sql`
- `database/09_phase4_triggers.sql`
- `database/10_phase4_procedures.sql`
- `database/11_phase4_security.sql`
- `database/12_phase4_test_fixture.sql`
- `database/13_phase4_valid_tests.sql`
- `database/14_phase4_invalid_tests.sql`
- `database/14_phase4_invalid_test_plan.md`
- `database/15_phase4_concurrency_tests.md`
- `database/16_phase4_verification.sql`
- `database/17_phase5_transaction_precheck.sql`
- `database/18_phase5_transaction_tests.sql`
- `database/19_phase5_transaction_verification.sql`
- `docs/phase5-transaction-design.md`
- `docs/phase5-test-report.md`

`database/02_core_schema.sql` 和 `database/phase4_test/01_stage3_schema_for_stage4_test.sql` 只修改了文件头注释，没有改变表结构。

## 7. 数据库 schema 是否实际受影响

仓库中的核心 schema 只创建九张生命周期核心表：

```text
aircraft
component_model
component
installation_record
maintenance_record
maintenance_release_record
flight_log
retirement_record
operator_user
```

未发现可执行 SQL 中实际创建 NACA 表。阶段 3-5 已验收的触发器、存储过程、测试和事务文件不依赖 NACA。

本轮没有连接 MySQL，没有执行迁移，没有修改任何数据库实例。

## 8. 后端是否实际受影响

未发现后端 NACA 路由、模型、服务、导入器、解析器或配置引用。`backend/main.py` 未命中相关强特征词。

## 9. 前端是否实际受影响

未发现前端 NACA 页面、菜单、API 模块、组件、mock 数据或图表引用。`frontend/src` 未命中相关强特征词。

## 10. ER 图和类图调整

`docs/er-diagram.puml` 已删除以下实体和关系：

- `naca_import_batch`
- `airfoil`
- `airfoil_coordinate`
- `airfoil_polar_condition`
- `airfoil_polar_point`
- `component_model_airfoil`

`database-class-diagram.puml` 已删除 NACA 类和关系，并同步修正早期类图中与阶段 1 冻结规则冲突的 `is_retired`、`total_flight_hours`、`flight_hours` 表达。

保留的项目一核心关系包括：

- `component_model 1:N component`
- `component 1:N installation_record`
- `aircraft 1:N installation_record`
- `component 1:N maintenance_record`
- `component 1:N maintenance_release_record`
- `aircraft 1:N flight_log`
- `component 1:0..1 retirement_record`
- `operator_user` 与安装、拆卸、维修、解除待维修、退役审批记录的责任关系

## 11. 阶段 0-2 调整情况

阶段 0-2 是本轮纠偏的主要修改范围：

- 需求追踪矩阵删除项目二数据来源和 NACA 需求；
- 业务假设删除 NACA 定位与关联范围；
- 逻辑结构删除 NACA 支撑实体；
- 数据字典删除 NACA 表字段；
- ER 图和类图删除 NACA 模块；
- 项目状态改为准备进入阶段 6 复杂业务查询。

## 12. 阶段 3-5 是否保持有效

阶段 3-5 仍然有效。

理由：

- 阶段 3 核心 schema 实际只围绕九张生命周期核心表；
- 阶段 4 的生成列、唯一索引、触发器、存储过程、权限、合法/非法测试、并发测试未依赖 NACA；
- 阶段 5 事务选择、测试和严格 verification 未依赖 NACA；
- 本轮没有修改 `database/08_phase4_schema_extensions.sql`、`database/09_phase4_triggers.sql`、`database/10_phase4_procedures.sql` 或阶段 5 事务 SQL。

## 13. 是否修改任何数据库实例

没有。本轮仅修改仓库文件，没有连接数据库，没有执行 SQL，没有修改 `aviation_maintenance`、`aviation_maintenance_perf` 或 `aviation_maintenance_stage4_test`。

## 14. 是否存在需人工处理的已部署 NACA 对象

本轮未连接数据库，因此不能确认已部署实例是否存在 NACA 表。

如果人工检查正式库或测试库发现已部署 NACA 表，应记录：

```text
DEPLOYED_NACA_OBJECT_REQUIRES_MANUAL_DECISION
```

不得由本轮自动删除。

## 15. 残留搜索结果

修改后再次搜索 NACA、airfoil、翼型、极曲线、polar、Reynolds、Mach、Ncrit、NACAdata、foils 等关键词。

结果：

- 项目一业务文件、SQL、后端、前端、配置、ER 图和类图未发现 NACA 功能性残留；
- `docs/logical-schema.md` 中出现的 `Mach` 为文件名 `component-state-machine.md` 的子串误命中，不是业务内容；
- 允许保留的命中仅存在于本次纠偏审计、计划和报告文件中，用于说明错误来源和移除过程。

## 16. 静态验证结果

已完成不连接数据库的静态检查：

- ER 图和类图均存在 `@startuml` 与 `@enduml`；
- ER 图和类图未残留 NACA 实体或关系；
- 后端未发现 NACA 路由、服务、导入脚本或配置引用；
- 前端未发现 NACA 页面、菜单、API 调用或 mock 引用；
- `.env.example`、`.gitignore`、`README.md`、`AGENTS.md` 未发现 NACA 数据路径残留；
- 阶段 4 和阶段 5 核心 SQL 未被本轮业务逻辑修改。

未执行会写入数据库或生成构建产物的测试。本报告不声称前端或后端构建已通过。

## 17. 项目一当前最终功能边界

项目一当前回归为航空部件生命周期与维修管理系统，功能边界包括：

- 部件型号和部件实例管理；
- 飞机资料管理；
- 部件安装、拆卸、更换；
- 维修工单创建、开始、完成、取消和解除待维修；
- 飞行日志登记；
- 部件飞行使用统计；
- 部件退役；
- 操作员和权限；
- 生命周期追溯；
- 数据库约束、触发器、事务、并发测试；
- 复杂业务查询；
- 1万、10万、100万数据库查询性能实验。

## 18. 阶段 6 前置规划

阶段 6 只规划项目一复杂业务查询，不创建阶段 6 SQL 文件。建议查询清单如下：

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

## 19. 是否具备进入阶段 6 的条件

具备。前提是人工审查并确认本次范围纠偏符合教师要求，且不需要对已部署数据库中的潜在历史对象执行人工清理。
