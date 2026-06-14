# 航空部件生命周期与维修管理系统

> 数据库应用设计与实践 · 期末大作业

## 项目结构

```
management_system/
├── frontend/          ← Vue 3 前端（本仓库已包含）
├── backend/           ← FastAPI 后端（待队友提交）
├── sql/               ← 数据库建库脚本（待队友提交）
└── docs/              ← 项目文档（待提交）
```

## 前端运行

```bash
cd frontend
npm install
npm run dev
```

浏览器打开 `http://localhost:5173`

### 页面导航

| 路由 | 页面 | 说明 |
|------|------|------|
| `/dashboard` | 仪表盘 | 5 项核心统计 + ECharts 图表 + 最近事件 |
| `/components` | 部件台账 | 部件入库 + 搜索筛选 + 状态管理 |
| `/operations` | 装机/拆卸/更换 | 三大核心操作 + 当前装机 + 历史记录 |
| `/maintenance` | 维修管理 | 创建工单 + 完成工单 + 工单列表 |
| `/flights` | 飞行日志 | 飞行任务登记 + 记录列表 |
| `/retirements` | 部件退役 | 退役操作 + 退役记录 |
| `/lifecycle` | 生命周期追溯 | 完整历史查询 + CSV 导出 |
| `/illegal-demo` | 非法操作拦截演示 | 3 类数据库层拦截验证 |

### 当前状态

前端目前使用 **mock 假数据** 渲染，待后端 FastAPI 完成后，修改 `src/api/mock.js` 替换为真实 API 调用即可。

## 技术栈

- **前端**：Vue 3 + Vite + Vue Router + ECharts
- **后端**：FastAPI + MySQL 8（待队友提交）
- **部署**：Docker Compose（待配置）
