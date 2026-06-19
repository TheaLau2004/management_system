<template>
  <div>
    <div class="page-header">
      <h2>维修管理与风险</h2>
      <p>查看真实维修工单、积压状态与风险分类；本阶段不执行写操作。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="card">
      <div class="card-header">维修事务操作</div>
      <div class="disabled-panel">
        创建、开始、完成、取消和解除待维修等写操作将在阶段 8.3 对接真实事务接口。本页面当前不会模拟或写入数据库。
      </div>
    </div>

    <div class="card">
      <div class="card-header">
        维修风险与积压
        <span class="muted">共 {{ backlogRows.length }} 项</span>
      </div>
      <div v-if="backlogLoading" class="state-card">正在加载维修风险数据...</div>
      <div v-else-if="backlogError" class="inline-error">维修风险加载失败：{{ formatError(backlogError) }}</div>
      <div v-else-if="backlogRows.length === 0" class="empty-state">暂无维修风险项</div>
      <div v-else class="table-wrap">
        <table>
          <thead><tr><th>部件编号</th><th>积压类型</th><th>风险等级</th><th>等待起点</th><th>等待小时</th><th>口径说明</th></tr></thead>
          <tbody>
            <tr v-for="row in backlogRows" :key="`${row.component_no}-${row.backlog_type}`">
              <td><router-link :to="{ path: '/lifecycle', query: { component_no: row.component_no } }"><strong>{{ row.component_no }}</strong></router-link></td>
              <td>{{ backlogTypeText(row.backlog_type) }}</td>
              <td><span :class="riskClass(row.risk_category)">{{ riskText(row.risk_category) }}</span></td>
              <td>{{ formatDateTime(row.waiting_since) }}</td>
              <td>{{ row.waiting_hours ?? '-' }}</td>
              <td>{{ row.waiting_since_is_estimate ? '等待起点为系统估算值' : '使用业务记录时间' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <div class="card">
      <div class="card-header">
        维修工单列表
        <span class="muted">共 {{ orderMeta.total || 0 }} 条</span>
      </div>
      <div class="toolbar">
        <input v-model="filters.component_no" placeholder="部件编号" @keyup.enter="loadOrders(1)" />
        <select v-model="filters.status" @change="loadOrders(1)">
          <option value="">全部状态</option>
          <option value="open">已创建</option>
          <option value="in_progress">维修中</option>
          <option value="completed">已完成</option>
          <option value="cancelled">已取消</option>
        </select>
        <select v-model="filters.result" @change="loadOrders(1)">
          <option value="">全部结果</option>
          <option value="repaired">已修复</option>
          <option value="needs_rework">需要返修</option>
          <option value="irreparable">不可修复</option>
        </select>
        <button class="btn btn-primary" @click="loadOrders(1)">查询</button>
        <button class="btn btn-outline" @click="resetFilters">清空</button>
      </div>

      <div v-if="ordersLoading" class="state-card">正在加载真实维修工单...</div>
      <div v-else-if="ordersError" class="inline-error">维修工单加载失败：{{ formatError(ordersError) }}</div>
      <div v-else-if="orderRows.length === 0" class="empty-state">暂无维修工单</div>
      <div v-else class="table-wrap">
        <table>
          <thead><tr><th>ID</th><th>部件</th><th>类型</th><th>状态</th><th>结果</th><th>故障描述</th><th>创建</th><th>送修</th><th>开始</th><th>完成</th><th>责任人</th><th>取消原因</th></tr></thead>
          <tbody>
            <tr v-for="row in orderRows" :key="row.maintenance_id">
              <td>{{ row.maintenance_id }}</td>
              <td><router-link :to="{ path: '/lifecycle', query: { component_no: row.component_no } }">{{ row.component_no }}</router-link></td>
              <td>{{ maintenanceTypeText(row.maintenance_type) }}</td>
              <td><span :class="orderStatusClass(row.status || row.database_current_status)">{{ orderStatusText(row.status || row.database_current_status) }}</span></td>
              <td>{{ resultText(row.result) }}</td>
              <td>{{ row.fault_description || '-' }}</td>
              <td>{{ formatDateTime(row.created_at) }}</td><td>{{ formatDateTime(row.sent_at) }}</td><td>{{ formatDateTime(row.started_at) }}</td><td>{{ formatDateTime(row.completed_at) }}</td>
              <td>{{ row.responsible_operator_no || '-' }}</td><td>{{ row.cancel_reason || '-' }}</td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="pagination-bar">
        <button class="btn btn-outline btn-sm" :disabled="page <= 1 || ordersLoading" @click="loadOrders(page - 1)">上一页</button>
        <span>第 {{ page }} 页 / 共 {{ totalPages }} 页，每页 {{ pageSize }} 条</span>
        <button class="btn btn-outline btn-sm" :disabled="page >= totalPages || ordersLoading" @click="loadOrders(page + 1)">下一页</button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { getBacklog, listMaintenanceOrders } from '../api/modules/maintenance'
import { formatDateTime, formatError } from '../utils/format'

const backlogRows = ref([])
const orderRows = ref([])
const orderMeta = ref({ page: 1, page_size: 20, total: 0 })
const backlogLoading = ref(false)
const ordersLoading = ref(false)
const backlogError = ref(null)
const ordersError = ref(null)
const pageSize = 20
const filters = reactive({ component_no: '', status: '', result: '' })

const page = computed(() => orderMeta.value.page || 1)
const totalPages = computed(() => Math.max(1, Math.ceil((orderMeta.value.total || 0) / pageSize)))

onMounted(() => {
  loadBacklog()
  loadOrders(1)
})

async function loadBacklog() {
  backlogLoading.value = true
  backlogError.value = null
  try {
    const result = await getBacklog()
    backlogRows.value = result.data || []
  } catch (error) {
    backlogError.value = error
    backlogRows.value = []
  } finally {
    backlogLoading.value = false
  }
}

async function loadOrders(nextPage = 1) {
  ordersLoading.value = true
  ordersError.value = null
  try {
    const result = await listMaintenanceOrders({
      page: nextPage,
      page_size: pageSize,
      component_no: filters.component_no.trim(),
      status: filters.status,
      result: filters.result,
    })
    orderRows.value = result.data || []
    orderMeta.value = result.meta || { page: nextPage, page_size: pageSize, total: orderRows.value.length }
  } catch (error) {
    ordersError.value = error
    orderRows.value = []
    orderMeta.value = { page: nextPage, page_size: pageSize, total: 0 }
  } finally {
    ordersLoading.value = false
  }
}

function resetFilters() {
  filters.component_no = ''
  filters.status = ''
  filters.result = ''
  loadOrders(1)
}

function backlogTypeText(value) {
  return { missing_order: '缺少活动工单', open: '待开始', in_progress: '维修中' }[value] || value || '-'
}

function riskText(value) {
  return { missing_order: '缺少工单', overdue: '逾期', warning: '预警', normal: '正常' }[value] || value || '-'
}

function riskClass(value) {
  return {
    missing_order: 'badge badge-under-maintenance',
    overdue: 'badge badge-danger',
    warning: 'badge badge-maintenance-pending',
    normal: 'badge badge-available',
  }[value] || 'badge badge-neutral'
}

function orderStatusText(value) {
  return { open: '已创建', in_progress: '维修中', completed: '已完成', cancelled: '已取消' }[value] || value || '-'
}

function orderStatusClass(value) {
  return {
    open: 'badge badge-maintenance-pending',
    in_progress: 'badge badge-under-maintenance',
    completed: 'badge badge-available',
    cancelled: 'badge badge-neutral',
  }[value] || 'badge badge-neutral'
}

function resultText(value) {
  return { repaired: '已修复', needs_rework: '需要返修', irreparable: '不可修复' }[value] || value || '-'
}

function maintenanceTypeText(value) {
  return { scheduled: '计划维修', corrective: '纠正维修', inspection: '检查', overhaul: '大修', rework: '返修' }[value] || value || '-'
}
</script>
