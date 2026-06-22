<template>
  <div>
    <div class="page-header">
      <h2>部件台账</h2>
      <p>录入航空部件并查询实例台账，支持按编号、型号、状态和批次筛选。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <section class="card inbound-card">
      <div class="card-header">
        <span>新部件入库</span>
        <span class="muted">POST /api/v1/components</span>
      </div>

      <div class="inbound-warning">
        <strong>真实写入提示</strong>
        本区域调用真实后端接口并写入 demo 数据库。部件编号唯一性、型号有效性和字段约束最终由后端与数据库判断。
      </div>

      <div class="inbound-presets">
        <div>
          <h3>快速填充样例</h3>
          <p>样例只填表，不会自动提交；填充后仍可修改任意字段。</p>
        </div>
        <div class="inbound-preset-actions">
          <button class="btn btn-outline btn-sm" type="button" :disabled="submitLoading" @click="fillSample(legalSample)">
            填充合法入库样例
          </button>
          <button class="btn btn-outline btn-sm" type="button" :disabled="submitLoading" @click="fillSample(duplicateSample)">
            填充重复编号样例
          </button>
        </div>
      </div>

      <div class="inbound-layout">
        <form class="form-grid inbound-form" @submit.prevent="submitInbound">
          <div class="form-group form-span-2">
            <label for="inbound-component-no">部件编号 component_no</label>
            <div class="inbound-code-row">
              <input
                id="inbound-component-no"
                v-model.trim="inbound.component_no"
                required
                maxlength="64"
                placeholder="请输入唯一部件编号"
                @input="markExistenceUnknown"
                @blur="checkComponentNo"
              />
              <button class="btn btn-outline btn-sm" type="button" :disabled="existenceStatus === 'checking' || !inbound.component_no" @click="checkComponentNo">
                {{ existenceStatus === 'checking' ? '检查中...' : '检查编号' }}
              </button>
            </div>
            <span class="field-help">部件编号必须唯一。前端只提示风险，最终以后端数据库唯一约束为准。</span>
          </div>

          <div class="form-group form-span-2">
            <label for="inbound-model">部件型号 model_code</label>
            <select id="inbound-model" v-model="inbound.model_code" required>
              <option value="">请选择型号</option>
              <option v-for="model in modelOptions" :key="model.code" :value="model.code">
                {{ model.code }}｜{{ model.name }}
              </option>
            </select>
            <span class="field-help">当前后端未提供型号列表接口，此处使用 demo seed 中的型号候选；实际合法性仍以后端数据库为准。</span>
          </div>

          <div class="form-group">
            <label for="inbound-batch">批次号 batch_no</label>
            <input id="inbound-batch" v-model.trim="inbound.batch_no" required maxlength="64" placeholder="请输入批次号" />
          </div>

          <div class="form-group">
            <label for="inbound-status">初始状态 current_status</label>
            <select id="inbound-status" v-model="inbound.current_status" required>
              <option value="available">available（可用，推荐）</option>
              <option value="maintenance_pending">maintenance_pending（待维修）</option>
              <option value="under_maintenance">under_maintenance（维修中）</option>
              <option value="retired">retired（已退役）</option>
            </select>
            <span class="field-help">新部件通常应为 available；其他状态会提交给后端，由入库规则决定是否接受。</span>
          </div>

          <div class="form-group">
            <label for="manufacture-date">生产日期 manufacture_date</label>
            <input id="manufacture-date" v-model="inbound.manufacture_date" type="date" />
          </div>

          <div class="form-group">
            <label for="inbound-at">入库时间 inbound_at</label>
            <input id="inbound-at" v-model="inbound.inbound_at" type="datetime-local" required />
          </div>

          <div class="form-actions form-span-2">
            <button class="btn btn-primary" type="submit" :disabled="submitLoading">
              {{ submitLoading ? '正在提交入库...' : '提交入库' }}
            </button>
            <span class="form-action-note">即使编号已存在，仍允许提交，以演示数据库重复键拦截。</span>
          </div>
        </form>

        <aside class="inbound-preview">
          <div class="operation-preview-heading">
            <h3>入库前状态预览</h3>
            <span v-if="existenceStatus === 'checking'" class="muted">检查中...</span>
          </div>
          <div class="detail-row"><span class="detail-label">部件编号</span><span class="detail-value">{{ inbound.component_no || '-' }}</span></div>
          <div class="detail-row">
            <span class="detail-label">编号是否存在</span>
            <span class="detail-value">{{ existenceText }}</span>
          </div>
          <div class="detail-row"><span class="detail-label">选择型号</span><span class="detail-value">{{ selectedModel?.name || '-' }}</span></div>
          <div class="detail-row"><span class="detail-label">批次号</span><span class="detail-value">{{ inbound.batch_no || '-' }}</span></div>
          <div class="detail-row"><span class="detail-label">生产日期</span><span class="detail-value">{{ inbound.manufacture_date || '-' }}</span></div>
          <div class="detail-row"><span class="detail-label">入库时间</span><span class="detail-value">{{ formatDateTime(inbound.inbound_at) }}</span></div>
          <div class="detail-row">
            <span class="detail-label">初始状态</span>
            <span class="detail-value"><span :class="`badge ${statusClass(inbound.current_status)}`">{{ inbound.current_status }}</span></span>
          </div>

          <div :class="['operation-risk', `operation-risk-${inboundRisk.level}`]">
            <strong>{{ inboundRisk.title }}</strong>
            <p>{{ inboundRisk.message }}</p>
          </div>
          <p class="preview-disclaimer">以上为前端基于只读数据的风险提示，最终结果以后端数据库约束为准。</p>
          <div v-if="existenceError" class="inline-error">编号检查失败：{{ formatError(existenceError) }}</div>
        </aside>
      </div>

      <div v-if="inboundResult" :class="['operation-result', inboundResultClass]">
        <div class="operation-result-title">
          <strong>{{ inboundResult.success ? '部件入库成功' : '数据库已拒绝本次入库' }}</strong>
          <span>{{ inboundResult.success ? '数据库写入：已提交' : '数据库写入：未覆盖旧数据' }}</span>
        </div>
        <div class="operation-result-grid">
          <span>HTTP {{ inboundResult.status || '-' }}</span>
          <code>{{ inboundResult.error_code || 'SUCCESS' }}</code>
          <span>{{ formatDateTime(inboundResult.occurred_at) }}</span>
        </div>
        <p v-if="inboundResult.duplicateConflict" class="operation-result-explanation">数据库唯一约束已正确拒绝重复部件编号。</p>
        <p>{{ inboundResult.message }}</p>

        <div class="operation-result-summary">
          <div><span>部件编号</span><strong>{{ inboundResult.request.component_no }}</strong></div>
          <div><span>型号</span><strong>{{ inboundResult.request.model_code }}</strong></div>
          <div><span>批次号</span><strong>{{ inboundResult.request.batch_no }}</strong></div>
          <div><span>状态</span><strong>{{ inboundResult.after?.current_status || inboundResult.request.current_status }}</strong></div>
        </div>

        <div v-if="inboundResult.success && inboundResult.after" class="operation-side-effect-proof">
          <strong>入库后查询成功</strong>
          <span>新部件已能通过详情接口读取，部件列表也已从后端重新加载。</span>
        </div>
        <div v-if="!inboundResult.success && inboundResult.notOverwritten !== null" class="operation-side-effect-proof">
          <strong>{{ inboundResult.notOverwritten ? '原部件未被覆盖' : '原部件状态需要人工复核' }}</strong>
          <span>{{ inboundResult.notOverwritten ? '失败前后的原部件字段保持一致。' : '前后证据不一致，请检查数据库状态。' }}</span>
        </div>
        <div v-if="inboundResult.success" class="alert alert-warning operation-reset-alert">
          demo 库已新增部件。如需恢复初始演示状态，请执行完整 reset、schema、seed、verify。
        </div>

        <details v-if="inboundResult.before || inboundResult.after">
          <summary>查看提交前后状态证据</summary>
          <div class="evidence-grid">
            <div><strong>提交前</strong><pre>{{ toJson(inboundResult.before) }}</pre></div>
            <div><strong>提交后</strong><pre>{{ toJson(inboundResult.after) }}</pre></div>
          </div>
        </details>
        <details v-if="inboundResult.details">
          <summary>查看后端错误详情</summary>
          <pre>{{ toJson(inboundResult.details) }}</pre>
        </details>
      </div>
    </section>

    <section class="card">
      <div class="card-header">
        部件列表
        <span class="muted">共 {{ meta.total || 0 }} 条</span>
      </div>

      <div class="toolbar">
        <input v-model="filters.component_no" list="component-filter-options" placeholder="输入或选择部件编号" @keyup.enter="loadComponents(1)" />
        <datalist id="component-filter-options">
          <option v-for="value in filterComponentOptions" :key="value" :value="value"></option>
        </datalist>
        <input v-model="filters.model_code" list="model-filter-options" placeholder="输入或选择型号" @keyup.enter="loadComponents(1)" />
        <datalist id="model-filter-options">
          <option v-for="model in filterModelOptions" :key="model.code" :value="model.code">{{ model.code }}｜{{ model.name }}</option>
        </datalist>
        <input v-model="filters.batch_no" list="batch-filter-options" placeholder="输入或选择批次" @keyup.enter="loadComponents(1)" />
        <datalist id="batch-filter-options">
          <option v-for="value in filterBatchOptions" :key="value" :value="value"></option>
        </datalist>
        <select v-model="filters.current_status" @change="loadComponents(1)">
          <option value="">全部状态</option>
          <option value="available">可用</option>
          <option value="installed">已安装</option>
          <option value="maintenance_pending">待维修</option>
          <option value="under_maintenance">维修中</option>
          <option value="retired">已退役</option>
        </select>
        <button class="btn btn-primary" @click="loadComponents(1)">查询</button>
        <button class="btn btn-outline" @click="resetFilters">清空</button>
        <span v-if="componentOptionsTruncated" class="muted">候选仅显示前 500 项，仍可手动输入筛选。</span>
      </div>

      <div v-if="loading" class="state-card">正在加载真实数据库数据...</div>
      <div v-else-if="error" class="alert alert-error">
        后端接口连接失败，请确认 FastAPI 已启动。{{ formatError(error) }}
      </div>
      <div v-else-if="rows.length === 0" class="empty-state">暂无数据</div>
      <div v-else class="table-wrap">
        <table>
          <thead>
            <tr>
              <th>部件编号</th><th>型号</th><th>类别</th><th>批次</th><th>制造日期</th>
              <th>入库时间</th><th>状态</th><th>当前飞机</th><th>当前位置</th><th>退役</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="component in rows" :key="component.component_no">
              <td><router-link :to="{ path: '/lifecycle', query: { component_no: component.component_no } }"><strong>{{ component.component_no }}</strong></router-link></td>
              <td>{{ component.model_code }}<br><span class="muted">{{ component.model_name }}</span></td>
              <td>{{ component.category }}</td>
              <td>{{ component.batch_no }}</td>
              <td>{{ component.manufacture_date || '-' }}</td>
              <td>{{ formatDateTime(component.inbound_at) }}</td>
              <td><span :class="`badge ${statusClass(component.current_status)}`">{{ formatStatus(component.current_status) }}</span></td>
              <td>{{ component.current_aircraft_no || '-' }}</td>
              <td>{{ component.current_position_code || '-' }}</td>
              <td>{{ component.is_retired ? '是' : '否' }}</td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="pagination-bar">
        <button class="btn btn-outline btn-sm" :disabled="page <= 1 || loading" @click="loadComponents(page - 1)">上一页</button>
        <span>第 {{ page }} 页 / 共 {{ totalPages }} 页，每页 {{ pageSize }} 条</span>
        <button class="btn btn-outline btn-sm" :disabled="page >= totalPages || loading" @click="loadComponents(page + 1)">下一页</button>
      </div>

      <div class="data-note">
        当前装配不是通过覆盖部件记录得到的，而是来自 <code>installation_record</code> 中 <code>removed_at</code> 为空的有效安装区间；历史安装记录会保留。
      </div>
    </section>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { createComponent, getComponent, listComponents, loadComponentOptions } from '../api/modules/components'
