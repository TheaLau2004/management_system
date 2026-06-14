<template>
  <div>
    <div class="page-header">
      <h2>维修管理</h2>
      <p>创建维修工单 · 登记维修完成 · 跟踪维修状态</p>
    </div>

    <div v-if="msg" class="alert alert-success">{{ msg }}</div>
    <div v-if="errorMsg" class="alert alert-error">{{ errorMsg }}</div>

    <div class="two-col">
      <!-- 创建工单 -->
      <div class="card">
        <div class="card-header">📝 创建维修工单</div>
        <div class="form-group"><label>部件 *</label><select v-model="start.component_code"><option value="">-- 选择 --</option><option v-for="c in refs.maintainable_components" :key="c.component_code" :value="c.component_code">{{ c.component_code }} ({{ statusMap[c.current_status] }})</option></select></div>
        <div class="form-group"><label>工单号 *</label><input v-model="start.work_order_no" placeholder="如 WO-1005" /></div>
        <div class="form-group"><label>维修类型 *</label><select v-model="start.maintenance_type"><option value="">-- 选择 --</option><option value="inspection">检查</option><option value="repair">修理</option><option value="overhaul">大修</option><option value="diagnosis">诊断</option></select></div>
        <div class="form-group"><label>开始时间 *</label><input v-model="start.start_time" type="datetime-local" /></div>
        <div class="form-group"><label>维修员 *</label><select v-model="start.technician_id"><option value="">-- 选择 --</option><option v-for="o in refs.operators" :key="o.operator_id" :value="o.operator_id">{{ o.full_name }}</option></select></div>
        <div class="form-group"><label>备注</label><textarea v-model="start.notes" placeholder="选填"></textarea></div>
        <div class="form-actions"><button class="btn btn-primary" @click="handleStart">创建工单</button></div>
      </div>

      <!-- 完成工单 -->
      <div class="card">
        <div class="card-header">✅ 完成维修工单</div>
        <div class="form-group"><label>工单号 *</label><select v-model="complete.work_order_no"><option value="">-- 选择进行中的工单 --</option><option v-for="w in refs.open_workorders" :key="w.work_order_no" :value="w.work_order_no">{{ w.work_order_no }}</option></select></div>
        <div class="form-group"><label>结束时间 *</label><input v-model="complete.end_time" type="datetime-local" /></div>
        <div class="form-group"><label>维修结果 *</label><select v-model="complete.result_status"><option value="">-- 选择 --</option><option value="repair_success">修复成功</option><option value="repair_failed">修复失败</option><option value="inspection_pass">检查通过</option><option value="inspection_fail">检查不通过</option></select></div>
        <div class="form-group"><label>维修员 *</label><select v-model="complete.technician_id"><option value="">-- 选择 --</option><option v-for="o in refs.operators" :key="o.operator_id" :value="o.operator_id">{{ o.full_name }}</option></select></div>
        <div class="form-group"><label>备注</label><textarea v-model="complete.notes" placeholder="选填"></textarea></div>
        <div class="form-actions"><button class="btn btn-success" @click="handleComplete">确认完成</button></div>
      </div>
    </div>

    <!-- 工单列表 -->
    <div class="card">
      <div class="card-header">📋 维修工单列表</div>
      <div class="table-wrap">
        <table>
          <thead><tr><th>工单号</th><th>部件</th><th>类型</th><th>开始时间</th><th>结束时间</th><th>结果</th><th>维修员</th><th>备注</th></tr></thead>
          <tbody>
            <tr v-for="m in records" :key="m.work_order_no">
              <td><strong>{{ m.work_order_no }}</strong></td>
              <td>{{ m.component_code }}</td>
              <td>{{ m.maintenance_type }}</td>
              <td>{{ m.start_time }}</td>
              <td>{{ m.end_time || '进行中' }}</td>
              <td><span :class="'badge ' + (m.result_status === 'repair_success' || m.result_status === 'inspection_pass' ? 'badge-available' : m.result_status === 'in_progress' ? 'badge-maintenance' : 'badge-damaged')">{{ m.result_status }}</span></td>
              <td>{{ m.technician_name }}</td>
              <td>{{ m.notes || '-' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { fetchMaintenance, fetchReferenceData, performAction, statusMap } from '../api/mock.js'

const records = ref([])
const refs = ref({ operators: [], maintainable_components: [], open_workorders: [] })
const msg = ref('')
const errorMsg = ref('')

const start = ref({ component_code: '', work_order_no: '', maintenance_type: '', start_time: '', technician_id: '', notes: '' })
const complete = ref({ work_order_no: '', end_time: '', result_status: '', technician_id: '', notes: '' })

onMounted(async () => {
  const [r, ref] = await Promise.all([fetchMaintenance(), fetchReferenceData()])
  records.value = r
  refs.value = ref
})

async function handleStart() {
  msg.value = ''; errorMsg.value = ''
  const result = await performAction('创建维修工单', start.value)
  if (result.success) { msg.value = result.msg; start.value = { component_code: '', work_order_no: '', maintenance_type: '', start_time: '', technician_id: '', notes: '' }; records.value = await fetchMaintenance(); refs.value = await fetchReferenceData() }
  else errorMsg.value = result.error
}
async function handleComplete() {
  msg.value = ''; errorMsg.value = ''
  const result = await performAction('完成维修', complete.value)
  if (result.success) { msg.value = result.msg; complete.value = { work_order_no: '', end_time: '', result_status: '', technician_id: '', notes: '' }; records.value = await fetchMaintenance(); refs.value = await fetchReferenceData() }
  else errorMsg.value = result.error
}
</script>
