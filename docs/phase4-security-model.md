# 阶段 4：数据库安全模型

本文档正文使用中文，数据库账号名、表名、字段名、存储过程名和权限名采用英文，以便与 SQL 脚本保持一致。

## 1. 核心结论

阶段 4 的真实安全边界不是会话变量，而是数据库账号权限。

`root` 或 DBA 账号具备管理权限，可以直接修改对象、授予权限或关闭规则，因此不能用它证明“普通业务访问无法绕过数据库规则”。正式应用不应使用 `root`。

阶段 4 账号分为测试库账号和正式库账号。测试库账号先用于 `aviation_maintenance_stage4_test` 的 Step B 验收；只有测试库全部通过后，才人工套用正式库账号模板。

权限脚本使用 `CREATE USER IF NOT EXISTS` 和 `GRANT` 模板时，不能默认已有账号是干净的。如果账号过去被授予过 `INSERT`、`UPDATE`、`DELETE`、`ALL PRIVILEGES`、`CREATE`、`ALTER`、`DROP`、`TRIGGER` 或 `CREATE ROUTINE`，继续 `GRANT` 不会自动收回旧权限。因此 Step B 必须先检查账号是否存在和原始 `SHOW GRANTS`。

## 2. 测试库账号

| 账号 | 目标库 | 用途 | 允许权限 | 禁止权限 |
|---|---|---|---|---|
| `aviation_app_stage4_test` | `aviation_maintenance_stage4_test` | 阶段 4 权限与业务过程测试 | 必要 `SELECT`、正式业务过程 `EXECUTE` | 核心表直接写、对象结构变更、触发器、例程创建、内部辅助过程 |
| `aviation_readonly_stage4_test` | `aviation_maintenance_stage4_test` | 阶段 4 只读账号测试 | 必要 `SELECT` | 写过程、核心表写、对象结构变更 |

`database/14_phase4_invalid_tests.sql` 中 IT01 到 IT10 的权限测试使用测试库账号：

- `aviation_app_stage4_test`
- `aviation_readonly_stage4_test`

正式库账号不参与测试库非法操作验证。

## 3. 正式库账号

| 账号 | 目标库 | 用途 | 允许权限 | 禁止权限 |
|---|---|---|---|---|
| `aviation_app` | `aviation_maintenance` | 后续 FastAPI 运行账号 | 必要 `SELECT`、正式业务过程 `EXECUTE` | 核心表直接写、对象结构变更、触发器、例程创建、内部辅助过程 |
| `aviation_readonly` | `aviation_maintenance` | 报告、答辩、审计查询 | 必要 `SELECT` | 写过程、核心表写、对象结构变更 |

正式库授权只能在测试库验收通过后人工执行，并且要再次确认目标库为 `aviation_maintenance`。

## 4. 授权的业务过程

应用账号只允许调用以下正式业务过程：

- `sp_install_component`
- `sp_remove_component`
- `sp_replace_component`
- `sp_create_maintenance_order`
- `sp_start_maintenance`
- `sp_complete_maintenance`
- `sp_cancel_maintenance`
- `sp_complete_irreparable_and_retire`
- `sp_release_maintenance_pending`
- `sp_retire_component`

不向应用账号授权内部辅助过程：

- `sp_phase4_reset_guards`
- `sp_phase4_assert_active_operator`

## 5. 会话变量定位

阶段 4 的触发器会读取内部会话变量，用于区分普通直接 DML 和受控业务过程内部的多表更新。

这些变量只解决过程和触发器之间的协同，不承担安全边界职责。原因是：

- 具备足够权限的账号可以设置会话变量；
- 管理员账号可以绕过或修改数据库对象；
- 如果应用账号拥有核心表直接写权限，会话变量本身不能阻止滥用。

因此，必须通过 `database/11_phase4_security.sql` 限制应用账号权限。

## 6. 密码与本地登录配置

安全模板不包含真实密码。账号创建语句默认注释，密码使用占位符。Step B 由人工输入真实密码，不得写入 SQL 脚本、文档或提交内容。

可以使用 `mysql_config_editor` 在本机创建以下 login-path：