import { formatDateTime, formatError, formatStatus, statusClass } from '../utils/format'

const modelOptions = [
  { code: 'DEMO-MODEL-HYD-PUMP', name: '液压泵组件' },
  { code: 'DEMO-MODEL-AVN-SENSOR', name: '航电传感器模块' },
  { code: 'DEMO-MODEL-LDG-ACT', name: '起落架作动筒' },
  { code: 'DEMO-MODEL-CTRL-SURF', name: '襟翼控制面组件' },
  { code: 'DEMO-MODEL-FUEL-VALVE', name: '燃油调节阀' },
]

const legalSample = {
  component_no: 'DEMO-C-HYD-NEW-001',
  model_code: 'DEMO-MODEL-HYD-PUMP',
  batch_no: 'BATCH-DEMO-2026-NEW',
  manufacture_date: '2026-07-20',
  inbound_at: '2026-07-24T09:00',
  current_status: 'available',
}

const duplicateSample = {
  component_no: 'DEMO-C-HYD-001',
  model_code: 'DEMO-MODEL-HYD-PUMP',
  batch_no: 'BATCH-DEMO-DUP',
  manufacture_date: '2026-07-20',
  inbound_at: '2026-07-24T09:30',
  current_status: 'available',
}

const inbound = reactive({
  component_no: '', model_code: '', batch_no: '', manufacture_date: '',
  inbound_at: '2026-07-24T09:00', current_status: 'available',
})
const rows = ref([])
const componentOptionRows = ref([])
const componentOptionsTruncated = ref(false)
const meta = ref({ page: 1, page_size: 20, total: 0 })
const loading = ref(false)
const error = ref(null)
const submitLoading = ref(false)
const inboundResult = ref(null)
const existenceStatus = ref('unknown')
const existingComponent = ref(null)
const existenceError = ref(null)
const pageSize = 20
const filters = reactive({ component_no: '', model_code: '', current_status: '', batch_no: '' })

