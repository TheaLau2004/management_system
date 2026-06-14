<template>
  <div>
    <div class="page-header">
      <h2>飞行日志</h2>
      <p>记录飞机飞行任务 · 自动计算飞行时长 · 关联部件使用统计</p>
    </div>

    <div v-if="msg" class="alert alert-success">{{ msg }}</div>
    <div v-if="errorMsg" class="alert alert-error">{{ errorMsg }}</div>

    <!-- 登记表单 -->
    <div class="card">
      <div class="card-header">✈️ 登记飞行任务</div>
      <div class="form-grid">
        <div class="form-group"><label>飞机 *</label><select v-model="form.aircraft_code"><option value="">-- 选择 --</option><option v-for="a in aircraftList" :key="a.aircraft_code" :value="a.aircraft_code">{{ a.aircraft_code }} - {{ a.aircraft_model }}</option></select></div>
        <div class="form-group"><label>任务编号 *</label><input v-model="form.mission_no" placeholder="如 MSN-FA-005" /></div>
        <div class="form-group"><label>任务类型 *</label><select v-model="form.mission_type"><option value="">-- 选择 --</option><option value="运输">运输</option><option value="巡检">巡检</option><option value="巡逻">巡逻</option><option value="测绘">测绘</option><option value="训练">训练</option></select></div>
        <div class="form-group"><label>起飞时间 *</label><input v-model="form.takeoff_at" type="datetime-local" /></div>
        <div class="form-group"><label>降落时间 *</label><input v-model="form.landing_at" type="datetime-local" /></div>
        <div class="form-group"><label>备注</label><input v-model="form.remarks" placeholder="选填" /></div>
      </div>
      <div class="form-actions"><button class="btn btn-primary" @click="handleCreate">登记飞行</button></div>
    </div>

    <!-- 飞行列表 -->
    <div class="card">
      <div class="card-header">📋 飞行记录</div>
      <div class="table-wrap">
        <table>
          <thead><tr><th>任务编号</th><th>飞机</th><th>类型</th><th>起飞时间</th><th>降落时间</th><th>飞行时长(min)</th><th>备注</th></tr></thead>
          <tbody>
            <tr v-for="f in records" :key="f.mission_no">
              <td><strong>{{ f.mission_no }}</strong></td>
              <td>{{ f.aircraft_code }} ({{ f.aircraft_model }})</td>
              <td>{{ f.mission_type }}</td>
              <td>{{ f.takeoff_at }}</td>
              <td>{{ f.landing_at }}</td>
              <td>{{ f.duration_minutes }}</td>
              <td>{{ f.remarks || '-' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { fetchFlights, fetchAircraft, performAction } from '../api/mock.js'

const records = ref([])
const aircraftList = ref([])
const msg = ref('')
const errorMsg = ref('')
const form = ref({ aircraft_code: '', mission_no: '', mission_type: '', takeoff_at: '', landing_at: '', remarks: '' })

onMounted(async () => {
  const [r, a] = await Promise.all([fetchFlights(), fetchAircraft()])
  records.value = r
  aircraftList.value = a
})

async function handleCreate() {
  msg.value = ''; errorMsg.value = ''
  const result = await performAction('飞行日志登记', form.value)
  if (result.success) { msg.value = result.msg; form.value = { aircraft_code: '', mission_no: '', mission_type: '', takeoff_at: '', landing_at: '', remarks: '' }; records.value = await fetchFlights() }
  else errorMsg.value = result.error
}
</script>
