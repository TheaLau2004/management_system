<template>
  <div>
    <div class="page-header">
      <h2>部件退役</h2>
      <p>对达到寿命 / 不可修复的部件执行退役 · 退役后不可再次安装</p>
    </div>

    <div v-if="msg" class="alert alert-success">{{ msg }}</div>
    <div v-if="errorMsg" class="alert alert-error">{{ errorMsg }}</div>

    <!-- 退役表单 -->
    <div class="card">
      <div class="card-header">🗄️ 执行退役</div>
      <div class="form-grid">
        <div class="form-group"><label>部件 *</label><select v-model="form.component_code"><option value="">-- 选择可退役部件 --</option><option v-for="c in refs.retirable_components" :key="c.component_code" :value="c.component_code">{{ c.component_code }} ({{ statusMap[c.current_status] }})</option></select></div>
        <div class="form-group"><label>退役时间 *</label><input v-model="form.retired_at" type="datetime-local" /></div>
        <div class="form-group"><label>退役原因 *</label><input v-model="form.reason" placeholder="如 达到设计寿命" /></div>
        <div class="form-group"><label>审批人 *</label><select v-model="form.operator_id"><option value="">-- 选择 --</option><option v-for="o in refs.operators" :key="o.operator_id" :value="o.operator_id">{{ o.full_name }}</option></select></div>
        <div class="form-group"><label>备注</label><textarea v-model="form.remarks" placeholder="选填"></textarea></div>
      </div>
      <div class="form-actions"><button class="btn btn-danger" @click="handleRetire">确认退役</button></div>
    </div>

    <!-- 退役列表 -->
    <div class="card">
      <div class="card-header">📋 退役记录</div>
      <div class="table-wrap">
        <table>
          <thead><tr><th>退役时间</th><th>部件编码</th><th>型号</th><th>退役原因</th><th>审批人</th><th>备注</th></tr></thead>
          <tbody>
            <tr v-for="r in records" :key="r.component_code">
              <td>{{ r.retired_at }}</td>
              <td><strong>{{ r.component_code }}</strong></td>
              <td>{{ r.model_code }}</td>
              <td>{{ r.retirement_reason }}</td>
              <td>{{ r.approved_by_name }}</td>
              <td>{{ r.remarks || '-' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { fetchRetirements, fetchReferenceData, performAction, statusMap } from '../api/mock.js'

const records = ref([])
const refs = ref({ operators: [], retirable_components: [] })
const msg = ref('')
const errorMsg = ref('')
const form = ref({ component_code: '', retired_at: '', reason: '', operator_id: '', remarks: '' })

onMounted(async () => {
  const [r, ref] = await Promise.all([fetchRetirements(), fetchReferenceData()])
  records.value = r
  refs.value = ref
})

async function handleRetire() {
  msg.value = ''; errorMsg.value = ''
  const result = await performAction('退役', form.value)
  if (result.success) { msg.value = result.msg; form.value = { component_code: '', retired_at: '', reason: '', operator_id: '', remarks: '' }; records.value = await fetchRetirements(); refs.value = await fetchReferenceData() }
  else errorMsg.value = result.error
}
</script>