const page = computed(() => meta.value.page || 1)
const totalPages = computed(() => Math.max(1, Math.ceil((meta.value.total || 0) / pageSize)))
const selectedModel = computed(() => modelOptions.find((model) => model.code === inbound.model_code) || null)
const filterComponentOptions = computed(() => uniqueSorted(componentOptionRows.value.map((row) => row.component_no)))
const filterBatchOptions = computed(() => uniqueSorted(componentOptionRows.value.map((row) => row.batch_no)))
const filterModelOptions = computed(() => {
  const options = new Map()
  for (const row of componentOptionRows.value) {
    if (row.model_code) options.set(row.model_code, { code: row.model_code, name: row.model_name || '-' })
  }
  return [...options.values()].sort((left, right) => left.code.localeCompare(right.code))
})
const existenceText = computed(() => ({
  checking: '正在检查', exists: '已存在', available: '未发现重复', error: '检查失败', unknown: '尚未检查',
}[existenceStatus.value]))
const inboundRisk = computed(() => {
  if (!inbound.component_no) return { level: 'neutral', title: '等待填写部件编号', message: '填写编号后可检查数据库中是否已存在。' }
  if (existenceStatus.value === 'exists') return { level: 'danger', title: '预计发生重复编号冲突', message: '当前部件编号已存在，数据库预计会拒绝重复入库。' }
  if (inbound.current_status !== 'available') return { level: 'danger', title: '初始状态存在风险', message: `新部件选择了 ${inbound.current_status}，后端入库规则预计会拒绝。` }
  if (existenceStatus.value === 'available') return { level: 'success', title: '当前未发现明显冲突', message: '当前部件编号未发现重复，本次入库预计可以提交。' }
  return { level: 'neutral', title: '编号尚待核验', message: '请离开编号输入框或点击“检查编号”。' }
})
const inboundResultClass = computed(() => {
  if (inboundResult.value?.success) return 'operation-result-success'
  if (inboundResult.value?.duplicateConflict) return 'operation-result-conflict'
  return 'operation-result-error'
})

