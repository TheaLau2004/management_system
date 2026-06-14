<template>
  <div>
    <div class="page-header">
      <h2>部件台账</h2>
      <p>管理所有航空部件实例 · 入库登记 · 状态跟踪</p>
    </div>

    <!-- 入库表单 -->
    <div class="card">
      <div class="card-header">➕ 新部件入库</div>
      <div class="form-grid">
        <div class="form-group">
          <label>部件编码 *</label>
          <input v-model="form.component_code" placeholder="如 CMP-ENG-004" />
        </div>
        <div class="form-group">
          <label>部件型号 *</label>
          <select v-model="form.model_id">
            <option value="">-- 请选择 --</option>
            <option v-for="m in refs.models" :key="m.model_id" :value="m.model_id">{{ m.model_code }} - {{ m.model_name }}</option>
          </select>
        </div>
        <div class="form-group">
          <label>批次号 *</label>
          <input v-model="form.batch_no" placeholder="如 B-26A" />
        </div>
        <div class="form-group">
          <label>序列号 *</label>
          <input v-model="form.serial_no" placeholder="如 SN-010" />
        </div>
        <div class="form-group">
          <label>生产日期 *</label>
          <input v-model="form.manufacture_date" type="date" />
        </div>
        <div class="form-group">
          <label>备注</label>
          <input v-model="form.notes" placeholder="选填" />
        </div>
      </div>
      <div class="form-actions">
        <button class="btn btn-primary" @click="handleCreate">确认入库</button>
      </div>
      <div v-if="msg" class="alert alert-success" style="margin-top:14px;margin-bottom:0;">{{ msg }}</div>
      <div v-if="error" class="alert alert-error" style="margin-top:14px;margin-bottom:0;">{{ error }}</div>
    </div>

    <!-- 搜索 + 列表 -->
    <div class="card">
      <div class="card-header">📋 部件列表 <span style="font-weight:400;color:var(--gray-400);font-size:12px;">共 {{ rows.length }} 条</span></div>
      <div class="toolbar">
        <input v-model="search" placeholder="搜索部件编码 / 型号..." @input="loadData" />
        <select v-model="statusFilter" @change="loadData">
          <option value="">全部状态</option>
          <option value="available">可用</option>
          <option value="installed">已安装</option>
          <option value="maintenance">维修中</option>
          <option value="repaired">已修复</option>
          <option value="damaged">已损坏</option>
          <option value="retired">已退役</option>
        </select>
      </div>
      <div class="table-wrap">
        <table>
          <thead>
            <tr>
              <th>部件编码</th>
              <th>型号</th>
              <th>类别</th>
              <th>批次号</th>
              <th>生产日期</th>
              <th>状态</th>
              <th>运行时长(h)</th>
              <th>当前飞机</th>
              <th>安装位置</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="c in rows" :key="c.component_id">
              <td><strong>{{ c.component_code }}</strong></td>
              <td>{{ c.model_code }}</td>
              <td>{{ c.category_name }}</td>
              <td>{{ c.batch_no }}</td>
              <td>{{ c.manufacture_date }}</td>
              <td><span :class="'badge badge-' + c.current_status">{{ statusMap[c.current_status] || c.current_status }}</span></td>
              <td>{{ c.total_runtime_hours }}</td>
              <td>{{ c.aircraft_code || '-' }}</td>
              <td>{{ c.position_code || '-' }}</td>
            </tr>
            <tr v-if="rows.length === 0">
              <td colspan="9" style="text-align:center;color:var(--gray-400);padding:40px;">暂无数据</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { fetchComponents, fetchReferenceData, performAction, statusMap } from '../api/mock.js'

const rows = ref([])
const refs = ref({ models: [] })
const search = ref('')
const statusFilter = ref('')
const msg = ref('')
const error = ref('')
const form = ref({ component_code: '', model_id: '', batch_no: '', serial_no: '', manufacture_date: '', notes: '' })

onMounted(async () => {
  const [data, r] = await Promise.all([fetchComponents(), fetchReferenceData()])
  rows.value = data
  refs.value = r
})

async function loadData() {
  rows.value = await fetchComponents(search.value, statusFilter.value)
}

async function handleCreate() {
  msg.value = ''; error.value = ''
  const f = form.value
  if (!f.component_code || !f.model_id || !f.batch_no || !f.serial_no || !f.manufacture_date) {
    error.value = '请填写所有必填项'
    return
  }
  const result = await performAction('部件入库', f)
  if (result.success) {
    msg.value = result.msg
    form.value = { component_code: '', model_id: '', batch_no: '', serial_no: '', manufacture_date: '', notes: '' }
    await loadData()
  } else {
    error.value = result.error
  }
}
</script>
