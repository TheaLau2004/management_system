export const componentStatusText = {
  not_inbound: '尚未入库',
  available: '可用',
  installed: '已安装',
  maintenance_pending: '待维修',
  under_maintenance: '维修中',
  retired: '已退役',
}

export const componentStatusClass = {
  available: 'badge-available',
  installed: 'badge-installed',
  maintenance_pending: 'badge-maintenance-pending',
  under_maintenance: 'badge-under-maintenance',
  retired: 'badge-retired',
}

export const eventTypeText = {
  INBOUND: '入库',
  INSTALL: '安装',
  REMOVE: '拆卸',
  MAINTENANCE_CREATED: '创建维修',
  MAINTENANCE_STARTED: '开始维修',
  MAINTENANCE_COMPLETED: '完成维修',
  MAINTENANCE_CANCELLED: '取消维修',
  MAINTENANCE_RELEASED: '解除待维修',
  FLIGHT: '飞行',
  RETIREMENT: '退役',
  RETIRED: '退役',
}

export function formatStatus(status) {
  return componentStatusText[status] || status || '-'
}

export function statusClass(status) {
  return componentStatusClass[status] || 'badge-neutral'
}

export function formatDateTime(value) {
  if (!value) return '-'
  return String(value).replace('T', ' ').replace(/\.\d+$/, '')
}

export function formatNumber(value, digits = 0) {
  if (value === null || value === undefined || Number.isNaN(Number(value))) return '-'
  return Number(value).toLocaleString('zh-CN', {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  })
}

export function formatHours(value, digits = 1) {
  if (value === null || value === undefined || Number.isNaN(Number(value))) return '-'
  return `${formatNumber(value, digits)} h`
}

export function formatPercent(value, digits = 1) {
  if (value === null || value === undefined || Number.isNaN(Number(value))) return '-'
  return `${formatNumber(Number(value) * 100, digits)}%`
}

export function formatError(error) {
  if (!error) return ''
  const parts = [error.message || '接口请求失败']
  if (error.error_code) parts.push(`error_code=${error.error_code}`)
  if (error.status) parts.push(`HTTP ${error.status}`)
  return parts.join('；')
}

export function parseEventDetail(detail) {
  if (!detail) return {}
  if (typeof detail === 'object') return detail
  if (typeof detail === 'string') {
    try {
      const parsed = JSON.parse(detail)
      return parsed && typeof parsed === 'object' ? parsed : { text: detail }
    } catch {
      return { text: detail }
    }
  }
  return {}
}

function compactFields(detail) {
  return Object.entries(detail)
    .filter(([, value]) => value !== null && value !== undefined && value !== '')
    .map(([key, value]) => `${key}: ${value}`)
    .join('；') || '-'
}

export function formatEventDetail(event) {
  const detail = parseEventDetail(event?.detail)

  switch (event?.event_type) {
    case 'INBOUND':
      return `部件 ${detail.component_no || '-'} 入库，批次 ${detail.batch_no || '-'}`
    case 'INSTALL':
      return `安装至飞机 ${detail.aircraft_no || '-'}，位置 ${detail.position_code || '-'}${detail.reason ? `；原因：${detail.reason}` : ''}`
    case 'REMOVE':
      return `从飞机 ${detail.aircraft_no || '-'} 的 ${detail.position_code || '-'} 位置拆卸${detail.reason ? `；原因：${detail.reason}` : ''}`
    case 'MAINTENANCE_CREATED':
      return `维修工单 #${detail.maintenance_id || '-'}，类型 ${detail.type || detail.maintenance_type || '-'}，状态 ${detail.status || detail.database_current_status || '-'}`
    case 'MAINTENANCE_STARTED':
      return `维修工单 #${detail.maintenance_id || '-'} 开始处理`
    case 'MAINTENANCE_COMPLETED':
      return `维修工单 #${detail.maintenance_id || '-'} 完成，结果 ${detail.result || '-'}`
    case 'MAINTENANCE_RELEASED':
      return `解除待维修状态${detail.reason ? `；原因：${detail.reason}` : ''}`
    case 'RETIRED':
      return `部件退役${detail.reason ? `；原因：${detail.reason}` : ''}`
    default:
      return detail.text || compactFields(detail)
  }
}
