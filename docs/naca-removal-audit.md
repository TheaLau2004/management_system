# 项目一 NACA 移除审计报告

本文档记录项目范围纠偏的只读审计结果。根据教师确认，项目一为“航空部件生命周期与维修管理系统”，NACA 翼型数据属于项目二，不属于项目一。本报告中的 “NACA” 字样仅用于说明误加入内容的来源、分类和处理方式，不代表项目一继续保留该功能模块。

## 1. 审计范围

已审计项目目录 `C:\management_system` 下的源码、SQL、文档、配置和前后端文件，排除了 `.git/`、`.venv/`、`node_modules/`、`dist/`、`build/`、`__pycache__/` 等缓存或构建产物，并且未读取 `.env`。

重点检索词包括：

```text
NACA, naca, airfoil, Airfoil, 翼型, 极曲线, polar, Reynolds, 雷诺数,
Ncrit, airfoil_coordinate, airfoil_polar_condition, airfoil_polar_point,
component_model_airfoil, NACAdata, foils
```

`CL`、`CD`、`Cm` 等短词在普通代码中误命中较多，本轮仅在已经命中 NACA 强特征的文件中作为辅助判断，不作为独立删除依据。

## 2. 命中清单

| 文件 | 命中内容摘要 | 分类 | 建议动作 | 是否影响阶段 3-5 |
|---|---|---|---|---|
| `AGENTS.md` | 当前项目基线和阶段纪律中仍提到 NACA 数据或导入 | B | 局部修改为项目一不包含 NACA 模块 | 否 |
| `database-class-diagram.puml` | `Airfoil`、`AirfoilCoordinate`、`AirfoilPolarCondition`、`AirfoilPolarPoint`、`ComponentModelAirfoil` 及其关系 | B | 删除 NACA 类和关系，保留项目一核心类图 | 否 |
| `docs/requirements-traceability.md` | 要求来源包含 NACA 文件；R42、R43 为 NACA 需求和假设 | B | 删除 NACA 要求，改为记录项目一边界纠偏 | 否 |
| `docs/business-assumptions.md` | A1、A10、A11 等段落将 NACA 定位为工程数据支撑模块 | B | 删除 NACA 定位与关联假设，保留通用生命周期和性能实验假设 | 否 |
| `docs/logical-schema.md` | 逻辑结构中设计 NACA 支撑实体、关系、唯一性和后续确认项 | B | 删除 NACA 实体、关系和生命周期追溯中的 NACA 路径 | 否 |
| `docs/data-dictionary.md` | `naca_import_batch`、`airfoil`、`airfoil_coordinate`、`airfoil_polar_condition`、`airfoil_polar_point`、`component_model_airfoil` 字段字典 | B | 删除 NACA 专属表字典和相关一致性检查 | 否 |
| `docs/er-diagram.puml` | ER 图中包含 NACA 导入批次、翼型、坐标、极线和型号-翼型关联 | B | 删除 NACA 实体和关系，保留生命周期核心 ER 图 | 否 |
| `docs/ai-audit-log.md` | 审计模板中要求说明 NACA 与部件型号关联假设 | B | 改为记录“NACA 模块误加入并移除”的纠偏案例 | 否 |
| `docs/project-status.md` | 已确认条件和待办中提到 NACA 数据导入 | B | 删除 NACA 待办并记录项目一边界纠偏 | 否 |
| `database/02_core_schema.sql` | 文件头说明“不创建 NACA 表” | B | 改为“不创建非核心扩展表”，不改 SQL 对象 | 是，仅注释 |
| `database/phase4_test/01_stage3_schema_for_stage4_test.sql` | 文件头说明“不创建 NACA 表” | B | 改为“不创建非核心扩展表”，不改 SQL 对象 | 是，仅注释 |
| `database/phase4_test/README.md` | 测试库说明中禁止导入 NACA 大数据 | B | 改为禁止导入项目外部大数据或性能扩增数据 | 是，仅文档 |
| `docs/phase3-ddl-notes.md` | 阶段 3 说明中提到未创建 NACA 表 | B | 改为未创建非核心扩展表 | 是，仅文档 |
| `docs/phase3-test-report.md` | 报告列出未出现的 NACA 表名 | B | 改为未出现非核心扩展表，不列 NACA 表名 | 是，仅文档 |
| `docs/phase4-test-report.md` | 说明夹具不是 NACA 原始数据 | B | 改为不是外部工程数据 | 是，仅文档 |

## 3. 特别问题回答

1. 当前数据库核心 schema 是否实际创建过 NACA 表：未发现。`database/02_core_schema.sql` 和阶段 4 测试库结构脚本只定义九张生命周期核心表。
2. 当前阶段 4、5 测试库重建链是否引用 NACA：未发现功能性引用。只有文档或注释中的保护性描述。
3. 当前正式库是否可能存在 NACA 表：本轮未连接数据库，不能确认已部署实例。若人工检查发现正式库存在 NACA 表，应记录 `DEPLOYED_NACA_OBJECT_REQUIRES_MANUAL_DECISION`，不得自动删除。
4. 后端是否存在 NACA 路由、模型、服务、导入脚本：未发现强特征命中。
5. 前端是否存在 NACA 页面、菜单、API 调用：未发现强特征命中。
6. ER 图、类图和数据字典中有哪些 NACA 实体：`naca_import_batch`、`airfoil`、`airfoil_coordinate`、`airfoil_polar_condition`、`airfoil_polar_point`、`component_model_airfoil`。
7. 项目计划中哪些未来阶段错误包含 NACA：阶段 7 数据导入、阶段 10 性能实验和部分后续确认项曾包含 NACA 导入或查询，应改为项目一复杂查询和通用数据库性能实验。
8. 性能实验设计中哪些属于 NACA，哪些属于通用数据库性能：NACA 表扩增、翼型查询属于项目二，应移除；1万、10万、100万数据规模实验、索引优化、生命周期/飞行/维修查询性能属于项目一，应保留。
9. 是否存在共享文件，被项目一和项目二同时使用：未发现实际共享源码；仅早期设计文档误把项目二数据纳入项目一。
10. 删除 NACA 后是否会破坏任何 import、外键、路由或构建过程：预计不会。当前阶段 3-5 已验收 SQL 未创建 NACA 表，后端和前端未发现 NACA 实现。

## 4. 初步结论

本轮没有发现需要整文件删除的纯 NACA 实现文件。需要处理的是早期设计文档、图文件和少量注释/报告中的误加入内容。阶段 3-5 核心 SQL 对象、触发器、过程、测试和事务验证不依赖 NACA，原则上保持有效。
