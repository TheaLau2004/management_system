<template>
  <div>
    <div class="page-header">
      <h2>生命周期追溯</h2>
      <p>按部件编号追溯安装、拆卸、维修、飞行使用与退役历史</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="card">
      <div class="toolbar" style="margin-bottom:0;">
        <input
          v-model="componentNo"
          placeholder="输入部件编号，如 DEMO-C-HYD-001"
          style="min-width:320px;"
          @keyup.enter="search"
        />
        <button class="btn btn-primary" @click="search">查询</button>
        <button v-if="data" class="btn btn-outline btn-sm" @click="exportCSV">导出 CSV</button>
      </div>
      <div class="hint-line">默认展示 DEMO-C-HYD-001：液压泵组件的完整生命周期演示链。</div>
    </div>

    <div v-if="loading" class="card state-card">正在加载真实数据库数据...</div>
    <div v-else-if="error" class="alert alert-error">
      后端接口连接失败，请确认 FastAPI 已启动。{{ formatError(error) }}
    </div>
    <div v-else-if="notFound" class="alert alert-error">未找到部件 "{{ searchedNo }}"，请检查编号是否正确。</div>

    <template v-if="data">
      <div class="card">
        <div class="card-header">部件基本信息</div>
        <div class="detail-grid">
          <div class="detail-row"><span class="detail-label">部件编号</span><span class="detail-value">{{ data.component.component_no }}</span></div>
          <div class="detail-row"><span class="detail-label">型号</span><span class="detail-value">{{ data.component.model_code }} - {{ data.component.model_name }}</span></div>
          <div class="detail-row"><span class="detail-label">类别</span><span class="detail-value">{{ data.component.category }}</span></div>
          <div class="detail-row"><span class="detail-label">批次号</span><span class="detail-value">{{ data.component.batch_no }}</span></div>
          <div class="detail-row"><span class="detail-label">数据库当前状态</span><span class="detail-value"><span :class="`badge ${statusClass(data.component.database_current_status)}`">{{ formatStatus(data.component.database_current_status) }}</span></span></div>
          <div class="detail-row"><span class="detail-label">入库时间</span><span class="detail-value">{{ formatDateTime(data.component.inbound_at) }}</span></div>
        </div>
      </div>

      <div class="two-col">
        <div class="card">
          <div class="card-header">业务时点位置</div>
          <div v-if="data.location_as_of" class="detail-grid" style="grid-template-columns:1fr;">
            <div class="detail-row"><span class="detail-label">飞机</span><span class="detail-value">{{ data.location_as_of.aircraft_no }}</span></div>
            <div class="detail-row"><span class="detail-label">位置</span><span class="detail-value">{{ data.location_as_of.position_code }}</span></div>
            <div class="detail-row"><span class="detail-label">安装时间</span><span class="detail-value">{{ formatDateTime(data.location_as_of.installed_at) }}</span></div>
          </div>
          <div v-else class="empty-state">该业务时点未安装在飞机上</div>
        </div>

        <div class="card">
          <div class="card-header">使用统计</div>
          <div class="stat-mini-grid">
            <div><span>安装次数</span><strong>{{ usage.installation_count }}</strong></div>
            <div><span>已关闭装机</span><strong>{{ formatHours(usage.closed_installation_hours) }}</strong></div>
            <div><span>当前装机</span><strong>{{ formatHours(usage.active_installation_hours) }}</strong></div>
            <div><span>总装机</span><strong>{{ formatHours(usage.total_installation_hours) }}</strong></div>
            <div><span>飞行次数</span><strong>{{ usage.flight_count }}</strong></div>
            <div><span>飞行小时</span><strong>{{ formatHours(usage.flight_hours) }}</strong></div>
          </div>
        </div>
      </div>

      <div class="card">
        <div class="card-header">生命周期事件时间线</div>
        <div v-if="events.length === 0" class="empty-state">暂无事件</div>
        <div v-else class="timeline">
          <div v-for="event in events" :key="`${event.event_time}-${event.event_type}-${event.event_order}`" class="timeline-item">
            <div class="timeline-time">{{ formatDateTime(event.event_time) }}</div>
            <div class="timeline-body">
              <strong>{{ eventText(event.event_type) }}</strong>
              <span class="muted"> / {{ event.event_type }}</span>
              <div class="event-detail">{{ formatEventDetail(event) }}</div>
            </div>
          </div>
        </div>
      </div>

      <div class="card">
        <div class="card-header">维修工单</div>
        <div v-if="maintenanceOrders.length === 0" class="empty-state">暂无维修工单</div>
        <div v-else class="table-wrap">
          <table>
            <thead>
              <tr>
                <th>ID</th>
                <th>类型</th>
                <th>状态</th>
                <th>结果</th>
                <th>创建</th>
                <th>送修</th>
                <th>开始</th>
                <th>完成</th>
                <th>取消原因</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="order in maintenanceOrders" :key="order.maintenance_id">
                <td>{{ order.maintenance_id }}</td>
                <td>{{ order.maintenance_type }}</td>
                <td>{{ order.database_current_status }}</td>
                <td>{{ order.result || '-' }}</td>
                <td>{{ formatDateTime(order.created_at) }}</td>
                <td>{{ formatDateTime(order.sent_at) }}</td>
                <td>{{ formatDateTime(order.started_at) }}</td>
                <td>{{ formatDateTime(order.completed_at) }}</td>
                <td>{{ order.cancel_reason || '-' }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <div class="card">
        <div class="card-header">退役信息</div>
        <div v-if="!data.retirement" class="empty-state">截至该业务快照时间未退役</div>
        <div v-else class="detail-grid">
          <div class="detail-row"><span class="detail-label">退役时间</span><span class="detail-value">{{ formatDateTime(data.retirement.retired_at) }}</span></div>
          <div class="detail-row"><span class="detail-label">退役原因</span><span class="detail-value">{{ data.retirement.reason }}</span></div>
          <div class="detail-row"><span class="detail-label">来源维修工单</span><span class="detail-value">{{ data.retirement.source_maintenance_id || '-' }}</span></div>
          <div class="detail-row"><span class="detail-label">备注</span><span class="detail-value">{{ data.retirement.remark || '-' }}</span></div>
        </div>
      </div>
    </template>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import { DEFAULT_AS_OF_TIME, DEFAULT_AS_OF_TIME_LABEL, DEFAULT_DEMO_COMPONENT_NO } from '../api/config'
import { getComponentLifecycle } from '../api/modules/components'
import { eventTypeText, formatDateTime, formatError, formatEventDetail, formatHours, formatStatus, statusClass } from '../utils/format'

const route = useRoute()
const componentNo = ref(route.query.component_no || DEFAULT_DEMO_COMPONENT_NO)
const searchedNo = ref('')
const data = ref(null)
const loading = ref(false)
const error = ref(null)
const notFound = ref(false)

const usage = computed(() => data.value?.usage_summary || {
  installation_count: 0,
  closed_installation_hours: 0,
  active_installation_hours: 0,
  total_installation_hours: 0,
  flight_count: 0,
  flight_hours: 0,
})
const events = computed(() => data.value?.events || [])
const maintenanceOrders = computed(() => data.value?.maintenance_orders || [])

onMounted(search)

async function search() {
  const no = String(componentNo.value || '').trim()
  if (!no) return
  searchedNo.value = no
  loading.value = true
  error.value = null
  notFound.value = false
  data.value = null
  try {
    const result = await getComponentLifecycle(no, { as_of_time: DEFAULT_AS_OF_TIME })
    data.value = result.data
    notFound.value = !result.data
  } catch (err) {
    if (err.status === 404) {
      notFound.value = true
    } else {
      error.value = err
    }
  } finally {
    loading.value = false
  }
}

function eventText(type) {
  return eventTypeText[type] || type || '-'
}

function exportCSV() {
  if (!data.value) return
  const lines = ['section,key,value']
  const component = data.value.component
  for (const key of ['component_no', 'model_code', 'model_name', 'category', 'batch_no', 'database_current_status']) {
    lines.push(`basic,${key},${csvValue(component[key])}`)
  }
  Object.entries(usage.value).forEach(([key, value]) => {
    lines.push(`usage,${key},${csvValue(value)}`)
  })
  events.value.forEach(event => {
    lines.push(`event,${csvValue(formatDateTime(event.event_time))},${csvValue(`${eventText(event.event_type)}：${formatEventDetail(event)}`)}`)
  })
  maintenanceOrders.value.forEach(order => {
    lines.push(`maintenance,${order.maintenance_id},${csvValue(`${order.maintenance_type} / ${order.database_current_status} / ${order.result || ''}`)}`)
  })
  if (data.value.retirement) {
    lines.push(`retirement,${csvValue(formatDateTime(data.value.retirement.retired_at))},${csvValue(data.value.retirement.reason)}`)
  }
  const blob = new Blob([lines.join('\n') + '\n'], { type: 'text/csv;charset=utf-8' })
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = `${component.component_no}_lifecycle.csv`
  link.click()
  URL.revokeObjectURL(url)
}

function csvValue(value) {
  const text = String(value ?? '')
  return `"${text.replaceAll('"', '""')}"`
}
</script>
