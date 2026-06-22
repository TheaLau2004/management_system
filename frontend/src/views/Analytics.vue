<template>
  <div>
    <div class="page-header">
      <h2>综合统计分析</h2>
      <p>集中展示维修质量、维修间隔、更换频率、退役分析和操作员责任统计，支撑阶段 6 复杂查询结果展示。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div>
      <div v-if="hasErrors" class="alert alert-warning">部分统计接口加载失败，已成功返回的统计仍正常展示。</div>

      <!-- ===== 图表区 ===== -->
      <section class="card">
        <div class="card-header">📊 型号维修质量（已修复 / 需返修 / 不可修复）</div>
        <div v-if="sectionLoading.models" class="state-card">正在加载...</div>
        <div v-else-if="topModels.length === 0" class="empty-state">暂无数据</div>
        <v-chart v-else :option="modelChartOption" class="chart-box" autoresize />
      </section>

      <section class="card">
        <div class="card-header">📊 型号维修间隔（最短 / 平均 / 最长）</div>
        <div v-if="sectionLoading.intervals" class="state-card">正在加载...</div>
        <div v-else-if="topIntervals.length === 0" class="empty-state">暂无数据</div>
        <v-chart v-else :option="intervalChartOption" class="chart-box" autoresize />
      </section>

      <section class="card">
        <div class="card-header">📊 退役原因分布</div>
        <div v-if="sectionLoading.retirements" class="state-card">正在加载...</div>
        <div v-else-if="retirementRows.length === 0" class="empty-state">暂无退役数据</div>
        <v-chart v-else :option="retirementChartOption" class="chart-box" autoresize />
      </section>

      <!-- ===== 下方保留详细表格 ===== -->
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
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref, shallowRef } from 'vue'
import { use } from 'echarts/core'
import { CanvasRenderer } from 'echarts/renderers'
import { BarChart, PieChart, LineChart } from 'echarts/charts'
import { GridComponent, TooltipComponent, LegendComponent } from 'echarts/components'
import VChart from 'vue-echarts'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { getMaintenanceIntervals, getModelMaintenanceStats, getOperators, getReplacements, getRetirements } from '../api/modules/analytics'
import { formatDateTime, formatError, formatHours, formatPercent } from '../utils/format'

use([CanvasRenderer, BarChart, PieChart, LineChart, GridComponent, TooltipComponent, LegendComponent])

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

// ========== 图表选项 ==========

const chartColors = {
  teal: '#0d9488', green: '#16a34a', orange: '#ea580c', red: '#dc2626',
  blue: '#2563eb', purple: '#7c3aed', gray: '#94a3b8',
}

const CHART_TOP_N = 8

// 退役原因显示名映射（去除 DEMO-SCALE 前缀，统一用简洁中文标签）
function shortReason(raw) {
  if (!raw) return '未分类'
  // 去掉 DEMO-SCALE 前缀
  let s = raw.replace(/^DEMO-SCALE\s+/, '')
  // 对 3 条基础种子数据的超长原因截断到合理长度
  if (s.length > 18) s = s.substring(0, 16) + '…'
  return s
}

const topModels = computed(() =>
  [...modelRows.value]
    .sort((a, b) => (b.work_order_count ?? 0) - (a.work_order_count ?? 0))
    .slice(0, CHART_TOP_N))

const topIntervals = computed(() =>
  [...intervalRows.value]
    .filter(r => r.sample_count > 0 && r.average_interval_hours !== null)
    .sort((a, b) => (b.sample_count ?? 0) - (a.sample_count ?? 0))
    .slice(0, CHART_TOP_N))

const topOperators = computed(() =>
  [...operatorRows.value]
    .sort((a, b) => (b.total_responsibility_count ?? 0) - (a.total_responsibility_count ?? 0))
    .slice(0, CHART_TOP_N))

