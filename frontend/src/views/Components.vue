<template>
  <div>
    <div class="page-header">
      <h2>部件台账</h2>
      <p>展示航空部件实例 · 支持按编号、型号、状态和批次筛选</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="card">
      <div class="card-header">新部件入库</div>
      <div class="disabled-panel">
        本轮阶段 8.1 只对接只读真实接口。新部件入库属于写操作，阶段 8.3 再接真实事务接口。
      </div>
    </div>

    <div class="card">
      <div class="card-header">
        部件列表
        <span class="muted">共 {{ meta.total || 0 }} 条</span>
      </div>

      <div class="toolbar">
        <input v-model="filters.component_no" placeholder="部件编号 component_no" @keyup.enter="loadComponents(1)" />
        <input v-model="filters.model_code" placeholder="型号 model_code" @keyup.enter="loadComponents(1)" />
        <input v-model="filters.batch_no" placeholder="批次 batch_no" @keyup.enter="loadComponents(1)" />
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
              <th>部件编号</th>
              <th>型号</th>
              <th>类别</th>
              <th>批次</th>
              <th>制造日期</th>
              <th>入库时间</th>
              <th>状态</th>
              <th>当前飞机</th>
              <th>当前位置</th>
              <th>退役</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="component in rows" :key="component.component_no">
              <td>
                <router-link :to="{ path: '/lifecycle', query: { component_no: component.component_no } }">
                  <strong>{{ component.component_no }}</strong>
                </router-link>
              </td>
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
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { listComponents } from '../api/modules/components'
import { formatDateTime, formatError, formatStatus, statusClass } from '../utils/format'

const rows = ref([])
const meta = ref({ page: 1, page_size: 20, total: 0 })
const loading = ref(false)
const error = ref(null)
const pageSize = 20
const filters = reactive({
  component_no: '',
  model_code: '',
  current_status: '',
  batch_no: '',
})

const page = computed(() => meta.value.page || 1)
const totalPages = computed(() => Math.max(1, Math.ceil((meta.value.total || 0) / pageSize)))

onMounted(() => loadComponents(1))

async function loadComponents(nextPage = 1) {
  loading.value = true
  error.value = null
  try {
    const result = await listComponents({
      page: nextPage,
      page_size: pageSize,
      component_no: filters.component_no.trim(),
      model_code: filters.model_code.trim(),
      current_status: filters.current_status,
      batch_no: filters.batch_no.trim(),
    })
    rows.value = result.data || []
    meta.value = result.meta || { page: nextPage, page_size: pageSize, total: rows.value.length }
  } catch (err) {
    error.value = err
    rows.value = []
    meta.value = { page: nextPage, page_size: pageSize, total: 0 }
  } finally {
    loading.value = false
  }
}

function resetFilters() {
  filters.component_no = ''
  filters.model_code = ''
  filters.current_status = ''
  filters.batch_no = ''
  loadComponents(1)
}
</script>
