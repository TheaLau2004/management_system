<template>
  <div>
    <div class="page-header">
      <h2>装机 / 拆卸 / 更换</h2>
      <p>管理部件与飞机的安装关系 · 所有操作保留历史记录</p>
    </div>

    <div v-if="msg" class="alert alert-success">{{ msg }}</div>
    <div v-if="errorMsg" class="alert alert-error">{{ errorMsg }}</div>

    <div class="two-col">
      <!-- 装机 -->
      <div class="card">
        <div class="card-header">🔧 安装部件</div>
        <div class="form-group"><label>部件 *</label><select v-model="install.component_code"><option value="">-- 选择 --</option><option v-for="c in refs.install_candidates" :key="c.component_code" :value="c.component_code">{{ c.component_code }} ({{ statusMap[c.current_status] }})</option></select></div>
        <div class="form-group"><label>目标飞机 *</label><select v-model="install.aircraft_code"><option value="">-- 选择 --</option><option v-for="a in refs.aircraft" :key="a.aircraft_code" :value="a.aircraft_code">{{ a.aircraft_code }} - {{ a.aircraft_model }}</option></select></div>
        <div class="form-group"><label>安装位置 *</label><input v-model="install.position_code" placeholder="如 LEFT_ENGINE" /></div>
        <div class="form-group"><label>安装时间 *</label><input v-model="install.installed_at" type="datetime-local" /></div>
        <div class="form-group"><label>安装原因 *</label><input v-model="install.reason" placeholder="如 初始装机" /></div>
        <div class="form-group"><label>操作员 *</label><select v-model="install.operator_id"><option value="">-- 选择 --</option><option v-for="o in refs.operators" :key="o.operator_id" :value="o.operator_id">{{ o.full_name }}</option></select></div>
        <div class="form-actions"><button class="btn btn-primary" @click="handleInstall">确认安装</button></div>
      </div>

      <!-- 拆卸 -->
      <div class="card">
        <div class="card-header">🔓 拆卸部件</div>
        <div class="form-group"><label>部件 *</label><select v-model="remove.component_code"><option value="">-- 选择已安装部件 --</option><option v-for="c in refs.installed_components" :key="c.component_code" :value="c.component_code">{{ c.component_code }}</option></select></div>
        <div class="form-group"><label>拆卸时间 *</label><input v-model="remove.removed_at" type="datetime-local" /></div>
        <div class="form-group"><label>拆卸原因 *</label><input v-model="remove.reason" placeholder="如 定期检查" /></div>
        <div class="form-group"><label>操作员 *</label><select v-model="remove.operator_id"><option value="">-- 选择 --</option><option v-for="o in refs.operators" :key="o.operator_id" :value="o.operator_id">{{ o.full_name }}</option></select></div>
        <div class="form-actions"><button class="btn btn-danger" @click="handleRemove">确认拆卸</button></div>
      </div>
    </div>

    <!-- 更换 -->
    <div class="card">
      <div class="card-header">🔄 部件更换（拆旧 + 装新，同一事务）</div>
      <div class="form-grid">
        <div class="form-group"><label>旧部件 *</label><select v-model="replace.old_component_code"><option value="">-- 选择 --</option><option v-for="c in refs.installed_components" :key="c.component_code" :value="c.component_code">{{ c.component_code }}</option></select></div>
        <div class="form-group"><label>新部件 *</label><select v-model="replace.new_component_code"><option value="">-- 选择 --</option><option v-for="c in refs.install_candidates" :key="c.component_code" :value="c.component_code">{{ c.component_code }}</option></select></div>
        <div class="form-group"><label>目标飞机 *</label><select v-model="replace.aircraft_code"><option value="">-- 选择 --</option><option v-for="a in refs.aircraft" :key="a.aircraft_code" :value="a.aircraft_code">{{ a.aircraft_code }}</option></select></div>
        <div class="form-group"><label>位置 *</label><input v-model="replace.position_code" placeholder="如 RIGHT_ENGINE" /></div>
        <div class="form-group"><label>操作时间 *</label><input v-model="replace.event_at" type="datetime-local" /></div>
        <div class="form-group"><label>更换原因 *</label><input v-model="replace.reason" placeholder="如 达到寿命" /></div>
        <div class="form-group"><label>操作员 *</label><select v-model="replace.operator_id"><option value="">-- 选择 --</option><option v-for="o in refs.operators" :key="o.operator_id" :value="o.operator_id">{{ o.full_name }}</option></select></div>
      </div>
      <div class="form-actions"><button class="btn btn-success" @click="handleReplace">执行更换事务</button></div>
    </div>

    <!-- 当前装机列表 -->
    <div class="card">
      <div class="card-header">📌 当前装机状态</div>
      <div class="table-wrap">
        <table>
          <thead><tr><th>部件</th><th>飞机</th><th>位置</th><th>安装时间</th><th>原因</th><th>操作员</th></tr></thead>
          <tbody>
            <tr v-for="a in installations.active" :key="a.installation_id">
              <td><strong>{{ a.component_code }}</strong></td><td>{{ a.aircraft_code }} ({{ a.aircraft_model }})</td><td>{{ a.position_code }}</td><td>{{ a.installed_at }}</td><td>{{ a.install_reason }}</td><td>{{ a.installed_by_name }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- 历史记录 -->
    <div class="card">
      <div class="card-header">📜 安装历史</div>
      <div class="table-wrap">
        <table>
          <thead><tr><th>部件</th><th>飞机</th><th>位置</th><th>安装时间</th><th>拆卸时间</th><th>安装原因</th><th>拆卸原因</th></tr></thead>
          <tbody>
            <tr v-for="h in installations.history" :key="h.installation_id">
              <td><strong>{{ h.component_code }}</strong></td><td>{{ h.aircraft_code }}</td><td>{{ h.position_code }}</td><td>{{ h.installed_at }}</td><td>{{ h.uninstalled_at }}</td><td>{{ h.install_reason }}</td><td>{{ h.uninstall_reason }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { fetchInstallations, fetchReferenceData, performAction, statusMap } from '../api/mock.js'

const installations = ref({ active: [], history: [] })
const refs = ref({ operators: [], aircraft: [], install_candidates: [], installed_components: [] })
const msg = ref('')
const errorMsg = ref('')

const install = ref({ component_code: '', aircraft_code: '', position_code: '', installed_at: '', reason: '', operator_id: '' })
const remove = ref({ component_code: '', removed_at: '', reason: '', operator_id: '' })
const replace = ref({ old_component_code: '', new_component_code: '', aircraft_code: '', position_code: '', event_at: '', reason: '', operator_id: '' })

onMounted(async () => {
  const [inst, ref] = await Promise.all([fetchInstallations(), fetchReferenceData()])
  installations.value = inst
  refs.value = ref
})

async function handleInstall() {
  msg.value = ''; errorMsg.value = ''
  const result = await performAction('安装', install.value)
  if (result.success) { msg.value = result.msg; install.value = { component_code: '', aircraft_code: '', position_code: '', installed_at: '', reason: '', operator_id: '' }; const d = await fetchInstallations(); installations.value = d }
  else errorMsg.value = result.error
}
async function handleRemove() {
  msg.value = ''; errorMsg.value = ''
  const result = await performAction('拆卸', remove.value)
  if (result.success) { msg.value = result.msg; remove.value = { component_code: '', removed_at: '', reason: '', operator_id: '' }; const d = await fetchInstallations(); installations.value = d }
  else errorMsg.value = result.error
}
async function handleReplace() {
  msg.value = ''; errorMsg.value = ''
  const result = await performAction('更换', replace.value)
  if (result.success) { msg.value = result.msg; replace.value = { old_component_code: '', new_component_code: '', aircraft_code: '', position_code: '', event_at: '', reason: '', operator_id: '' }; const d = await fetchInstallations(); installations.value = d }
  else errorMsg.value = result.error
}
</script>
