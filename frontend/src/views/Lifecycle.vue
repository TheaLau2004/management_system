<template>
  <div>
    <div class="page-header">
      <h2>生命周期追溯</h2>
      <p>按部件编号追溯安装、拆卸、维修、飞行使用与退役历史</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="card timeline-range-query">
      <div class="card-header">时间段追溯查询</div>
      <p class="timeline-range-intro">
        完整生命周期用于展示全过程；时间段追溯用于筛选某段时间内发生的状态变化和使用记录。
      </p>
      <div class="form-grid timeline-range-form">
        <label class="field">
          <span>部件编号</span>
          <input v-model="selectedComponentNo" list="lifecycle-component-options" placeholder="输入或选择部件编号" />
          <datalist id="lifecycle-component-options">
            <option v-for="option in componentOptions" :key="option.component_no" :value="option.component_no">
              {{ option.component_no }}｜{{ option.model_code || '型号待查询' }}｜{{ option.batch_no || '批次待查询' }}
            </option>
          </datalist>
        </label>
        <label class="field">
          <span>开始时间</span>
          <input v-model="rangeStartTime" type="datetime-local" />
        </label>
        <label class="field">
          <span>结束时间</span>
          <input v-model="rangeEndTime" type="datetime-local" />
        </label>
        <div class="timeline-range-action">
          <button class="btn btn-primary" :disabled="rangeLoading" @click="searchRange">
            {{ rangeLoading ? '查询中...' : '查询该时间段状态变化' }}
          </button>
          <button class="btn btn-outline" :disabled="loading" @click="search">
            {{ loading ? '查询中...' : '查询完整生命周期' }}
          </button>
        </div>
      </div>
      <div class="hint-line">默认展示 DEMO-C-HYD-001；也可从当前部件台账候选中选择，或直接输入其他编号。</div>
      <div v-if="componentOptionsTruncated" class="hint-line">当前候选限制为前 500 个部件；其他编号仍可手动输入。</div>
      <div class="hint-line">本查询为只读查询，不改变数据库数据。</div>
      <div v-if="rangeError" class="inline-error timeline-range-error">{{ formatError(rangeError) }}</div>
    </div>

    <template v-if="rangeData">
      <div class="two-col timeline-range-snapshots">
        <div class="card">
          <div class="card-header">区间起点状态</div>
          <div class="detail-grid timeline-snapshot-grid">
            <div class="detail-row"><span class="detail-label">查询时点</span><span class="detail-value">{{ formatDateTime(rangeData.start_snapshot.as_of_time) }}</span></div>
            <div class="detail-row"><span class="detail-label">状态</span><span class="detail-value"><span :class="`badge ${statusClass(rangeData.start_snapshot.status)}`">{{ formatStatus(rangeData.start_snapshot.status) }}</span></span></div>
            <div class="detail-row"><span class="detail-label">飞机</span><span class="detail-value">{{ rangeData.start_snapshot.aircraft_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">位置</span><span class="detail-value">{{ rangeData.start_snapshot.position_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">维修状态</span><span class="detail-value">{{ rangeData.start_snapshot.maintenance_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">重建依据</span><span class="detail-value">{{ snapshotSourceText(rangeData.start_snapshot.status_source) }}</span></div>
          </div>
          <div v-if="rangeData.start_snapshot.status_is_estimated" class="data-note">该时点状态包含基于已知历史事件的估计，详见查询口径说明。</div>
        </div>

        <div class="card">
          <div class="card-header">区间终点状态</div>
          <div class="detail-grid timeline-snapshot-grid">
            <div class="detail-row"><span class="detail-label">查询时点</span><span class="detail-value">{{ formatDateTime(rangeData.end_snapshot.as_of_time) }}</span></div>
            <div class="detail-row"><span class="detail-label">状态</span><span class="detail-value"><span :class="`badge ${statusClass(rangeData.end_snapshot.status)}`">{{ formatStatus(rangeData.end_snapshot.status) }}</span></span></div>
            <div class="detail-row"><span class="detail-label">飞机</span><span class="detail-value">{{ rangeData.end_snapshot.aircraft_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">位置</span><span class="detail-value">{{ rangeData.end_snapshot.position_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">维修状态</span><span class="detail-value">{{ rangeData.end_snapshot.maintenance_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">重建依据</span><span class="detail-value">{{ snapshotSourceText(rangeData.end_snapshot.status_source) }}</span></div>
          </div>
          <div v-if="rangeData.end_snapshot.status_is_estimated" class="data-note">该时点状态包含基于已知历史事件的估计，详见查询口径说明。</div>
        </div>
      </div>

      <div class="card">
        <div class="card-header">区间统计摘要</div>
        <div class="stat-mini-grid timeline-range-summary">
          <div><span>事件数量</span><strong>{{ rangeSummary.event_count }}</strong></div>
          <div><span>飞行次数</span><strong>{{ rangeSummary.flight_count }}</strong></div>
          <div><span>累计飞行小时</span><strong>{{ formatHours(rangeSummary.flight_hours) }}</strong></div>
          <div><span>安装事件</span><strong>{{ rangeSummary.install_count }}</strong></div>
          <div><span>拆卸事件</span><strong>{{ rangeSummary.remove_count }}</strong></div>
          <div><span>维修工单</span><strong>{{ rangeSummary.maintenance_count }}</strong></div>
          <div><span>区间内退役</span><strong>{{ rangeSummary.retired ? '是' : '否' }}</strong></div>
        </div>
      </div>

      <div class="card">
        <div class="card-header">区间事件时间线</div>
        <div v-if="rangeEvents.length === 0" class="empty-state">该时间段内没有可定位时间的生命周期事件</div>
        <div v-else class="timeline timeline-range-events">
          <div v-for="event in rangeEvents" :key="`${event.event_time}-${event.event_type}-${event.related_no || ''}`" class="timeline-item">
            <div class="timeline-time">{{ formatDateTime(event.event_time) }}</div>
            <div class="timeline-body">
              <span :class="`badge ${rangeEventClass(event.event_type)}`">{{ eventText(event.event_type) }}</span>
              <strong class="timeline-range-title">{{ event.title }}</strong>
              <div class="event-detail">{{ event.description || '-' }}</div>
              <div class="timeline-range-meta">{{ rangeEventMeta(event) }}</div>
            </div>
          </div>
        </div>
      </div>
    </template>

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
                <td>{{ maintenanceStatusText(order.database_current_status) }}</td>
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
import { getComponentLifecycle, getComponentTimelineRange, loadComponentOptions } from '../api/modules/components'
import { eventTypeText, formatDateTime, formatError, formatEventDetail, formatHours, formatStatus, statusClass } from '../utils/format'

const route = useRoute()
const selectedComponentNo = ref(route.query.component_no || DEFAULT_DEMO_COMPONENT_NO)
const searchedNo = ref('')
const data = ref(null)
const loading = ref(false)
const error = ref(null)
const notFound = ref(false)
const rangeStartTime = ref('2026-01-01T00:00')
const rangeEndTime = ref(DEFAULT_AS_OF_TIME.slice(0, 16))
const rangeData = ref(null)
const rangeLoading = ref(false)
const rangeError = ref(null)
const componentOptionsTruncated = ref(false)
const componentOptions = ref([
  { component_no: 'DEMO-C-HYD-001', model_code: 'DEMO-MODEL-HYD-PUMP', batch_no: '' },
  { component_no: 'DEMO-C-HYD-002', model_code: 'DEMO-MODEL-HYD-PUMP', batch_no: '' },
  { component_no: 'DEMO-C-CTRL-001', model_code: 'DEMO-MODEL-CTRL-SURF', batch_no: '' },
  { component_no: 'DEMO-C-FUEL-002', model_code: 'DEMO-MODEL-FUEL-VALVE', batch_no: '' },
  { component_no: 'DEMO-C-AVN-002', model_code: 'DEMO-MODEL-AVN-SENSOR', batch_no: '' },
])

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
const rangeEvents = computed(() => rangeData.value?.events || [])
const rangeSummary = computed(() => rangeData.value?.summary || {
  event_count: 0,
  flight_count: 0,
  flight_hours: 0,
  maintenance_count: 0,
  install_count: 0,
  remove_count: 0,
  retired: false,
})

onMounted(() => {
  loadLifecycleComponentOptions()
  search()
  searchRange()
})

async function loadLifecycleComponentOptions() {
  try {
    const result = await loadComponentOptions()
    const merged = new Map(componentOptions.value.map((item) => [item.component_no, item]))
    for (const item of result.options) merged.set(item.component_no, item)
    componentOptions.value = [...merged.values()].sort((left, right) => left.component_no.localeCompare(right.component_no))
    componentOptionsTruncated.value = result.truncated
  } catch {
    // Fixed demo candidates remain available when the optional list request fails.
  }
}

async function search() {
  const no = String(selectedComponentNo.value || '').trim()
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

async function searchRange() {
  const no = String(selectedComponentNo.value || '').trim()
  const startTime = String(rangeStartTime.value || '').trim()
  const endTime = String(rangeEndTime.value || '').trim()
  rangeError.value = null
  rangeData.value = null

  if (!no || !startTime || !endTime) {
    rangeError.value = { message: '部件编号、开始时间和结束时间均不能为空' }
    return
  }
  if (new Date(startTime).getTime() >= new Date(endTime).getTime()) {
    rangeError.value = { message: '开始时间必须严格早于结束时间' }
    return
  }

  rangeLoading.value = true
  try {
    const result = await getComponentTimelineRange(no, {
      start_time: startTime,
      end_time: endTime,
    })
    rangeData.value = result.data
  } catch (err) {
    rangeError.value = err
  } finally {
    rangeLoading.value = false
  }
}

function eventText(type) {
  return eventTypeText[type] || type || '-'
}

function maintenanceStatusText(status) {
  return {
    open: '待开始维修',
    in_progress: '维修中',
    completed: '已完成',
    cancelled: '取消维修',
  }[status] || status || '-'
}

function snapshotSourceText(source) {
  return eventText(source) || source || '-'
}

function rangeEventClass(type) {
  if (type === 'RETIREMENT') return 'badge-retired'
  if (type === 'FLIGHT') return 'badge-installed'
  if (type === 'INSTALL') return 'badge-available'
  if (type === 'REMOVE' || String(type || '').startsWith('MAINTENANCE_')) return 'badge-maintenance'
  return 'badge-neutral'
}

function rangeEventMeta(event) {
  const parts = []
  if (event.aircraft_no) parts.push(`飞机 ${event.aircraft_no}`)
  if (event.position_code) parts.push(`位置 ${event.position_code}`)
  if (event.operator_name) parts.push(`责任人 ${event.operator_name}`)
  if (event.related_no) parts.push(`关联编号 ${event.related_no}`)
  if (event.duration_hours !== null && event.duration_hours !== undefined) {
    parts.push(`时长 ${formatHours(event.duration_hours)}`)
  }
  return parts.join('；') || '无附加信息'
}

</script>
