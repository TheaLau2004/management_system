# Demo 演示数据库脚本说明

本文档正文使用中文，数据库名、表名、字段名、过程名和状态枚举保留英文，以便与现有 SQL、FastAPI 和 Vue 代码保持一致。

## 1. 目的

`aviation_maintenance_demo` 是项目一答辩、录屏和人工演示专用数据库。它使用与阶段 3—7 已验收基线一致的 schema、constraint、trigger 和 procedure，但只包含编号清晰、原因可读的 `DEMO-*` 合成演示数据。

演示数据不是真实航空运维数据，型号寿命采用课程演示缩放口径，不能作为适航或可靠性结论。

## 2. 数据库职责边界

| 数据库 | 职责 | 是否允许 demo reset/seed |
| --- | --- | --- |
| `aviation_maintenance_demo` | 答辩、录屏、8.3 写操作演示 | 允许 |
| `aviation_maintenance_stage4_test` | pytest、规则测试、查询回归 | 禁止 |
| `aviation_maintenance_perf` | 1 万、10 万、100 万性能实验 | 禁止 |
| `aviation_maintenance` | 正式业务库 | 禁止 |

> **安全警告**
>
> 禁止在正式库、测试库、性能库上执行 demo reset / seed。  
> 禁止使用 `mysql --force` 或任何遇错继续选项。  
> 不得在命令行、脚本或 README 中写入真实数据库密码。

## 3. 文件职责

- `00_create_demo_database.sql`：首次创建空的 `aviation_maintenance_demo`。
- `01_demo_reset.sql`：删除并重建 demo 库；只用于重新开始演示数据构建。
- `01a_demo_schema.sql`：创建九张核心表，并加载阶段 4 已验收的扩展、触发器和过程。
- `02_demo_seed.sql`：写入基础实体并通过业务过程回放完整生命周期。
- `03_demo_verify.sql`：只读检查数量、状态、飞行小时、backlog、退役和一致性。
- `04_demo_scale_10k.sql`：在基础 seed 后追加约 1 万条 `DEMO-SCALE-*` 确定性合成记录，并执行规模与一致性检查。
- `05_demo_perf_queries.sql`：只读执行六类核心查询的 `EXPLAIN ANALYZE` 和结果查询，不写入业务数据。

当前冻结九表为：

```text
aircraft
component_model
operator_user
component
installation_record
maintenance_record
maintenance_release_record
flight_log
retirement_record
```

`operation_audit_log` 未出现在当前可执行 DDL、数据字典、后端查询或阶段 3—7 验收结果中，因此 demo schema 不重新引入该扩展表。

## 4. 执行环境要求

- MySQL 8.0.45；
- 使用 MySQL 客户端默认的遇错停止模式；
- 从项目根目录 `C:\management_system` 执行；
- 使用本地安全连接配置或 login-path，不在命令中传递明文密码；
- `01a_demo_schema.sql` 使用 MySQL 客户端的 `SOURCE` 命令加载：
  - `database/08_phase4_schema_extensions.sql`
  - `database/09_phase4_triggers.sql`
  - `database/10_phase4_procedures.sql`

因为使用了 `SOURCE`，不要把 `01a_demo_schema.sql` 当作普通 SQLAlchemy 迁移或逐句复制到不支持 `SOURCE` 的执行器。

## 5. 首次创建顺序

必须从 `C:\management_system` 项目根目录执行，`YOUR_LOCAL_LOGIN_PATH` 替换为本机已安全配置的管理连接名。`01a_demo_schema.sql` 内部还会继续 `SOURCE database/08_phase4_schema_extensions.sql` 等冻结文件，因此不要在 `database/demo` 目录下执行：

```powershell
cd C:\management_system
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/00_create_demo_database.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/01a_demo_schema.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/02_demo_seed.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/03_demo_verify.sql"
```

首次创建时不需要运行 `01_demo_reset.sql`。

## 6. 重置与重建顺序

需要恢复到确定性演示初始状态时执行：

```powershell
cd C:\management_system
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/01_demo_reset.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/01a_demo_schema.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/02_demo_seed.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/03_demo_verify.sql"
```

不要在已经有数据的 demo 库上直接重跑 `02_demo_seed.sql`。seed 会检查九张表是否为空；发现已有记录时会故意报错并停止。

### 6.1 可选的 1 万级规模扩展与查询验证

`03_demo_verify.sql` 包含基础 seed 的精确数量预期，必须在规模扩展前运行。扩展完成后，数量和一致性改由 `04_demo_scale_10k.sql` 末尾的检查验收；不要把扩展后出现的基础总数 `MISMATCH` 误判为规模数据非法。

必须从 `C:\management_system` 项目根目录执行：

```powershell
cd C:\management_system
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/01_demo_reset.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/01a_demo_schema.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/02_demo_seed.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/03_demo_verify.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/04_demo_scale_10k.sql"
mysql --login-path=YOUR_LOCAL_LOGIN_PATH --default-character-set=utf8mb4 -e "SOURCE database/demo/05_demo_perf_queries.sql"
```

