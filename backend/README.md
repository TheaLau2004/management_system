# 航空部件生命周期与维修管理系统后端

本文档正文使用中文，数据库表名、字段名、接口名和状态枚举采用英文，以便与后续代码和 SQL 保持一致。

## 环境

- Python：项目当前验证环境为 Python 3.14.0
- FastAPI：0.136.3
- Uvicorn：0.49.0
- 数据库访问：SQLAlchemy Core 2.0.51 + PyMySQL 1.2.0
- 测试：pytest 9.1.0 + FastAPI TestClient/httpx 0.28.1

## 激活虚拟环境

```powershell
cd C:\management_system
.\.venv\Scripts\Activate.ps1
```

## 安装依赖

```powershell
cd C:\management_system\backend
C:\management_system\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
```

## 配置环境变量

环境变量优先级为：

```text
系统环境变量 > backend/.env > 根目录 .env
```

正式推荐使用项目根目录 `C:\management_system\.env`，`backend/.env` 仅作为后端局部覆盖文件。

```powershell
copy C:\management_system\backend\.env.example C:\management_system\backend\.env
```

代码只读取配置，不输出真实密码。自动化测试会把 `DB_NAME` 覆盖为 `aviation_maintenance_stage4_test`。

需要的变量：

```text
APP_ENV
APP_HOST
APP_PORT
APP_DEBUG
DB_HOST
DB_PORT
DB_NAME
DB_USER
DB_PASSWORD
DB_CHARSET
CORS_ORIGINS
DEFAULT_AS_OF_TIME
```

`DEFAULT_AS_OF_TIME` 可以为空。开发/生产未传 `as_of_time` 且未配置默认值时，服务端使用当前业务时间；测试环境显式设置 `2026-08-01T00:00:00` 保证可重复。

## 启动服务

```powershell
cd C:\management_system\backend
C:\management_system\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Swagger 地址：`http://127.0.0.1:8000/docs`

OpenAPI：`http://127.0.0.1:8000/openapi.json`

健康检查：`http://127.0.0.1:8000/api/v1/health`

## 测试

```powershell
cd C:\management_system
$env:ALLOW_TEST_DB_REBUILD="true"
.\.venv\Scripts\python.exe -m pytest -q backend\tests
Remove-Item Env:ALLOW_TEST_DB_REBUILD
```

测试会使用 `mysql --login-path=phase3_local` 重建 `aviation_maintenance_stage4_test`，加载阶段 4 和阶段 6 fixture，并只在测试库中执行 API 写操作。没有 `ALLOW_TEST_DB_REBUILD=true` 时，pytest 不会执行重建。

## 常见问题

- `Could not import module "main"`：请在 `backend` 目录使用 `uvicorn app.main:app`。
- 数据库连接失败：检查本地 `.env`、MySQL 服务和 login-path。
- 取消维修工单：接口返回 `status` 与 `cancel_reason`，不会伪造 `cancelled_at`。
