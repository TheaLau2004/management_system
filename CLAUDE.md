# CLAUDE.md — 航空部件生命周期与维修管理系统（前端）

> **你的角色**: Vue 前端 + 演示录屏 + 材料整理
> **队友**: 数据库 + FastAPI 后端 + NACA 导入 + 性能实验（TheaLau2004）
> **最后更新**: 2026-06-20（清理非需求项，对齐官方项目要求）

---

## 项目身份

- 期末大作业 · 项目1——航空部件生命周期与维修管理系统
- GitHub: https://github.com/TheaLau2004/management_system.git
- Git 用户: hanzehundred / q2056508825@gmail.com

## 技术栈

- 前端: Vue 3 + Vite + Vue Router + ECharts
- 后端: FastAPI（队友负责）
- 数据库: MySQL 8.0.45（队友负责）

## 前端当前状态

已初始化并推送到 GitHub，10 个页面 + mock 假数据 + 石墨灰/松石绿配色。
**mock.js 已于 2026-06-14 全面对齐队友数据库 schema（字段名、5 状态机、status/result 分离）。**

| 路由 | 页面 | 说明 |
|------|------|------|
| `/dashboard` | Dashboard.vue | 核心统计 + ECharts + 最近事件 |
| `/components` | Components.vue | 部件台账（入库/搜索/状态管理） |
| `/operations` | Operations.vue | 装机/拆卸/更换 |
| `/maintenance` | Maintenance.vue | 维修工单（status/result 分离） |
| `/flights` | Flights.vue | 飞行日志（时长由计算得出） |
| `/retirements` | Retirements.vue | 部件退役 |
| `/lifecycle` | Lifecycle.vue | 生命周期追溯 + CSV 导出 |
| `/analytics` | Analytics.vue | 统计分析（加分项：MTBM/更换频率/退役分布/维修周期） |
| `/illegal-demo` | IllegalDemo.vue | 非法操作拦截演示（3 类） |

所有 mock 数据在 `src/api/mock.js`，等队友冻结 API 契约后替换为真实接口。

## 已对齐的数据库约定

### 部件 5 状态（`component.current_status`）
`available` → `installed` → `maintenance_pending` → `under_maintenance` → `retired`

### 维修工单双维度（`maintenance_record`）
- **status**: `open` / `in_progress` / `completed` / `cancelled`
- **result**: `repaired` / `needs_rework` / `irreparable`（仅 completed 时有值）

### 关键字段映射（mock 已全部使用 DB 真名）
| 旧名（已废弃） | 数据库真名 |
|---------------|-----------|
| `component_code` | `component_no` |
| `aircraft_code` | `aircraft_no` |
| `operator_code` | `operator_no` |
| `full_name` | `name` |
| `role_name` | `role` |
| `serial_no` | **不存在** |
| `total_runtime_hours` | `total_flight_hours`（查询计算） |
| `uninstalled_at` | `removed_at` |
| `uninstall_reason` | `remove_reason` |
| `result_status` | `status` + `result`（分离） |
| `technician_name` | `responsible_by` (FK) |
| `takeoff_at` | `takeoff_time` |
| `landing_at` | `landing_time` |
| `duration_minutes` | `flight_hours`（计算） |
| `retirement_reason` | `reason` |
| `remarks` | `remark` |
| `maintenance_cycle_hours` | `maintenance_interval_hours` |
| `notes` | `fault_description` |
| `enabled_at` | `created_at` |
| `manufacturer` | **不存在** |

### 新增 mock 数据
- `maintenance_release_record`（解除待维修）表及 mock 数据
- `maintenanceStatusMap` / `maintenanceResultMap` 映射表

## 前端开发规范

- 页面 → `src/views/`，组件 → `src/components/`，API → `src/api/`
- 全局样式 → `src/style.css`，路由 → `src/router/index.js`
- 配色保持: 石墨灰 + 松石绿
- **新增字段或改名时必须同时更新 mock.js 和所有引用的 Vue 页面**

## 分工边界

- 你: Vue 前端、ECharts 图表、演示录屏、AI 审计报告初稿
- 队友: 数据库、FastAPI、NACA 导入、性能实验、API 契约
- 不随意改队友的后端/sql 文件，通过 git pull 看队友更新
- 等队友冻结 API 契约后联调

## 你的待办

**前端开发（已完成）**:
- ✅ 自测 10 个页面渲染
- ✅ mock 数据对齐队友数据库 schema（字段名、5 状态、status/result 分离）
- ✅ 统计分析页（MTBM/退役原因/更换频率）— 加分项

**现在可做（不依赖队友）**:
- 录制答辩演示视频（生命周期追溯、非法操作拦截、事务演示）
- 完善 AI 使用审计报告（`docs/ai-audit-log.md`，目前仅 Phase 0 一条记录）
- 前端自测：确认 7 项核心功能页面链路通畅

**等队友交付后**:
- 按 API 契约替换 mock.js 为真实 fetch 调用
- 联调 + 最终录屏

## 安全

- `.env` 不提交，前端不硬编码密码或密钥
