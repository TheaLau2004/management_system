<template>
  <div>
    <div class="page-header">
      <h2>飞机装配清单</h2>
      <p>按业务快照时间查看飞机在指定时点的部件装配状态，体现历史装配查询和半开区间口径。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="card">
      <div class="toolbar" style="margin-bottom:0;">
        <select v-model="selectedAircraftNo" :disabled="aircraftLoading">
          <option value="">请选择飞机</option>
          <option v-for="aircraft in aircraftRows" :key="aircraft.aircraft_no" :value="aircraft.aircraft_no">
            {{ aircraft.aircraft_no }} - {{ aircraft.aircraft_model }}
          </option>
        </select>
        <button class="btn btn-primary" :disabled="!selectedAircraftNo || assemblyLoading" @click="loadAssembly">
          查询装配
        </button>
      </div>
      <div class="hint-line">默认展示 DEMO-AC-01 当前装配清单，覆盖液压、航电、起落架、控制面和燃油调节部件。</div>
      <div v-if="aircraftLoading" class="hint-line">正在加载飞机列表...</div>
      <div v-else-if="aircraftError" class="inline-error">飞机列表加载失败：{{ formatError(aircraftError) }}</div>
    </div>

    <div v-if="assemblyLoading" class="card state-card">正在加载指定业务时点的装配数据...</div>
    <div v-else-if="assemblyError" class="alert alert-error">
      飞机装配查询失败：{{ formatError(assemblyError) }}
    </div>

    <template v-if="assemblyData && !assemblyLoading">
      <div class="card">
        <div class="card-header">飞机基本信息</div>
        <div class="detail-grid">
          <div class="detail-row"><span class="detail-label">飞机编号</span><span class="detail-value">{{ assemblyData.aircraft.aircraft_no }}</span></div>
          <div class="detail-row"><span class="detail-label">飞机型号</span><span class="detail-value">{{ assemblyData.aircraft.aircraft_model }}</span></div>
          <div class="detail-row"><span class="detail-label">服役状态</span><span class="detail-value">{{ assemblyData.aircraft.service_status }}</span></div>
          <div class="detail-row"><span class="detail-label">建档时间</span><span class="detail-value">{{ formatDateTime(assemblyData.aircraft.created_at) }}</span></div>
        </div>
      </div>

      <div class="card">
        <div class="card-header">
          指定时点装配清单
          <span class="muted">共 {{ assemblyRows.length }} 个部件</span>
        </div>
        <div v-if="assemblyRows.length === 0" class="empty-state">该飞机在当前演示业务快照下没有在役装配记录，可用于查看历史转装或机队状态覆盖。</div>
        <div v-else class="table-wrap">
          <table>
            <thead>
              <tr>
                <th>位置</th>
                <th>部件编号</th>
                <th>型号</th>
                <th>类别</th>
                <th>安装时间</th>
                <th>本次装机小时</th>
                <th>本次装机飞行</th>
                <th>生命周期飞行</th>
                <th>寿命使用比例</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in assemblyRows" :key="`${row.position_code}-${row.component_no}`">
                <td><strong>{{ row.position_code }}</strong></td>
                <td>
                  <router-link :to="{ path: '/lifecycle', query: { component_no: row.component_no } }">
                    {{ row.component_no }}
                  </router-link>
                </td>
                <td>{{ row.model_code }}<br><span class="muted">{{ row.model_name }}</span></td>
                <td>{{ row.category }}</td>
                <td>{{ formatDateTime(row.installed_at) }}</td>
                <td>{{ formatHours(row.current_installation_hours) }}</td>
                <td>{{ formatHours(row.current_installation_flight_hours) }}</td>
                <td>{{ formatHours(row.lifetime_flight_hours) }}</td>
                <td>
                  <div v-if="row.life_usage_ratio !== null && row.life_usage_ratio !== undefined" class="progress-cell">
                    <div class="progress-track"><span :style="{ width: progressWidth(row.life_usage_ratio) }"></span></div>
                    <span>{{ formatPercent(row.life_usage_ratio) }}</span>
                  </div>
                  <span v-else>-</span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </template>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { DEFAULT_AS_OF_TIME_LABEL, DEFAULT_DEMO_AIRCRAFT_NO } from '../api/config'
import { getAircraftAssembly, listAircraft } from '../api/modules/aircraft'
import { formatDateTime, formatError, formatHours, formatPercent } from '../utils/format'

const aircraftRows = ref([])
const selectedAircraftNo = ref(DEFAULT_DEMO_AIRCRAFT_NO)
const aircraftLoading = ref(false)
const assemblyLoading = ref(false)
const aircraftError = ref(null)
const assemblyError = ref(null)
const assemblyData = ref(null)

const assemblyRows = computed(() => assemblyData.value?.assembly || [])

onMounted(async () => {
  await loadAircraft()
  if (selectedAircraftNo.value) await loadAssembly()
})

async function loadAircraft() {
  aircraftLoading.value = true
  aircraftError.value = null
  try {
    const result = await listAircraft({ page: 1, page_size: 100 })
    aircraftRows.value = result.data || []
    if (!aircraftRows.value.some(row => row.aircraft_no === selectedAircraftNo.value)) {
      selectedAircraftNo.value = aircraftRows.value[0]?.aircraft_no || ''
    }
  } catch (error) {
    aircraftError.value = error
  } finally {
    aircraftLoading.value = false
  }
}

async function loadAssembly() {
  if (!selectedAircraftNo.value) return
  assemblyLoading.value = true
  assemblyError.value = null
  assemblyData.value = null
  try {
    const result = await getAircraftAssembly(selectedAircraftNo.value)
    assemblyData.value = result.data
  } catch (error) {
    assemblyError.value = error
  } finally {
    assemblyLoading.value = false
  }
}

function progressWidth(value) {
  const ratio = Math.max(0, Math.min(1, Number(value) || 0))
  return `${ratio * 100}%`
}
</script>