onMounted(() => Promise.all([loadComponents(1), loadFilterOptions()]))

async function loadFilterOptions() {
  try {
    const result = await loadComponentOptions()
    componentOptionRows.value = result.options
    componentOptionsTruncated.value = result.truncated
  } catch {
    componentOptionRows.value = rows.value
    componentOptionsTruncated.value = false
  }
}

async function loadComponents(nextPage = 1) {
  loading.value = true
  error.value = null
  try {
    const response = await listComponents({
      page: nextPage, page_size: pageSize,
      component_no: filters.component_no.trim(), model_code: filters.model_code.trim(),
      current_status: filters.current_status, batch_no: filters.batch_no.trim(),
    })
    rows.value = response.data || []
    if (componentOptionRows.value.length === 0) componentOptionRows.value = rows.value
    meta.value = response.meta || { page: nextPage, page_size: pageSize, total: rows.value.length }
  } catch (err) {
    error.value = err
    rows.value = []
    meta.value = { page: nextPage, page_size: pageSize, total: 0 }
  } finally {
    loading.value = false
  }
}

function uniqueSorted(values) {
  return [...new Set(values.filter(Boolean))].sort((left, right) => left.localeCompare(right))
}

function resetFilters() {
  Object.assign(filters, { component_no: '', model_code: '', current_status: '', batch_no: '' })
  loadComponents(1)
}

