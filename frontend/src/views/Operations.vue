<template>
  <div>
    <div class="page-header">
      <h2>安装操作</h2>
      <p>自由选择业务对象、预览安装风险，并将申请交由数据库事务作出最终判断。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="operation-warning">
      <strong>真实写入与数据库裁决</strong>
      本页调用真实后端接口，最终由数据库存储过程、约束和触发器判断是否允许安装。
      成功安装会真实改变 <code>aviation_maintenance_demo</code>；如需恢复初始状态，请依次执行 demo reset、schema、seed 和 verify。
    </div>

    <section class="operation-section operation-presets-section">
      <div class="operation-section-heading">
        <div>
          <h3>快速填充演示场景</h3>
          <p>以下按钮只填充申请表，不会直接提交。填充后仍可自由修改，再由用户确认提交。</p>
        </div>
        <span class="badge badge-neutral">只填表，不执行接口</span>
      </div>
      <div class="scenario-grid operation-preset-grid">
        <article
          v-for="scenario in scenarios"
          :key="scenario.key"
          :class="['scenario-card', { 'scenario-card-selected': selectedScenarioKey === scenario.key }]"
        >
          <div class="scenario-card-header">
            <span class="scenario-index">{{ scenario.code }}</span>
            <h4>{{ scenario.title }}</h4>
          </div>
          <p>{{ scenario.description }}</p>
          <button class="btn btn-outline btn-sm" type="button" :disabled="submitLoading" @click="fillScenario(scenario)">
            {{ scenario.buttonText }}
          </button>
        </article>
      </div>
    </section>

    <section class="card operation-section">
      <div class="card-header">
        <span>自由安装申请</span>
        <span class="muted">POST /api/v1/operations/install</span>
      </div>

      <div v-if="referenceLoading" class="state-card">正在加载真实部件与飞机数据...</div>
      <div v-else-if="referenceError" class="alert alert-error">
        基础数据加载失败：{{ formatError(referenceError) }}
      </div>

      <div class="operation-form-layout">
        <form class="form-grid operation-request-form" @submit.prevent="submitInstall">
          <div class="form-group form-span-2">
            <label for="install-component">部件</label>
            <select id="install-component" v-model="payload.component_no" required :disabled="referenceLoading" @change="handleComponentChange">
              <option value="">请选择部件</option>
              <option v-for="component in components" :key="component.component_no" :value="component.component_no">
                {{ componentOptionLabel(component) }}
              </option>
            </select>
            <span class="field-help">保留所有状态的部件，便于将不合规申请真实提交给数据库验证。</span>
          </div>

          <div class="form-group">
            <label for="install-aircraft">飞机</label>
            <select id="install-aircraft" v-model="payload.aircraft_no" required :disabled="referenceLoading" @change="handleAircraftChange">
              <option value="">请选择飞机</option>
              <option v-for="aircraft in aircraft" :key="aircraft.aircraft_no" :value="aircraft.aircraft_no">
                {{ aircraftOptionLabel(aircraft) }}
              </option>
            </select>
          </div>

          <div class="form-group">
            <label for="install-operator">负责人</label>
            <select id="install-operator" v-model="payload.operator_no" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">
                {{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}
              </option>
            </select>
          </div>

          <div class="form-group">
            <label for="position-option">已记录或常用位置</label>
            <select id="position-option" v-model="positionSelection" :disabled="!payload.aircraft_no || previewLoading" @change="applyPositionSelection">
              <option value="">请选择位置</option>
              <option v-for="position in positionOptions" :key="position.code" :value="position.code">
                {{ positionOptionLabel(position) }}
              </option>
              <option value="__custom__">自定义位置</option>
            </select>
          </div>

          <div class="form-group">
            <label for="install-position">安装位置代码</label>
            <input
              id="install-position"
              v-model.trim="payload.position_code"
              required
              placeholder="例如 HYD-PUMP-R"
              @input="syncPositionSelection"
            />
            <span class="field-help">当前没有独立 position 表，可从装配记录选择，也可输入自定义位置。</span>
          </div>

          <div class="form-group">
            <label for="install-time">安装时间</label>
            <input id="install-time" v-model="payload.installed_at" type="datetime-local" required />
          </div>

          <div class="form-group form-span-2">
            <label for="install-reason">安装原因</label>
            <textarea id="install-reason" v-model.trim="payload.install_reason" rows="3" required></textarea>
          </div>

          <div class="form-actions form-span-2">
            <button class="btn btn-primary" type="submit" :disabled="submitLoading || referenceLoading">
              {{ submitLoading ? '数据库事务处理中...' : '提交安装申请' }}
            </button>
            <span class="form-action-note">前端不会因风险提示禁用申请，最终结果以数据库事务为准。</span>
          </div>
        </form>

        <aside class="operation-status-panel operation-preview-panel">
          <div class="operation-preview-heading">
            <h3>安装前状态预览</h3>
            <span v-if="previewLoading" class="muted">刷新中...</span>
          </div>
          <div v-if="previewError" class="inline-error">预览读取失败：{{ formatError(previewError) }}</div>
          <template v-else>
            <div class="detail-row">
              <span class="detail-label">部件当前状态</span>
              <span class="detail-value">
                <span :class="`badge ${statusClass(selectedComponent?.current_status)}`">
                  {{ selectedComponent?.current_status || '-' }}<template v-if="selectedComponent?.current_status">（{{ formatStatus(selectedComponent.current_status) }}）</template>
                </span>
              </span>
            </div>
            <div class="detail-row"><span class="detail-label">部件型号</span><span class="detail-value">{{ selectedComponent?.model_name || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">部件当前飞机</span><span class="detail-value">{{ selectedComponent?.current_aircraft_no || '未安装' }}</span></div>
            <div class="detail-row"><span class="detail-label">部件当前位置</span><span class="detail-value">{{ selectedComponent?.current_position_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">目标飞机状态</span><span class="detail-value">{{ selectedAircraft?.service_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">目标位置占用</span><span class="detail-value">{{ targetOccupant ? '已占用' : payload.position_code ? '未占用' : '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">占用部件</span><span class="detail-value">{{ targetOccupant?.component_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">负责人</span><span class="detail-value">{{ selectedOperator ? `${selectedOperator.name} / ${selectedOperator.role}` : '-' }}</span></div>
          </template>

          <div :class="['operation-risk', `operation-risk-${riskAssessment.level}`]">
            <strong>{{ riskAssessment.title }}</strong>
            <p>{{ riskAssessment.message }}</p>
          </div>
          <p class="preview-disclaimer">以上是前端基于只读数据的风险提示，最终结果以后端数据库事务为准。</p>

        </aside>
      </div>

      <div v-if="result" :class="['operation-result', resultClass(result)]">
        <div class="operation-result-title">
          <strong>{{ result.success ? '安装成功' : '数据库已拒绝本次安装' }}</strong>
          <span>{{ result.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span>
        </div>
        <div class="operation-result-grid">
          <span>HTTP {{ result.status || '-' }}</span>
          <code>{{ result.error_code || 'SUCCESS' }}</code>
          <span>{{ formatDateTime(result.occurred_at) }}</span>
        </div>
        <p v-if="result.businessConflict" class="operation-result-explanation">数据库业务规则已正确拦截该安装申请。</p>
        <p>{{ result.message }}</p>

        <div class="operation-result-summary">
          <div><span>部件</span><strong>{{ result.request.component_no }}</strong></div>
          <div><span>目标飞机 / 位置</span><strong>{{ result.request.aircraft_no }} / {{ result.request.position_code }}</strong></div>
          <div><span>负责人</span><strong>{{ result.request.operator_no }}</strong></div>
          <div><span>安装时间</span><strong>{{ formatDateTime(result.request.installed_at) }}</strong></div>
          <div v-if="result.data?.installation_id"><span>installation_id</span><strong>{{ result.data.installation_id }}</strong></div>
        </div>

        <div v-if="!result.success && result.sideEffectFree !== null" class="operation-side-effect-proof">
          <strong>{{ result.sideEffectFree ? '失败后状态复核通过' : '失败后状态需要人工复核' }}</strong>
          <span>{{ result.sideEffectFree ? '部件状态与目标位置占用均未改变。' : '只读复核结果与提交前不同，请查看证据。' }}</span>
        </div>
        <div v-if="result.success" class="alert alert-warning operation-reset-alert">
          demo 库已被真实改变。如需恢复本次安装前的演示状态，必须执行完整 reset、schema、seed、verify。
        </div>

        <details v-if="result.before || result.after">
          <summary>查看提交前后状态证据</summary>
          <div class="evidence-grid">
            <div><strong>提交前</strong><pre>{{ toJson(result.before) }}</pre></div>
            <div><strong>提交后</strong><pre>{{ toJson(result.after) }}</pre></div>
          </div>
        </details>
        <details v-if="result.details">
          <summary>查看后端错误详情</summary>
          <pre>{{ toJson(result.details) }}</pre>
        </details>
      </div>
    </section>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { getAircraftAssembly, listAircraft } from '../api/modules/aircraft'
import { getComponent, listComponents } from '../api/modules/components'
import { installComponent } from '../api/modules/operations'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { formatDateTime, formatError, formatStatus, statusClass } from '../utils/format'

const commonPositions = [
  'HYD-PUMP-L',
  'HYD-PUMP-R',
  'AVN-RACK-01',
  'LDG-NOSE-ACT',
  'WING-L-FLAP',
  'FUEL-METER-01',
  'FUEL-AUX-02',
]

// The backend currently has no operator-list endpoint. These active candidates mirror demo seed data.
const operators = [
  { operator_no: 'OP-DEMO-001', name: '张明远', role: '维修主管' },
  { operator_no: 'OP-DEMO-002', name: '李清航', role: '航线维修工程师' },
  { operator_no: 'OP-DEMO-003', name: '王若辰', role: '质量检查员' },
  { operator_no: 'OP-DEMO-004', name: '陈启航', role: '航材库房管理员' },
  { operator_no: 'OP-DEMO-005', name: '赵安宁', role: '适航审核员' },
  { operator_no: 'OP-DEMO-006', name: '周景行', role: '维修数据审计员' },
]

const scenarios = [
  {
    key: 'legal', code: '1', title: '合法安装空闲部件', buttonText: '填充合法安装样例',
    description: '空闲液压泵安装至 DEMO-AC-02 的右侧液压泵位。',
    payload: {
      component_no: 'DEMO-C-HYD-002', aircraft_no: 'DEMO-AC-02', position_code: 'HYD-PUMP-R',
      installed_at: '2026-07-25T09:00', operator_no: 'OP-DEMO-002',
      install_reason: '演示合法安装：质量放行后的液压泵组件安装至 DEMO-AC-02 右侧液压泵位。',
    },
  },
  {
    key: 'duplicate', code: '2', title: '重复安装已装机部件', buttonText: '填充重复安装样例',
    description: '尝试把已在役部件再次安装至另一架飞机。',
    payload: {
      component_no: 'DEMO-C-HYD-001', aircraft_no: 'DEMO-AC-02', position_code: 'HYD-PUMP-R',
      installed_at: '2026-07-25T09:30', operator_no: 'OP-DEMO-002',
      install_reason: '演示非法操作：尝试重复安装已在役部件。',
    },
  },
  {
    key: 'occupied', code: '3', title: '安装到已占用位置', buttonText: '填充位置占用样例',
    description: '尝试把可用部件安装到已有部件占用的位置。',
    payload: {
      component_no: 'DEMO-C-CTRL-002', aircraft_no: 'DEMO-AC-01', position_code: 'HYD-PUMP-L',
      installed_at: '2026-07-25T09:40', operator_no: 'OP-DEMO-002',
      install_reason: '演示非法操作：尝试安装到已占用位置。',
    },
  },
  {
    key: 'retired', code: '4', title: '安装已退役部件', buttonText: '填充退役部件样例',
    description: '尝试让终态部件重新进入安装流程。',
    payload: {
      component_no: 'DEMO-C-FUEL-001', aircraft_no: 'DEMO-AC-02', position_code: 'FUEL-AUX-02',
      installed_at: '2026-07-25T09:50', operator_no: 'OP-DEMO-002',
      install_reason: '演示非法操作：尝试安装已退役燃油调节阀。',
    },
  },
]

const payload = reactive({ ...scenarios[0].payload })
const components = ref([])
const aircraft = ref([])
const selectedComponent = ref(null)
const assemblyData = ref(null)
const positionSelection = ref(payload.position_code)
const selectedScenarioKey = ref('legal')
const referenceLoading = ref(true)
const referenceError = ref(null)
const previewLoading = ref(false)
const previewError = ref(null)
const submitLoading = ref(false)
const result = ref(null)
let previewRequestId = 0

const selectedAircraft = computed(() => assemblyData.value?.aircraft
  || aircraft.value.find((item) => item.aircraft_no === payload.aircraft_no)
  || null)
const assemblyRows = computed(() => assemblyData.value?.assembly || [])
const selectedOperator = computed(() => operators.find((item) => item.operator_no === payload.operator_no) || null)
const targetOccupant = computed(() => assemblyRows.value.find((item) => item.position_code === payload.position_code) || null)
const positionOptions = computed(() => {
  const options = new Map(commonPositions.map((code) => [code, { code, occupant: null, source: '常用位置' }]))
  assemblyRows.value.forEach((row) => {
    options.set(row.position_code, { code: row.position_code, occupant: row.component_no, source: '当前装配' })
  })
  return [...options.values()]
})

const riskAssessment = computed(() => {
  if (previewLoading.value) return { level: 'neutral', title: '正在计算风险', message: '正在读取数据库中的当前状态。' }
  if (!selectedComponent.value || !selectedAircraft.value || !payload.position_code) {
    return { level: 'neutral', title: '信息尚未完整', message: '请选择部件、飞机和安装位置后查看预计风险。' }
  }
  const risks = []
  if (selectedComponent.value.current_status !== 'available') {
    risks.push(`当前部件为 ${selectedComponent.value.current_status}，数据库预计会拒绝非 available 部件的安装`)
  }
  if (selectedAircraft.value.service_status === 'retired') {
    risks.push('目标飞机已 retired，数据库预计会拒绝安装')
  }
  if (targetOccupant.value) {
    risks.push(`目标位置 ${payload.position_code} 当前由 ${targetOccupant.value.component_no} 占用，数据库预计会拒绝覆盖安装`)
  }
  if (risks.length) return { level: 'danger', title: '预计存在数据库冲突', message: `${risks.join('；')}。` }
  return {
    level: 'success',
    title: '当前未发现明显冲突',
    message: `部件为 available，目标位置 ${payload.position_code} 未占用，本次申请预计可以提交。`,
  }
})

onMounted(loadReferenceData)

async function loadReferenceData() {
  referenceLoading.value = true
  referenceError.value = null
  try {
    const [componentResult, aircraftResult] = await Promise.all([
      listComponents({ page: 1, page_size: 100 }),
      listAircraft({ page: 1, page_size: 100 }),
    ])
    components.value = componentResult.data || []
    aircraft.value = aircraftResult.data || []
    await refreshPreview()
  } catch (error) {
    referenceError.value = error
  } finally {
    referenceLoading.value = false
  }
}

async function refreshPreview() {
  const requestId = ++previewRequestId
  previewLoading.value = true
  previewError.value = null
  try {
    const [componentResult, assemblyResult] = await Promise.all([
      payload.component_no ? getComponent(payload.component_no) : Promise.resolve({ data: null }),
      payload.aircraft_no ? getAircraftAssembly(payload.aircraft_no) : Promise.resolve({ data: null }),
    ])
    if (requestId !== previewRequestId) return
    selectedComponent.value = componentResult.data
    assemblyData.value = assemblyResult.data
    const index = components.value.findIndex((item) => item.component_no === selectedComponent.value?.component_no)
    if (index >= 0) components.value[index] = { ...components.value[index], ...selectedComponent.value }
    syncPositionSelection()
  } catch (error) {
    if (requestId === previewRequestId) previewError.value = error
  } finally {
    if (requestId === previewRequestId) previewLoading.value = false
  }
}

function handleComponentChange() {
  selectedScenarioKey.value = ''
  result.value = null
  refreshPreview()
}

function handleAircraftChange() {
  selectedScenarioKey.value = ''
  result.value = null
  refreshPreview()
}

function applyPositionSelection() {
  if (positionSelection.value !== '__custom__') payload.position_code = positionSelection.value
  else if (positionOptions.value.some((item) => item.code === payload.position_code)) payload.position_code = ''
  selectedScenarioKey.value = ''
  result.value = null
}

function syncPositionSelection() {
  positionSelection.value = positionOptions.value.some((item) => item.code === payload.position_code)
    ? payload.position_code
    : '__custom__'
  selectedScenarioKey.value = ''
}

async function fillScenario(scenario) {
  Object.assign(payload, scenario.payload)
  selectedScenarioKey.value = scenario.key
  positionSelection.value = scenario.payload.position_code
  result.value = null
  await refreshPreview()
  selectedScenarioKey.value = scenario.key
}

async function submitInstall() {
  submitLoading.value = true
  result.value = null
  const request = { ...payload }
  const before = captureEvidence()
  let outcome
  try {
    const response = await installComponent(request)
    outcome = {
      success: true,
      status: 200,
      error_code: null,
      message: response.message || '安装事务执行成功',
      data: response.data,
      details: null,
    }
  } catch (error) {
    outcome = {
      success: false,
      status: error.status || 0,
      error_code: error.error_code || error.code || 'REQUEST_FAILED',
      message: error.message || '安装申请被拒绝',
      data: null,
      details: error.details || error.detail || null,
    }
  }

  await refreshPreview()
  const after = captureEvidence()
  result.value = {
    ...outcome,
    request,
    before,
    after,
    occurred_at: new Date().toISOString(),
    businessConflict: outcome.status === 409 && outcome.error_code === 'DATABASE_BUSINESS_CONFLICT',
    sideEffectFree: outcome.success ? null : evidenceEqual(before, after),
  }
  submitLoading.value = false
}

function captureEvidence() {
  return {
    component: selectedComponent.value ? {
      component_no: selectedComponent.value.component_no,
      current_status: selectedComponent.value.current_status,
      current_aircraft_no: selectedComponent.value.current_aircraft_no || null,
      current_position_code: selectedComponent.value.current_position_code || null,
    } : null,
    target_position: targetOccupant.value ? {
      position_code: targetOccupant.value.position_code,
      component_no: targetOccupant.value.component_no,
    } : null,
  }
}

function evidenceEqual(before, after) {
  return JSON.stringify(before) === JSON.stringify(after)
}

function componentOptionLabel(component) {
  const location = component.current_aircraft_no
    ? `${component.current_aircraft_no} / ${component.current_position_code || '-'}`
    : component.current_status === 'installed' ? '位置请选中后查看'
      : component.current_status === 'retired' ? '已退役' : '未安装'
  return `${component.component_no}｜${component.model_name}｜${component.current_status}｜${location}`
}

function aircraftOptionLabel(item) {
  return `${item.aircraft_no}｜${item.aircraft_model}｜${item.service_status}`
}

function positionOptionLabel(position) {
  return position.occupant
    ? `${position.code}｜当前被 ${position.occupant} 占用`
    : `${position.code}｜${position.source}`
}

function resultClass(value) {
  if (value.success) return 'operation-result-success'
  if (value.businessConflict) return 'operation-result-conflict'
  return 'operation-result-error'
}

function toJson(value) {
  return JSON.stringify(value, null, 2)
}
</script>