`04_demo_scale_10k.sql` 不删除现有样例。若检测到不完整的 `DEMO-SCALE-*` 数据，它会故意停止；由于核心历史禁止物理删除，应从 `01_demo_reset.sql` 开始完整重建。禁止使用 `mysql --force`，也不得在命令、脚本或文档中写入真实密码。

## 7. 失败处理

触发器禁止物理删除核心历史，且业务过程内部会独立提交，所以 seed 不是一个覆盖全文件的单事务。

如果 `01a_demo_schema.sql` 或 `02_demo_seed.sql` 中途失败：

1. 立即停止，不得使用 `--force` 继续；
2. 保存首次错误信息；
3. 不得从失败行继续，也不得直接重跑 seed；
4. 人工确认目标确实是 `aviation_maintenance_demo`；
5. 从 `01_demo_reset.sql` 开始完整重建；
6. 最后重新运行全部 verify。

## 8. 业务快照与数据故事

统一业务快照为：

```text
2026-08-01T00:00:00
```

核心数据规模：

```text
3 架飞机
5 个部件型号
13 个部件
6 名操作员
17 条安装记录
14 条飞行记录
11 张维修工单
1 条解除待维修记录
3 条退役记录
```

主展示部件 `DEMO-C-HYD-001` 经历首次安装、压力波动拆卸、纠正维修、转装、计划维修和重新安装。截至快照累计 11 次飞行、96 小时，设计寿命使用率约 60%。

`DEMO-AC-01` 当前装配 5 个部件，形成约 60%、80%、40%、40% 和 8% 的寿命比例对比。

维修积压固定包含：

- `DEMO-C-HYD-003`：`open`，待开始维修；
- `DEMO-C-AVN-002`：`in_progress`，维修中超期；
- `DEMO-C-FUEL-003`：`maintenance_pending`，缺少活动工单。

退役数据包含两条普通退役和一条不可修复退役；不可修复记录通过 `sp_complete_irreparable_and_retire` 与来源工单同事务生成。

## 9. verify 预期结果

`03_demo_verify.sql` 不修改数据。主要预期如下：

| 检查项 | 预期 |
| --- | ---: |
| 飞机 | 3 |
| 型号 | 5 |
| 操作员 | 6 |
| 部件 | 13 |
| 安装记录 | 17 |
| 飞行记录 | 14 |
| 维修工单 | 11 |
| 解除待维修 | 1 |
| 退役记录 | 3 |
| AC-01 当前装配 | 5 |
| backlog | 3 |
| HYD-001 生命周期事件 | 12 |
| HYD-001 飞行小时 | 96 h |
| HYD-001 寿命比例 | 0.6000 |

状态分布应为：

```text
available = 2
installed = 5
maintenance_pending = 2
under_maintenance = 1
retired = 3
```

最终异常检查中的所有 `anomaly_count` 必须为 `0`。不得只看前面的数量检查而忽略一致性异常。

`03_demo_verify.sql` 会展示当前触发器和存储过程数量，但不将数量硬编码为固定值，因为冻结对象脚本后续可能按阶段受控演进。人工验收时应结合 `01a_demo_schema.sql` 引用的 `08`、`09`、`10` 文件，确认对象均已创建且没有执行中断。

## 10. 后端切换 demo 库

在启动 FastAPI 的同一 PowerShell 会话中执行：

```powershell
cd C:\management_system
$env:DB_NAME="aviation_maintenance_demo"
$env:DEFAULT_AS_OF_TIME="2026-08-01T00:00:00"
cd backend
C:\management_system\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

后端数据库引擎在进程内复用。修改 `DB_NAME` 后必须重新启动 FastAPI，不能在旧进程中期待自动切库。

## 11. 前端说明

Vue 无需知道数据库名，仍访问 `http://127.0.0.1:8000`。本阶段不修改前端默认值；只有在 demo 库创建、seed 和 verify 均通过并经人工确认后，才单独把默认部件和飞机切换为：

```text
DEMO-C-HYD-001
DEMO-AC-01
```

## 12. 8.3 写操作演示

8.3 必须连接 `aviation_maintenance_demo`，不能对测试库、性能库或正式库演示写操作。seed 已准备以下前置状态：

- 重复安装 `DEMO-C-HYD-001` 应被数据库拒绝；
- 将 `DEMO-C-CTRL-002` 安装到 AC-01 已占用的 `HYD-PUMP-L` 应被拒绝；
- 再次安装已退役的 `DEMO-C-FUEL-001` 应被拒绝；
- `DEMO-C-HYD-002` 可用于合法安装；
- `DEMO-C-FUEL-003` 可用于合法创建维修工单。

每次非法操作后都应重新查询目标部件、活动安装和工单数量，证明失败事务没有业务副作用。需要恢复完整演示初始状态时，按“重置与重建顺序”执行全链路。
