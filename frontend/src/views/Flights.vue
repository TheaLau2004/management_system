<template>
  <div>
    <div class="page-header">
      <h2>飞行日志</h2>
      <p>登记真实飞行任务，并通过飞机与完整飞行时间区间关联当时装机部件。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="operation-warning">
      <strong>真实写入与数据库裁决</strong>
      本页调用 <code>POST /api/v1/flights</code>。飞行时长由起降时间自动计算，不作为独立事实提交；成功登记会真实改变 demo 库。
    </div>

    <section class="operation-section operation-presets-section">
      <div class="operation-section-heading">
        <div><h3>快速填充演示场景</h3><p>按钮只填充表单，不会自动提交。</p></div>
        <span class="badge badge-neutral">只填表，不执行接口</span>
      </div>
      <div class="scenario-grid operation-preset-grid">
        <article v-for="scenario in flightScenarios" :key="scenario.key" class="scenario-card">
          <div class="scenario-card-header"><span class="scenario-index">{{ scenario.code }}</span><h4>{{ scenario.title }}</h4></div>
          <p>{{ scenario.description }}</p>
          <button class="btn btn-outline btn-sm" type="button" :disabled="submitting || !scenarioAvailable(scenario)" @click="fillScenario(scenario)">
            {{ scenario.buttonText }}
          </button>
        </article>
      </div>
      <p v-if="!retiredAircraft" class="preview-disclaimer">当前 demo 库没有 retired 飞机，退役飞机场景暂不可用。</p>
    </section>

    <section class="card operation-section">
      <div class="card-header"><span>飞行日志登记</span><span class="muted">POST /api/v1/flights</span></div>
      <div class="operation-form-layout">
        <form class="form-grid operation-request-form" @submit.prevent="submitFlight">
          <div class="form-group form-span-2">
            <label for="flight-aircraft-candidate">真实飞机候选</label>
            <select id="flight-aircraft-candidate" v-model="aircraftSelection" :disabled="aircraftLoading" @change="applyAircraftCandidate">
              <option value="">手工输入，或从飞机台账选择</option>
              <option v-for="item in aircraft" :key="item.aircraft_no" :value="item.aircraft_no">{{ aircraftLabel(item) }}</option>
            </select>
          </div>

          <div class="form-group">
            <label for="flight-aircraft-no">飞机 aircraft_no</label>
            <input id="flight-aircraft-no" v-model.trim="form.aircraft_no" required @input="handleAircraftInput" @blur="refreshAssemblyPreview" />
          </div>
          <div class="form-group">
            <label for="flight-mission-no">任务编号 mission_no</label>
            <input id="flight-mission-no" v-model.trim="form.mission_no" required />
          </div>
          <div class="form-group">
            <label for="flight-mission-type">任务类型 mission_type</label>
            <select id="flight-mission-type" v-model="form.mission_type" required>
              <option value="training">training（训练）</option>
              <option value="patrol">patrol（巡航）</option>
              <option value="transport">transport（运输）</option>
              <option value="test">test（试飞）</option>
            </select>
          </div>
          <div class="form-group">
            <label>自动计算飞行小时</label>
            <input :value="computedFlightHours === null ? '-' : `${computedFlightHours} h`" readonly />
          </div>
          <div class="form-group">
            <label for="flight-takeoff">起飞时间 takeoff_time</label>
            <input id="flight-takeoff" v-model="form.takeoff_time" type="datetime-local" required @change="refreshAssemblyPreview" />
          </div>
          <div class="form-group">
            <label for="flight-landing">降落时间 landing_time</label>
            <input id="flight-landing" v-model="form.landing_time" type="datetime-local" required />
          </div>
          <div class="form-group form-span-2">
            <label for="flight-remark">备注 remark</label>
            <textarea id="flight-remark" v-model.trim="form.remark" rows="3"></textarea>
          </div>
          <div class="form-actions form-span-2">
            <button class="btn btn-primary" type="submit" :disabled="submitting">{{ submitting ? '数据库事务处理中...' : '提交飞行日志' }}</button>
            <span class="form-action-note">风险提示不会禁用提交，非法申请仍交由后端和数据库裁决。</span>
          </div>
        </form>

        <aside class="operation-status-panel operation-preview-panel">
          <div class="operation-preview-heading"><h3>飞行前装配影响预览</h3><span v-if="previewLoading" class="muted">刷新中...</span></div>
          <div v-if="previewError" class="inline-error">预览读取失败：{{ formatError(previewError) }}</div>
          <template v-else>
            <div class="detail-row"><span class="detail-label">飞机编号</span><span class="detail-value">{{ form.aircraft_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">飞机状态</span><span class="detail-value">{{ selectedAircraft?.service_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">起飞时间</span><span class="detail-value">{{ formatDateTime(form.takeoff_time) }}</span></div>
            <div class="detail-row"><span class="detail-label">降落时间</span><span class="detail-value">{{ formatDateTime(form.landing_time) }}</span></div>
            <div class="detail-row"><span class="detail-label">飞行小时</span><span class="detail-value">{{ computedFlightHours === null ? '-' : `${computedFlightHours} h` }}</span></div>
            <div class="detail-row"><span class="detail-label">起飞时点装配部件</span><span class="detail-value">{{ assemblyRows.length }}</span></div>
          </template>
          <div v-if="assemblyRows.length" class="operation-impact-list">
            <strong>预计关联部件</strong>
            <span v-for="component in assemblyRows" :key="component.component_no">{{ component.component_no }}｜{{ component.model_code }}｜{{ component.position_code }}</span>
          </div>
          <div :class="['operation-risk', `operation-risk-${risk.level}`]"><strong>{{ risk.title }}</strong><p>{{ risk.message }}</p></div>
          <p class="preview-disclaimer">装配清单按起飞时点查询；最终关联要求部件安装区间完整覆盖本次飞行，以后端返回和生命周期统计为准。</p>
        </aside>
      </div>

      <div v-if="result" :class="['operation-result', resultClass]">
        <div class="operation-result-title"><strong>{{ result.success ? '飞行日志登记成功' : '飞行日志已被拒绝' }}</strong><span>{{ result.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span></div>
        <div class="operation-result-grid"><span>HTTP {{ result.status || '网络失败' }}</span><code>{{ result.error_code || 'SUCCESS' }}</code><span>{{ formatDateTime(result.occurred_at) }}</span></div>
        <p>{{ result.message }}</p>
        <div class="operation-result-summary">
          <div><span>flight_id</span><strong>{{ result.data?.flight_id || '-' }}</strong></div>
          <div><span>飞机 / 任务</span><strong>{{ result.request.aircraft_no }} / {{ result.request.mission_no }}</strong></div>
          <div><span>飞行区间</span><strong>{{ formatDateTime(result.request.takeoff_time) }} → {{ formatDateTime(result.request.landing_time) }}</strong></div>
          <div><span>飞行小时</span><strong>{{ result.data?.flight_hours ?? computedFlightHours ?? '-' }}</strong></div>
          <div><span>任务类型</span><strong>{{ result.request.mission_type }}</strong></div>
          <div><span>记录数量</span><strong>{{ result.before?.matching_flight_count ?? '-' }} → {{ result.after?.matching_flight_count ?? '-' }}</strong></div>
          <div><span>关联部件数</span><strong>{{ result.data?.affected_component_count ?? result.after?.assembly_components?.length ?? '-' }}</strong></div>
          <div><span>失败无副作用</span><strong>{{ result.sideEffectFree === null ? '-' : (result.sideEffectFree ? '是' : '否，请复核') }}</strong></div>
        </div>
        <div v-if="result.data?.affected_components?.length" class="operation-impact-list operation-result-impact">
          <strong>本次飞行实际关联部件</strong><span v-for="componentNo in result.data.affected_components" :key="componentNo">{{ componentNo }}</span>
        </div>
        <div v-if="!result.success && result.sideEffectFree !== null" class="operation-side-effect-proof"><strong>{{ result.sideEffectFree ? '失败后证据复核通过' : '失败后状态需要人工复核' }}</strong><span>{{ result.sideEffectFree ? '同任务编号的 flight_log 数量和装配证据均未改变。' : '前后证据不一致，请检查数据库。' }}</span></div>
        <div v-if="result.success" class="alert alert-warning operation-reset-alert">demo 库已新增真实 flight_log；如需正式演示或录屏，请人工执行完整 reset、schema、seed、verify。</div>
        <details><summary>查看提交前后证据</summary><div class="evidence-grid"><div><strong>提交前</strong><pre>{{ toJson(result.before) }}</pre></div><div><strong>提交后</strong><pre>{{ toJson(result.after) }}</pre></div></div></details>
        <details v-if="result.details"><summary>查看后端错误详情</summary><pre>{{ toJson(result.details) }}</pre></details>
      </div>
    </section>

    <section class="card operation-section">
      <div class="card-header"><span>飞行日志列表</span><span class="muted">GET /api/v1/flights</span></div>
      <div v-if="listLoading" class="state-card">正在加载真实飞行日志...</div>
      <div v-else-if="listError" class="alert alert-error">飞行日志加载失败：{{ formatError(listError) }}</div>
      <div v-else class="table-wrap">
        <table>
          <thead><tr><th>任务编号</th><th>飞机</th><th>任务类型</th><th>起飞时间</th><th>降落时间</th><th>飞行小时</th><th>关联部件</th><th>备注</th></tr></thead>
          <tbody>
            <tr v-for="flight in flights" :key="flight.flight_id">
              <td><strong>{{ flight.mission_no || '-' }}</strong></td><td>{{ flight.aircraft_no }}</td><td>{{ flight.mission_type || '-' }}</td>
              <td>{{ formatDateTime(flight.takeoff_time) }}</td><td>{{ formatDateTime(flight.landing_time) }}</td><td>{{ flight.flight_hours }}</td>
              <td>{{ flight.affected_component_count }}</td><td>{{ flight.remark || '-' }}</td>
            </tr>
            <tr v-if="!flights.length"><td colspan="8" class="empty-cell">暂无飞行日志</td></tr>
          </tbody>
        </table>
      </div>
    </section>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { getAircraftAssembly, listAircraft } from '../api/modules/aircraft'
import { getComponentLifecycle } from '../api/modules/components'
import { createFlightLog, listFlightLogs } from '../api/modules/flights'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { formatDateTime, formatError } from '../utils/format'

const flightScenarios = [
  { key: 'legal', code: '1', title: '合法飞行日志', buttonText: '填充合法飞行日志样例', description: '为在役飞机登记 2.5 小时训练任务。', payload: { aircraft_no: 'DEMO-AC-01', mission_no: 'DEMO-FLT-20260729-01', mission_type: 'training', takeoff_time: '2026-07-29T08:00', landing_time: '2026-07-29T10:30', remark: '阶段 8.3.7 飞行日志登记演示；用于验证飞行使用与装机部件关联。' } },
  { key: 'invalid-time', code: '2', title: '时间倒置', buttonText: '填充非法飞行日志样例：时间倒置', description: '降落时间早于起飞时间，由数据库拒绝。', payload: { aircraft_no: 'DEMO-AC-01', mission_no: 'DEMO-FLT-INVALID-TIME', mission_type: 'training', takeoff_time: '2026-07-29T12:00', landing_time: '2026-07-29T11:00', remark: '非法演示：降落时间早于起飞时间。' } },
  { key: 'missing-aircraft', code: '3', title: '不存在飞机', buttonText: '填充非法飞行日志样例：不存在飞机', description: '不存在的飞机不能产生飞行日志。', payload: { aircraft_no: 'DEMO-AC-NOT-FOUND', mission_no: 'DEMO-FLT-NOT-FOUND', mission_type: 'training', takeoff_time: '2026-07-29T13:00', landing_time: '2026-07-29T14:00', remark: '非法演示：不存在的飞机不能产生飞行记录。' } },
  { key: 'retired-aircraft', code: '4', title: '退役飞机', buttonText: '填充非法飞行日志样例：退役飞机', description: '退役飞机不得产生新的飞行日志。', requiresRetiredAircraft: true, payload: { aircraft_no: '', mission_no: 'DEMO-FLT-RETIRED-AIRCRAFT', mission_type: 'training', takeoff_time: '2026-07-29T15:00', landing_time: '2026-07-29T16:00', remark: '非法演示：退役飞机不能登记飞行日志。' } },
]

const form = reactive({ ...flightScenarios[0].payload })
const aircraft = ref([])
const aircraftSelection = ref(form.aircraft_no)
const assembly = ref(null)
const flights = ref([])
const aircraftLoading = ref(false)
const previewLoading = ref(false)
const previewError = ref(null)
const listLoading = ref(false)
const listError = ref(null)
const submitting = ref(false)
const result = ref(null)
let previewRequestId = 0

const selectedAircraft = computed(() => aircraft.value.find((item) => item.aircraft_no === form.aircraft_no) || null)
const retiredAircraft = computed(() => aircraft.value.find((item) => item.service_status === 'retired') || null)
const assemblyRows = computed(() => assembly.value?.assembly || [])
const computedFlightHours = computed(() => {
  const takeoff = new Date(form.takeoff_time).getTime()
  const landing = new Date(form.landing_time).getTime()
  if (!Number.isFinite(takeoff) || !Number.isFinite(landing)) return null
  return Math.round(((landing - takeoff) / 3600000) * 100) / 100
})
const risk = computed(() => {
  if (previewLoading.value) return { level: 'neutral', title: '正在读取装配影响', message: '请稍候。' }
  const risks = []
  if (!form.aircraft_no) risks.push('尚未填写飞机编号')
  else if (!selectedAircraft.value) risks.push('飞机不存在，后端预计返回 RESOURCE_NOT_FOUND')
  else if (selectedAircraft.value.service_status !== 'in_service') risks.push(`飞机状态为 ${selectedAircraft.value.service_status}，数据库预计拒绝飞行登记`)
  if (computedFlightHours.value === null) risks.push('起飞和降落时间尚未完整')
  else if (computedFlightHours.value <= 0) risks.push('降落时间必须严格晚于起飞时间')
  if (risks.length) return { level: 'danger', title: '预计飞行日志会被拒绝', message: `${risks.join('；')}。` }
  if (!assemblyRows.value.length) return { level: 'neutral', title: '时间合理，但没有装配影响对象', message: '该飞机在起飞时点没有装配部件，飞行日志仍可登记，但不会产生部件飞行关联。' }
  return { level: 'success', title: '当前具备登记前提', message: `飞机在役、时间区间合理，起飞时点预计关联 ${assemblyRows.value.length} 个装机部件。` }
})
const resultClass = computed(() => result.value?.success ? 'operation-result-success' : result.value?.status === 409 ? 'operation-result-conflict' : 'operation-result-error')

onMounted(async () => {
  await Promise.all([loadAircraft(), loadFlights()])
  aircraftSelection.value = aircraft.value.some((item) => item.aircraft_no === form.aircraft_no) ? form.aircraft_no : ''
  await refreshAssemblyPreview()
})

async function loadAircraft() {
  aircraftLoading.value = true
  try {
    const response = await listAircraft({ page: 1, page_size: 100 })
    aircraft.value = response.data || []
  } catch (error) {
    previewError.value = error
  } finally {
    aircraftLoading.value = false
  }
}

async function loadFlights() {
  listLoading.value = true
  listError.value = null
  try {
    const response = await listFlightLogs({ page: 1, page_size: 100 })
    flights.value = response.data || []
  } catch (error) {
    listError.value = error
  } finally {
    listLoading.value = false
  }
}

async function refreshAssemblyPreview() {
  const requestId = ++previewRequestId
  previewError.value = null
  assembly.value = null
  if (!form.aircraft_no || !form.takeoff_time || !selectedAircraft.value) return
  previewLoading.value = true
  try {
    const response = await getAircraftAssembly(form.aircraft_no, { as_of_time: form.takeoff_time })
    if (requestId === previewRequestId) assembly.value = response.data
  } catch (error) {
    if (requestId === previewRequestId) previewError.value = error
  } finally {
    if (requestId === previewRequestId) previewLoading.value = false
  }
}

function aircraftLabel(item) { return `${item.aircraft_no}｜${item.aircraft_model}｜${item.service_status}` }
function applyAircraftCandidate() { if (aircraftSelection.value) form.aircraft_no = aircraftSelection.value; result.value = null; refreshAssemblyPreview() }
function handleAircraftInput() { aircraftSelection.value = aircraft.value.some((item) => item.aircraft_no === form.aircraft_no) ? form.aircraft_no : ''; result.value = null }
function scenarioAvailable(scenario) { return !scenario.requiresRetiredAircraft || Boolean(retiredAircraft.value) }
async function fillScenario(scenario) { Object.assign(form, scenario.payload); if (scenario.requiresRetiredAircraft && retiredAircraft.value) form.aircraft_no = retiredAircraft.value.aircraft_no; aircraftSelection.value = aircraft.value.some((item) => item.aircraft_no === form.aircraft_no) ? form.aircraft_no : ''; result.value = null; await refreshAssemblyPreview() }

async function fetchEvidence(missionNo, aircraftNo, takeoffTime) {
  try {
    const flightResponse = await listFlightLogs({ page: 1, page_size: 100, mission_no: missionNo })
    const aircraftItem = aircraft.value.find((item) => item.aircraft_no === aircraftNo) || null
    let assemblyData = null
    if (aircraftItem && takeoffTime) {
      try { assemblyData = (await getAircraftAssembly(aircraftNo, { as_of_time: takeoffTime })).data } catch { assemblyData = null }
    }
    const assemblyComponents = (assemblyData?.assembly || []).map((item) => item.component_no)
    let trackedComponentUsage = null
    if (assemblyComponents.length) {
      try {
        const lifecycle = (await getComponentLifecycle(assemblyComponents[0])).data
        trackedComponentUsage = { component_no: assemblyComponents[0], flight_count: lifecycle?.usage_summary?.flight_count ?? null, flight_hours: lifecycle?.usage_summary?.flight_hours ?? null }
      } catch { trackedComponentUsage = null }
    }
    return { matching_flight_count: flightResponse.meta?.total ?? (flightResponse.data || []).length, matching_flights: flightResponse.data || [], aircraft: aircraftItem, assembly_components: assemblyComponents, tracked_component_usage: trackedComponentUsage }
  } catch (error) {
    return { mission_no: missionNo, evidence_error: formatError(error) }
  }
}

function evidenceEqual(before, after) { return JSON.stringify(before) === JSON.stringify(after) }

async function submitFlight() {
  submitting.value = true
  try {
    result.value = null
    const request = { aircraft_no: form.aircraft_no.trim(), mission_no: form.mission_no.trim(), mission_type: form.mission_type, takeoff_time: form.takeoff_time, landing_time: form.landing_time, remark: form.remark.trim() || null }
    const before = await fetchEvidence(request.mission_no, request.aircraft_no, request.takeoff_time)
    let outcome
    try {
      const response = await createFlightLog(request)
      outcome = { success: true, status: 200, error_code: null, message: response.message || '飞行日志登记成功', data: response.data, details: null }
    } catch (error) {
      outcome = { success: false, status: error.status || 0, error_code: error.error_code || 'REQUEST_FAILED', message: error.message || '飞行日志已被拒绝', data: null, details: error.details || null }
    }
    await Promise.all([loadFlights(), refreshAssemblyPreview()])
    const after = await fetchEvidence(request.mission_no, request.aircraft_no, request.takeoff_time)
    result.value = { ...outcome, request, before, after, occurred_at: new Date().toISOString(), sideEffectFree: outcome.success ? null : evidenceEqual(before, after) }
  } finally {
    submitting.value = false
  }
}

function toJson(value) { return JSON.stringify(value, null, 2) }
</script>