- `aviation_app_stage4_test_local`
- `aviation_readonly_stage4_test_local`
- `aviation_app_local`
- `aviation_readonly_local`

报告只记录 login-path 名称和测试结果，不记录密码，也不提交本地登录配置。

## 7. 权限验收方式

执行授权前应记录：

- `SELECT User, Host FROM mysql.user WHERE User IN (...)`；
- 账号是否已经存在；
- 账号不存在时是否跳过旧 `SHOW GRANTS`；
- 账号存在时是否记录原始 `SHOW GRANTS`；
- 若账号已存在，是否确认只属于本项目；
- 是否经过人工批准执行 `REVOKE ALL PRIVILEGES, GRANT OPTION FROM ...`；
- 最终 `SHOW GRANTS`；
- 是否确认不存在多余写权限、结构权限或内部辅助过程权限。

如果账号来源不明，应停止，不得自动修改该账号。正式库账号尤其不能在未确认用途时被重置。

账号处理分支必须明确：

- 分支 A，账号存在：先执行该账号的 `SHOW GRANTS` 并记录原始权限；人工确认账号只属于本项目；来源不明立即停止；只有明确批准后才允许 `REVOKE ALL PRIVILEGES, GRANT OPTION FROM ...`，之后重新授予最小权限并再次 `SHOW GRANTS`。
- 分支 B，账号不存在：存在性查询返回 0 行时，不执行该账号的旧 `SHOW GRANTS`，不执行 `REVOKE`；人工确认后 `CREATE USER`，授予最小权限，最后执行 `SHOW GRANTS`。

该分支适用于 `aviation_app_stage4_test`、`aviation_readonly_stage4_test`、`aviation_app`、`aviation_readonly`。正式账号只能在测试库全部验收通过后处理。

测试库应记录：

- `SHOW GRANTS FOR 'aviation_app_stage4_test'@'localhost'`；
- `SHOW GRANTS FOR 'aviation_readonly_stage4_test'@'localhost'`；
- `aviation_app_stage4_test` 可以 `SELECT` 必要表；
- `aviation_app_stage4_test` 可以 `CALL` 授权业务过程；
- `aviation_app_stage4_test` 直接写核心表失败；
- `aviation_app_stage4_test` 不能调用内部辅助过程；
- `aviation_readonly_stage4_test` 不能调用写业务过程；
- `aviation_readonly_stage4_test` 不能直接写核心表。
- `aviation_app_stage4_test` 不含核心表直接 `INSERT`、`UPDATE`、`DELETE` 权限；
- 两个测试账号均不含对象结构变更、触发器或例程创建权限。

正式库应记录：

- `SHOW GRANTS FOR 'aviation_app'@'localhost'`；
- `SHOW GRANTS FOR 'aviation_readonly'@'localhost'`；
- `SHOW CREATE PROCEDURE` 中的 `DEFINER` 和 `SQL SECURITY`；
- FastAPI 后续不使用 `root`。
- `aviation_app` 不含核心表直接写权限；
- `aviation_readonly` 不含写过程 `EXECUTE` 或任何直接写权限。

IT01-IT10 的权限测试必须由目标账号自己执行前置 `SELECT`，再尝试非法 `INSERT`、`UPDATE`、`DELETE`、`CALL` 或 DDL。不同数据库连接之间不能共享 `@session_variable`，因此不得使用 DBA 连接中保存的 `@fixture_pending_installation_id` 或 `@it05_open_maintenance_id` 来证明目标账号权限。

## 8. 报告表述边界

技术报告中应准确表述为：

```text
系统通过受限数据库账号、SQL SECURITY DEFINER 存储过程、
唯一索引、触发器和验收查询共同约束核心生命周期数据。
在应用账号权限范围内，绕过 FastAPI 的普通非法 SQL 会被权限或数据库规则拒绝。
root/DBA 账号属于管理边界之外，不作为业务安全承诺对象。
```

不应表述为：

```text
任何账号都无法绕过数据库规则。
```

也不应表述为：

```text
会话变量提供安全保护。
```
