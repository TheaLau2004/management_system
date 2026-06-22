<template>
  <div>
    <div class="page-header">
      <h2>仪表盘</h2>
      <p>航空部件生命周期与维修管理系统 · 真实 FastAPI / MySQL 数据概览</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div v-if="loading" class="card state-card">正在加载真实数据库数据...</div>

    <div v-else>
      <div v-if="hasSectionErrors" class="alert alert-warning">
        部分统计接口加载失败，请检查后端服务或数据库数据；已成功加载的模块仍会正常显示。
      </div>

      <div class="stat-grid">
        <div class="stat-card aircraft">
          <div class="stat-icon">DB</div>
          <div class="stat-label">数据库连接</div>
          <div class="stat-value stat-text">{{ healthStatus }}</div>
        </div>
        <div class="stat-card components">
          <div class="stat-icon">CMP</div>
          <div class="stat-label">部件总数</div>
          <div class="stat-value">{{ formatNumber(componentTotal) }}</div>
        </div>
        <div class="stat-card maintenance">
          <div class="stat-icon">RISK</div>
          <div class="stat-label">维修风险项</div>
          <div class="stat-value">{{ formatNumber(backlogRows.length) }}</div>
        </div>
        <div class="stat-card retired">
          <div class="stat-icon">RET</div>
          <div class="stat-label">退役数量</div>
          <div class="stat-value">{{ formatNumber(retiredTotal) }}</div>
        </div>
        <div class="stat-card installed">
          <div class="stat-icon">OPS</div>
          <div class="stat-label">责任事件数</div>
          <div class="stat-value">{{ formatNumber(operatorResponsibilityTotal) }}</div>
        </div>
      </div>
      <div v-if="sectionErrors.health || sectionErrors.components" class="section-error-list">
        <div v-if="sectionErrors.health" class="inline-error">数据库连接状态加载失败：{{ formatError(sectionErrors.health) }}</div>
        <div v-if="sectionErrors.components" class="inline-error">部件总数加载失败：{{ formatError(sectionErrors.components) }}</div>
      </div>

      <div class="two-col">
        <div class="card">
          <div class="card-header">型号维修统计</div>
          <div v-if="sectionErrors.models" class="inline-error">型号维修统计加载失败：{{ formatError(sectionErrors.models) }}</div>
          <div v-else-if="modelStats.length === 0" class="empty-state">暂无数据</div>
          <div v-else class="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>型号</th>
                  <th>类别</th>
                  <th>工单数</th>
                  <th>完成数</th>
                  <th>返修率</th>
                  <th>不可修复率</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="row in modelStats.slice(0, 6)" :key="row.model_code">
                  <td><strong>{{ row.model_code }}</strong><br><span class="muted">{{ row.model_name }}</span></td>
                  <td>{{ row.category }}</td>
                  <td>{{ row.work_order_count }}</td>
                  <td>{{ row.completed_count }}</td>
                  <td>{{ ratio(row.needs_rework_ratio) }}</td>
                  <td>{{ ratio(row.irreparable_ratio) }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>

        <div class="card">
          <div class="card-header">维修风险列表</div>
          <div v-if="sectionErrors.backlog" class="inline-error">维修风险列表加载失败：{{ formatError(sectionErrors.backlog) }}</div>
          <div v-else-if="backlogRows.length === 0" class="empty-state">暂无维修风险项</div>
          <div v-else class="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>部件编号</th>
                  <th>类型</th>
                  <th>风险</th>
                  <th>等待小时</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="row in backlogRows.slice(0, 8)" :key="`${row.component_no}-${row.backlog_type}`">
                  <td><strong>{{ row.component_no }}</strong></td>
                  <td>{{ backlogTypeText(row.backlog_type) }}</td>
                  <td><span :class="riskClass(row.risk_category)">{{ riskText(row.risk_category) }}</span></td>
                  <td>{{ row.waiting_hours ?? '-' }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>

      <div class="two-col">
        <div class="card">
          <div class="card-header">退役分析</div>
          <div v-if="sectionErrors.retirements" class="inline-error">退役分析加载失败：{{ formatError(sectionErrors.retirements) }}</div>
          <div v-else-if="retirementRows.length === 0" class="empty-state">截至该业务快照时间暂无退役记录</div>
          <div v-else class="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>型号</th>
                  <th>原因</th>
                  <th>数量</th>
                  <th>平均飞行小时</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="(row, index) in retirementRows.slice(0, 6)" :key="`${row.model_code}-${row.reason}-${index}`">
                  <td>{{ row.model_code || '-' }}</td>
                  <td>{{ row.reason || '-' }}</td>
                  <td>{{ row.retired_count ?? 1 }}</td>
                  <td>{{ formatHours(row.avg_flight_usage_duration_hours ?? row.flight_usage_duration_hours ?? 0) }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>

        <div class="card">
          <div class="card-header">操作员责任统计</div>
          <div v-if="sectionErrors.operators" class="inline-error">操作员统计加载失败：{{ formatError(sectionErrors.operators) }}</div>
          <div v-else-if="operatorRows.length === 0" class="empty-state">暂无操作员责任数据</div>
          <div v-else class="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>操作员</th>
                  <th>角色</th>
                  <th>责任事件</th>
                  <th>最近责任时间</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="row in operatorRows.slice(0, 8)" :key="row.operator_no || row.operator_id">
                  <td><strong>{{ row.operator_no || '-' }}</strong><br><span class="muted">{{ operatorName(row) }}</span></td>
                  <td>{{ operatorRole(row) }}</td>
                  <td>{{ operatorResponsibility(row) }}</td>
                  <td>{{ formatDateTime(row.latest_responsibility_time) }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { getHealth } from '../api/modules/health'
import { listComponents } from '../api/modules/components'
import { getBacklog } from '../api/modules/maintenance'
import { getModelMaintenanceStats, getOperators, getRetirements } from '../api/modules/analytics'
import { formatDateTime, formatError, formatHours, formatNumber } from '../utils/format'

const loading = ref(true)
const sectionErrors = ref({})
const health = ref(null)
const componentMeta = ref({ total: 0 })
const backlogRows = ref([])
const modelStats = ref([])
const retirementRows = ref([])
const operatorRows = ref([])

const healthStatus = computed(() => {
  if (!health.value) return '未知'
  return health.value.database === 'connected' || health.value.status === 'healthy' ? '已连接' : '异常'
})

const componentTotal = computed(() => componentMeta.value?.total || 0)
const retiredTotal = computed(() =>
  retirementRows.value.reduce((sum, row) => sum + Number(row.retired_count ?? 1), 0),
)
const operatorResponsibilityTotal = computed(() =>
  operatorRows.value.reduce((sum, row) => sum + operatorResponsibility(row), 0),
)
const hasSectionErrors = computed(() => Object.keys(sectionErrors.value).length > 0)

onMounted(loadDashboard)

async function loadDashboard() {
  loading.value = true
  sectionErrors.value = {}
  const results = await Promise.allSettled([
    getHealth(),
    listComponents({ page: 1, page_size: 20 }),
    getBacklog(),
    getModelMaintenanceStats(),
    getRetirements(),
    getOperators(),
  ])

  applyResult('health', results[0], result => { health.value = result.data })
  applyResult('components', results[1], result => { componentMeta.value = result.meta || {} })
  applyResult('backlog', results[2], result => { backlogRows.value = result.data || [] })
  applyResult('models', results[3], result => { modelStats.value = result.data || [] })
  applyResult('retirements', results[4], result => { retirementRows.value = result.data || [] })
  applyResult('operators', results[5], result => { operatorRows.value = result.data || [] })
  loading.value = false
}

function applyResult(name, result, onSuccess) {
  if (result.status === 'fulfilled') {
    onSuccess(result.value)
    return
  }
  sectionErrors.value = {
    ...sectionErrors.value,
    [name]: result.reason,
  }
}

function operatorName(row) {
  return row.full_name || row.name || '-'
}

function operatorRole(row) {
  return row.role_name || row.role || '-'
}

function operatorResponsibility(row) {
  return Number(row.total_responsibility_count ?? row.maintenance_work_order_responsibility_count ?? 0)
}

function ratio(value) {
  if (value === null || value === undefined) return '-'
  const n = Number(value)
  if (Number.isNaN(n)) return '-'
  return `${(n * 100).toFixed(1)}%`
}

function riskClass(value) {
  const map = {
    overdue: 'badge badge-danger',
    warning: 'badge badge-maintenance-pending',
    missing_order: 'badge badge-under-maintenance',
    normal: 'badge badge-available',
  }
  return map[value] || 'badge badge-neutral'
}

function backlogTypeText(value) {
  const map = {
    missing_order: '缺少活动维修工单',
    open: '待开始维修',
    in_progress: '维修中',
  }
  return map[value] || value || '-'
}

function riskText(value) {
  const map = {
    missing_order: '缺少活动维修工单',
    overdue: '已超期',
    warning: '预警',
    normal: '正常',
  }
  return map[value] || value || '-'
}
</script>
