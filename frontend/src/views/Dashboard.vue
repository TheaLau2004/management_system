<template>
  <div>
    <div class="page-header">
      <h2>仪表盘</h2>
      <p>航空部件生命周期概览 · 实时统计数据</p>
    </div>

    <!-- 统计卡片 -->
    <div class="stat-grid">
      <div class="stat-card aircraft">
        <div class="stat-icon">✈️</div>
        <div class="stat-label">飞机总数</div>
        <div class="stat-value">{{ stats.aircraft_count }}</div>
      </div>
      <div class="stat-card components">
        <div class="stat-icon">📦</div>
        <div class="stat-label">部件总数</div>
        <div class="stat-value">{{ stats.component_count }}</div>
      </div>
      <div class="stat-card installed">
        <div class="stat-icon">🔩</div>
        <div class="stat-label">当前装机数</div>
        <div class="stat-value">{{ stats.active_installations }}</div>
      </div>
      <div class="stat-card maintenance">
        <div class="stat-icon">🔧</div>
        <div class="stat-label">维修中工单</div>
        <div class="stat-value">{{ stats.maintenance_open }}</div>
      </div>
      <div class="stat-card retired">
        <div class="stat-icon">🗄️</div>
        <div class="stat-label">已退役部件</div>
        <div class="stat-value">{{ stats.retired_count }}</div>
      </div>
    </div>

    <div class="two-col">
      <!-- 部件状态分布 -->
      <div class="card">
        <div class="card-header">部件状态分布</div>
        <div class="chart-box" ref="statusChartRef"></div>
      </div>

      <!-- 各飞机装机情况 -->
      <div class="card">
        <div class="card-header">各飞机当前装机部件数</div>
        <div class="chart-box" ref="aircraftChartRef"></div>
      </div>
    </div>

    <!-- 最近事件 -->
    <div class="card">
      <div class="card-header">最近事件</div>
      <div class="timeline">
        <div v-for="(ev, i) in recentEvents" :key="i" class="timeline-item">
          <div class="timeline-time">{{ ev.event_time }}</div>
          <div class="timeline-body">{{ ev.event_text }}</div>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted, nextTick } from 'vue'
import * as echarts from 'echarts'
import { fetchDashboardData, statusMap, statusColors } from '../api/mock.js'

const stats = ref({ aircraft_count: 0, component_count: 0, active_installations: 0, maintenance_open: 0, retired_count: 0 })
const recentEvents = ref([])
const statusChartRef = ref(null)
const aircraftChartRef = ref(null)

onMounted(async () => {
  const data = await fetchDashboardData()
  stats.value = data.stats
  recentEvents.value = data.recent_events

  await nextTick()
  renderStatusChart(data.status_rows)
  renderAircraftChart(data.aircraft_rows)
})

function renderStatusChart(rows) {
  if (!statusChartRef.value) return
  const chart = echarts.init(statusChartRef.value)
  chart.setOption({
    tooltip: { trigger: 'item', formatter: '{b}: {c} ({d}%)' },
    legend: { bottom: 0 },
    series: [{
      type: 'pie',
      radius: ['48%', '78%'],
      center: ['50%', '45%'],
      avoidLabelOverlap: false,
      itemStyle: { borderRadius: 6, borderColor: '#fff', borderWidth: 3 },
      label: { show: false },
      emphasis: { label: { show: true, fontSize: 14, fontWeight: 'bold' } },
      data: rows.map(r => ({
        name: statusMap[r.current_status] || r.current_status,
        value: r.cnt,
        itemStyle: { color: statusColors[r.current_status] || '#94a3b8' },
      })),
    }],
  })
}

function renderAircraftChart(rows) {
  if (!aircraftChartRef.value) return
  const chart = echarts.init(aircraftChartRef.value)
  chart.setOption({
    tooltip: { trigger: 'axis' },
    xAxis: {
      type: 'category',
      data: rows.map(r => r.aircraft_code),
      axisLabel: { fontSize: 12, fontWeight: 600 },
    },
    yAxis: { type: 'value', minInterval: 1 },
    series: [{
      type: 'bar',
      data: rows.map(r => r.installed_component_count),
      itemStyle: {
        borderRadius: [6, 6, 0, 0],
        color: new echarts.graphic.LinearGradient(0, 0, 0, 1, [
          { offset: 0, color: '#0d9488' },
          { offset: 1, color: '#5eead4' },
        ]),
      },
      barWidth: '40%',
    }],
    grid: { top: 10, right: 20, bottom: 30, left: 40 },
  })
}
</script>
