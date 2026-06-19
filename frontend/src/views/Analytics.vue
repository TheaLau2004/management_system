<template>
  <div>
    <div class="page-header">
      <h2>综合统计分析</h2>
      <p>集中展示维修质量、维修间隔、更换频率、退役分析和操作员责任统计，支撑阶段 6 复杂查询结果展示。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div>
      <div v-if="hasErrors" class="alert alert-warning">部分统计接口加载失败，已成功返回的统计仍正常展示。</div>

      <section class="card">
        <div class="card-header">1. 型号维修质量统计</div>
        <div v-if="sectionLoading.models" class="state-card">正在加载型号维修统计...</div>
        <div v-else-if="errors.models" class="inline-error">{{ formatError(errors.models) }}</div>
        <div v-else-if="modelRows.length === 0" class="empty-state">暂无型号维修统计</div>
        <div v-else class="table-wrap">
          <table>
            <thead><tr><th>型号</th><th>类别</th><th>工单</th><th>完成</th><th>已修复</th><th>返修率</th><th>不可修复率</th><th>平均维修小时</th></tr></thead>
            <tbody>
              <tr v-for="row in modelRows" :key="row.model_code">
                <td><strong>{{ row.model_code }}</strong><br><span class="muted">{{ row.model_name }}</span></td>
                <td>{{ row.category }}</td>
                <td>{{ row.work_order_count }}</td>
                <td>{{ row.completed_count }}</td>
                <td>{{ row.repaired_count }}</td>
                <td>{{ formatPercent(row.needs_rework_ratio) }}</td>
                <td>{{ formatPercent(row.irreparable_ratio) }}</td>
                <td>{{ formatHours(row.avg_repair_duration_hours) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </section>

      <section class="card">
        <div class="card-header">2. 型号平均维修间隔</div>
        <div v-if="sectionLoading.intervals" class="state-card">正在加载维修间隔统计...</div>
        <div v-else-if="errors.intervals" class="inline-error">{{ formatError(errors.intervals) }}</div>
        <div v-else-if="intervalRows.length === 0" class="empty-state">暂无有效维修间隔样本</div>
        <div v-else class="table-wrap">
          <table>
            <thead><tr><th>型号</th><th>样本数</th><th>平均间隔</th><th>最短间隔</th><th>最长间隔</th></tr></thead>
            <tbody>
              <tr v-for="row in intervalRows" :key="row.model_code">
                <td><strong>{{ row.model_code }}</strong></td>
                <td>{{ row.sample_count }}</td>
                <td>{{ formatHours(row.average_interval_hours) }}</td>
                <td>{{ formatHours(row.min_interval_hours) }}</td>
                <td>{{ formatHours(row.max_interval_hours) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </section>

      <section class="card">
        <div class="card-header">3. 部件更换频率排行</div>
        <div v-if="sectionLoading.replacements" class="state-card">正在加载更换频率统计...</div>
        <div v-else-if="errors.replacements" class="inline-error">{{ formatError(errors.replacements) }}</div>
        <div v-else-if="replacementPositions.length === 0 && incomingModels.length === 0" class="empty-state">暂无更换统计</div>
        <template v-else>
          <div class="analytics-split">
            <div>
              <h3 class="compact-heading">按飞机位置统计</h3>
              <div class="table-wrap">
                <table>
                  <thead><tr><th>飞机</th><th>位置</th><th>更换次数</th><th>立即更换</th></tr></thead>
                  <tbody>
                    <tr v-for="row in replacementPositions.slice(0, 12)" :key="`${row.aircraft_no}-${row.position_code}`">
                      <td>{{ row.aircraft_no }}</td><td>{{ row.position_code }}</td><td>{{ row.replacement_count }}</td><td>{{ row.immediate_replacement_count }}</td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </div>
            <div>
              <h3 class="compact-heading">按新装入型号统计</h3>
              <div class="table-wrap">
                <table>
                  <thead><tr><th>型号</th><th>作为新装入型号次数</th></tr></thead>
                  <tbody>
                    <tr v-for="row in incomingModels" :key="row.model_code">
                      <td>{{ row.model_code }}</td><td>{{ row.incoming_model_replacement_count }}</td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </div>
          </div>
          <div class="data-note">`incoming_model_replacement_count` 表示作为新装入型号出现的更换次数，不等同于故障率。</div>
        </template>
      </section>

      <section class="card">
        <div class="card-header">4. 退役分析</div>
        <div v-if="sectionLoading.retirements" class="state-card">正在加载退役分析...</div>
        <div v-else-if="errors.retirements" class="inline-error">{{ formatError(errors.retirements) }}</div>
        <div v-else-if="retirementRows.length === 0" class="empty-state">截至该业务快照时间暂无退役统计</div>
        <div v-else class="table-wrap">
          <table>
            <thead><tr><th>型号</th><th>原因</th><th>退役数</th><th>普通退役</th><th>不可修复退役</th><th>平均日历服役</th><th>平均装机</th><th>平均飞行</th></tr></thead>
            <tbody>
              <tr v-for="(row, index) in retirementRows" :key="`${row.model_code}-${row.reason}-${index}`">
                <td>{{ row.model_code }}</td><td>{{ row.reason }}</td><td>{{ row.retired_count }}</td><td>{{ row.normal_retirement_count }}</td><td>{{ row.irreparable_retirement_count }}</td>
                <td>{{ formatHours(row.avg_calendar_service_hours ?? row.avg_calendar_life_hours ?? row.calendar_life_duration_hours) }}</td>
                <td>{{ formatHours(row.avg_installation_duration_hours ?? row.installation_duration_hours) }}</td>
                <td>{{ formatHours(row.avg_flight_usage_hours ?? row.avg_flight_usage_duration_hours ?? row.flight_usage_duration_hours) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </section>

      <section class="card">
        <div class="card-header">5. 操作员责任统计</div>
        <div v-if="sectionLoading.operators" class="state-card">正在加载操作员责任统计...</div>
        <div v-else-if="errors.operators" class="inline-error">{{ formatError(errors.operators) }}</div>
        <div v-else-if="operatorRows.length === 0" class="empty-state">暂无操作员责任统计</div>
        <div v-else class="table-wrap">
          <table>
            <thead><tr><th>操作员</th><th>角色</th><th>状态</th><th>安装</th><th>拆卸</th><th>维修责任</th><th>解除待维修</th><th>退役审批</th><th>责任总数</th><th>最近责任时间</th></tr></thead>
            <tbody>
              <tr v-for="row in operatorRows" :key="row.operator_no || row.operator_id">
                <td><strong>{{ row.operator_no || '-' }}</strong><br><span class="muted">{{ row.full_name || row.name || '-' }}</span></td>
                <td>{{ row.role_name || row.role || '-' }}</td>
                <td>{{ row.is_active ? '有效' : '停用' }}</td>
                <td>{{ row.install_count ?? 0 }}</td><td>{{ row.remove_count ?? 0 }}</td><td>{{ row.maintenance_work_order_responsibility_count ?? 0 }}</td><td>{{ row.release_count ?? 0 }}</td><td>{{ row.retirement_approval_count ?? 0 }}</td>
                <td>{{ row.total_responsibility_count ?? row.maintenance_work_order_responsibility_count ?? 0 }}</td>
                <td>{{ formatDateTime(row.latest_responsibility_time) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </section>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { getMaintenanceIntervals, getModelMaintenanceStats, getOperators, getReplacements, getRetirements } from '../api/modules/analytics'
import { formatDateTime, formatError, formatHours, formatPercent } from '../utils/format'

const errors = ref({})
const sectionLoading = ref({
  models: true,
  intervals: true,
  replacements: true,
  retirements: true,
  operators: true,
})
const modelRows = ref([])
const intervalData = ref({ by_model: [], detail: [] })
const replacementData = ref({ by_position: [], by_incoming_model: [] })
const retirementRows = ref([])
const operatorRows = ref([])

const hasErrors = computed(() => Object.keys(errors.value).length > 0)
const replacementPositions = computed(() => replacementData.value.by_position || [])
const incomingModels = computed(() => replacementData.value.by_incoming_model || [])
const intervalRows = computed(() => {
  const detail = intervalData.value.detail || []
  return (intervalData.value.by_model || []).map(row => {
    const samples = detail.filter(item => item.model_code === row.model_code).map(item => Number(item.interval_hours))
    return {
      ...row,
      min_interval_hours: samples.length ? Math.min(...samples) : null,
      max_interval_hours: samples.length ? Math.max(...samples) : null,
    }
  })
})

onMounted(loadAnalytics)

async function loadAnalytics() {
  errors.value = {}
  await Promise.all([
    loadSection('models', getModelMaintenanceStats(), result => { modelRows.value = result.data || [] }),
    loadSection('intervals', getMaintenanceIntervals(), result => { intervalData.value = result.data || { by_model: [], detail: [] } }),
    loadSection('replacements', getReplacements(), result => { replacementData.value = result.data || { by_position: [], by_incoming_model: [] } }),
    loadSection('retirements', getRetirements(), result => { retirementRows.value = result.data || [] }),
    loadSection('operators', getOperators(), result => { operatorRows.value = result.data || [] }),
  ])
}

async function loadSection(name, request, onSuccess) {
  sectionLoading.value[name] = true
  try {
    onSuccess(await request)
  } catch (error) {
    errors.value = { ...errors.value, [name]: error }
  } finally {
    sectionLoading.value[name] = false
  }
}
</script>
