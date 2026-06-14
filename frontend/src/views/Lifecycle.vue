<template>
  <div>
    <div class="page-header">
      <h2>生命周期追溯</h2>
      <p>输入部件编码，查看完整生命周期：入库 → 安装 → 飞行 → 拆卸 → 维修 → 退役</p>
    </div>

    <!-- 查询 -->
    <div class="card">
      <div class="toolbar" style="margin-bottom:0;">
        <input v-model="code" placeholder="输入部件编码，如 CMP-ENG-001" style="min-width:300px;" @keyup.enter="search" />
        <button class="btn btn-primary" @click="search">🔍 查询</button>
        <button v-if="data" class="btn btn-outline btn-sm" @click="exportCSV">📥 导出 CSV</button>
      </div>
      <div style="margin-top:8px;font-size:12px;color:var(--gray-400);">试试：CMP-ENG-001 / CMP-ENG-002 / CMP-RAD-RET-001</div>
    </div>

    <div v-if="notFound" class="alert alert-error">未找到部件 "{{ searchedCode }}"，请检查编码是否正确。</div>

    <template v-if="data">
      <!-- 基本信息 -->
      <div class="card">
        <div class="card-header">📌 部件基本信息</div>
        <div class="detail-grid">
          <div class="detail-row"><span class="detail-label">部件编码</span><span class="detail-value">{{ data.component.component_code }}</span></div>
          <div class="detail-row"><span class="detail-label">型号</span><span class="detail-value">{{ data.component.model_code }} - {{ data.component.model_name }}</span></div>
          <div class="detail-row"><span class="detail-label">类别</span><span class="detail-value">{{ data.component.category_name }}</span></div>
          <div class="detail-row"><span class="detail-label">批次号 / 序列号</span><span class="detail-value">{{ data.component.batch_no }} / {{ data.component.serial_no }}</span></div>
          <div class="detail-row"><span class="detail-label">生产日期</span><span class="detail-value">{{ data.component.manufacture_date }}</span></div>
          <div class="detail-row"><span class="detail-label">当前状态</span><span class="detail-value"><span :class="'badge badge-' + data.component.current_status">{{ statusMap[data.component.current_status] }}</span></span></div>
          <div class="detail-row"><span class="detail-label">累计运行时长</span><span class="detail-value">{{ data.component.total_runtime_hours }} 小时</span></div>
          <div class="detail-row"><span class="detail-label">当前位置</span><span class="detail-value">{{ data.component.current_aircraft || '-' }} {{ data.component.current_position ? '/ ' + data.component.current_position : '' }}</span></div>
        </div>
      </div>

      <div class="two-col">
        <!-- 安装历史 -->
        <div class="card">
          <div class="card-header">🔧 安装 / 拆卸历史</div>
          <div v-if="data.installRows.length === 0" style="color:var(--gray-400);font-size:13px;">暂无记录</div>
          <div class="timeline" v-else>
            <div v-for="(ins, i) in data.installRows" :key="i" class="timeline-item" :class="{ end: ins.uninstalled_at }">
              <div class="timeline-time">{{ ins.installed_at }}</div>
              <div class="timeline-body">安装到 <strong>{{ ins.aircraft_code }}</strong> / {{ ins.position_code }} — {{ ins.install_reason }}</div>
              <div v-if="ins.uninstalled_at" class="timeline-time" style="margin-top:4px;">{{ ins.uninstalled_at }} 拆卸 — {{ ins.uninstall_reason }}</div>
            </div>
          </div>
        </div>

        <!-- 维修历史 -->
        <div class="card">
          <div class="card-header">🛠️ 维修历史</div>
          <div v-if="data.maintenanceRows.length === 0" style="color:var(--gray-400);font-size:13px;">暂无记录</div>
          <div v-else>
            <div v-for="(m, i) in data.maintenanceRows" :key="i" style="padding:10px 0;border-bottom:1px solid var(--gray-100);">
              <div><strong>{{ m.work_order_no }}</strong> — {{ m.maintenance_type }}</div>
              <div style="font-size:12px;color:var(--gray-500);">{{ m.start_time }} ~ {{ m.end_time || '进行中' }}</div>
              <div><span :class="'badge ' + (m.result_status === 'repair_success' ? 'badge-available' : 'badge-damaged')">{{ m.result_status }}</span></div>
              <div style="font-size:12px;color:var(--gray-500);" v-if="m.notes">{{ m.notes }}</div>
            </div>
          </div>
        </div>
      </div>

      <div class="two-col">
        <!-- 飞行经历 -->
        <div class="card">
          <div class="card-header">✈️ 飞行经历 <span style="font-weight:400;font-size:12px;color:var(--gray-400);">共 {{ data.flightSummary.flight_count }} 次，累计 {{ data.flightSummary.flight_hours }} 小时</span></div>
          <div v-if="data.flights.length === 0" style="color:var(--gray-400);font-size:13px;">暂无关联飞行</div>
          <div class="table-wrap" v-else>
            <table>
              <thead><tr><th>任务编号</th><th>飞机</th><th>类型</th><th>起飞</th><th>降落</th><th>时长(min)</th></tr></thead>
              <tbody>
                <tr v-for="f in data.flights" :key="f.mission_no">
                  <td>{{ f.mission_no }}</td><td>{{ f.aircraft_code }}</td><td>{{ f.mission_type }}</td><td>{{ f.takeoff_at }}</td><td>{{ f.landing_at }}</td><td>{{ f.duration_minutes }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>

        <!-- 退役信息 -->
        <div class="card">
          <div class="card-header">🗄️ 退役信息</div>
          <div v-if="!data.retirementRow" style="color:var(--gray-400);font-size:13px;">该部件尚未退役</div>
          <div v-else class="detail-grid" style="grid-template-columns:1fr;">
            <div class="detail-row"><span class="detail-label">退役时间</span><span class="detail-value">{{ data.retirementRow.retired_at }}</span></div>
            <div class="detail-row"><span class="detail-label">退役原因</span><span class="detail-value">{{ data.retirementRow.retirement_reason }}</span></div>
            <div class="detail-row"><span class="detail-label">审批人</span><span class="detail-value">{{ data.retirementRow.approved_by_name }}</span></div>
            <div class="detail-row"><span class="detail-label">备注</span><span class="detail-value">{{ data.retirementRow.remarks || '-' }}</span></div>
          </div>
        </div>
      </div>
    </template>
  </div>
</template>

<script setup>
import { ref } from 'vue'
import { fetchLifecycle, statusMap } from '../api/mock.js'

const code = ref('')
const searchedCode = ref('')
const data = ref(null)
const notFound = ref(false)

async function search() {
  const c = code.value.trim()
  if (!c) return
  searchedCode.value = c
  const result = await fetchLifecycle(c)
  data.value = result.data
  notFound.value = !result.data
}

function exportCSV() {
  if (!data.value) return
  const d = data.value
  let csv = 'section,key,value\n'
  const comp = d.component
  for (const k of ['component_code','model_code','model_name','category_name','batch_no','serial_no','manufacture_date','current_status','total_runtime_hours','current_aircraft','current_position']) {
    csv += `basic,${k},${comp[k] || ''}\n`
  }
  d.installRows.forEach(r => csv += `install,${r.installed_at},${r.aircraft_code} / ${r.position_code} / ${r.uninstalled_at || 'active'}\n`)
  d.maintenanceRows.forEach(r => csv += `maintenance,${r.work_order_no},${r.maintenance_type} / ${r.result_status}\n`)
  d.flights.forEach(f => csv += `flight,${f.mission_no},${f.aircraft_code} / ${f.duration_minutes}min\n`)
  if (d.retirementRow) csv += `retirement,${d.retirementRow.retired_at},${d.retirementRow.retirement_reason}\n`
  const blob = new Blob([csv], { type: 'text/csv' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url; a.download = `${comp.component_code}_lifecycle.csv`; a.click()
  URL.revokeObjectURL(url)
}
</script>