const modelChartOption = computed(() => {
  const codes = topModels.value.map(r => r.model_code)
  return {
    tooltip: { trigger: 'axis' },
    legend: { data: ['已修复', '需返修', '不可修复', '平均维修小时'], top: 0 },
    grid: { left: 50, right: 50, top: 40, bottom: 40 },
    xAxis: { type: 'category', data: codes, axisLabel: { rotate: codes.length > 6 ? 30 : 0 } },
    yAxis: [
      { type: 'value', name: '工单数' },
      { type: 'value', name: '小时', axisLabel: { formatter: '{value}h' } },
    ],
    series: [
      { name: '已修复', type: 'bar', data: topModels.value.map(r => r.repaired_count ?? 0), color: chartColors.green, barGap: '10%' },
      { name: '需返修', type: 'bar', data: topModels.value.map(r => r.needs_rework_count ?? 0), color: chartColors.orange },
      { name: '不可修复', type: 'bar', data: topModels.value.map(r => r.irreparable_count ?? 0), color: chartColors.red },
      { name: '平均维修小时', type: 'line', yAxisIndex: 1, data: topModels.value.map(r => Number(r.avg_repair_duration_hours ?? 0).toFixed(1)), color: chartColors.teal, symbol: 'circle', symbolSize: 10, lineStyle: { width: 3 } },
    ],
  }
})

const intervalChartOption = computed(() => {
  const codes = topIntervals.value.map(r => r.model_code)
  return {
    tooltip: { trigger: 'axis' },
    legend: { data: ['最短间隔', '平均间隔', '最长间隔'], top: 0 },
    grid: { left: 60, right: 30, top: 40, bottom: 40 },
    xAxis: { type: 'category', data: codes, axisLabel: { rotate: codes.length > 6 ? 30 : 0 } },
    yAxis: { type: 'value', name: '小时', axisLabel: { formatter: '{value}h' } },
    series: [
      { name: '最短间隔', type: 'bar', data: topIntervals.value.map(r => Number(r.min_interval_hours ?? 0).toFixed(0)), color: chartColors.green, barGap: '10%' },
      { name: '平均间隔', type: 'bar', data: topIntervals.value.map(r => Number(r.average_interval_hours ?? 0).toFixed(0)), color: chartColors.blue },
      { name: '最长间隔', type: 'bar', data: topIntervals.value.map(r => Number(r.max_interval_hours ?? 0).toFixed(0)), color: chartColors.gray },
    ],
  }
})

const retirementChartOption = computed(() => {
  const reasonMap = {}
  retirementRows.value.forEach(r => {
    const key = shortReason(r.reason)
    reasonMap[key] = (reasonMap[key] || 0) + Number(r.retired_count ?? 1)
  })
  const data = Object.entries(reasonMap)
    .map(([name, value]) => ({ name, value }))
    .sort((a, b) => b.value - a.value)
  return {
    tooltip: { trigger: 'item', formatter: '{b}: {c} 件 ({d}%)' },
    legend: { orient: 'vertical', right: 10, top: 'center', textStyle: { fontSize: 11 } },
    series: [{
      type: 'pie', radius: ['40%', '72%'], center: ['40%', '50%'],
      data, emphasis: { itemStyle: { shadowBlur: 10, shadowOffsetX: 0, shadowColor: 'rgba(0,0,0,0.2)' } },
      color: [chartColors.teal, chartColors.orange, chartColors.red, chartColors.blue, chartColors.purple, chartColors.green, chartColors.gray, '#eab308', '#14b8a6', '#f97316'],
    }],
  }
})

const operatorChartOption = computed(() => {
  const labels = topOperators.value.map(r => r.operator_no || r.name || '-')
  return {
    tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' } },
    legend: { data: ['安装', '拆卸', '维修工单', '解除待维修', '退役审批'], top: 0 },
    grid: { left: 50, right: 30, top: 40, bottom: 50 },
    xAxis: { type: 'category', data: labels, axisLabel: { rotate: labels.length > 8 ? 35 : 0, fontSize: 11 } },
    yAxis: { type: 'value', name: '事件数' },
    series: [
      { name: '安装', type: 'bar', stack: 'total', data: topOperators.value.map(r => r.install_count ?? 0), color: chartColors.green },
      { name: '拆卸', type: 'bar', stack: 'total', data: topOperators.value.map(r => r.remove_count ?? 0), color: chartColors.blue },
      { name: '维修工单', type: 'bar', stack: 'total', data: topOperators.value.map(r => r.maintenance_work_order_responsibility_count ?? r.maintenance_work_order_count ?? 0), color: chartColors.orange },
      { name: '解除待维修', type: 'bar', stack: 'total', data: topOperators.value.map(r => r.release_count ?? 0), color: chartColors.teal },
      { name: '退役审批', type: 'bar', stack: 'total', data: topOperators.value.map(r => r.retirement_approval_count ?? 0), color: chartColors.purple },
    ],
  }
})

// ========== 数据加载 ==========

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