function markExistenceUnknown() {
  existenceStatus.value = 'unknown'
  existingComponent.value = null
  existenceError.value = null
  inboundResult.value = null
}

async function fetchComponentEvidence(componentNo) {
  if (!componentNo) return { exists: false, data: null, error: null }
  try {
    const response = await getComponent(componentNo)
    return { exists: true, data: response.data, error: null }
  } catch (err) {
    if (err.status === 404 || err.error_code === 'COMPONENT_NOT_FOUND') return { exists: false, data: null, error: null }
    return { exists: false, data: null, error: err }
  }
}

async function checkComponentNo() {
  if (!inbound.component_no) {
    existenceStatus.value = 'unknown'
    return
  }
  const checkedNo = inbound.component_no
  existenceStatus.value = 'checking'
  existenceError.value = null
  const evidence = await fetchComponentEvidence(checkedNo)
  if (checkedNo !== inbound.component_no) return
  existingComponent.value = evidence.data
  existenceError.value = evidence.error
  existenceStatus.value = evidence.error ? 'error' : evidence.exists ? 'exists' : 'available'
}

async function fillSample(sample) {
  Object.assign(inbound, sample)
  inboundResult.value = null
  existenceStatus.value = 'unknown'
  existingComponent.value = null
  await checkComponentNo()
}

async function submitInbound() {
  submitLoading.value = true
  inboundResult.value = null
  const request = {
    component_no: inbound.component_no.trim(), model_code: inbound.model_code,
    batch_no: inbound.batch_no.trim(), manufacture_date: inbound.manufacture_date || null,
    inbound_at: inbound.inbound_at, current_status: inbound.current_status,
  }
  const beforeEvidence = await fetchComponentEvidence(request.component_no)
  let outcome
  try {
    const response = await createComponent(request)
    outcome = { success: true, status: 200, error_code: null, message: response.message, data: response.data, details: null }
  } catch (err) {
    outcome = {
      success: false, status: err.status || 0, error_code: err.error_code || 'REQUEST_FAILED',
      message: err.message || '部件入库失败', data: null, details: err.details || null,
    }
  }
  const afterEvidence = await fetchComponentEvidence(request.component_no)
  const duplicateConflict = !outcome.success
    && outcome.status === 409
    && outcome.error_code === 'DATABASE_BUSINESS_CONFLICT'
    && beforeEvidence.exists
  inboundResult.value = {
    ...outcome, request, before: beforeEvidence.data, after: afterEvidence.data,
    duplicateConflict, occurred_at: new Date().toISOString(),
    notOverwritten: duplicateConflict && beforeEvidence.data && afterEvidence.data
      ? evidenceEqual(beforeEvidence.data, afterEvidence.data) : null,
  }
  existingComponent.value = afterEvidence.data
  existenceStatus.value = afterEvidence.error ? 'error' : afterEvidence.exists ? 'exists' : 'available'
  existenceError.value = afterEvidence.error
  await loadComponents(1)
  submitLoading.value = false
}

function evidenceEqual(before, after) {
  const fields = ['component_no', 'model_code', 'batch_no', 'manufacture_date', 'inbound_at', 'current_status']
  return fields.every((field) => String(before?.[field] ?? '') === String(after?.[field] ?? ''))
}

function toJson(value) {
  return JSON.stringify(value, null, 2)
}
</script>
