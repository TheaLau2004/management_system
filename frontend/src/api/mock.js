// ==================== 假数据 ====================

const operators = [
  { operator_id: 1, operator_code: 'OP-001', full_name: '张力', role_name: '维修工程师' },
  { operator_id: 2, operator_code: 'OP-002', full_name: '王明', role_name: '航线操作员' },
  { operator_id: 3, operator_code: 'OP-003', full_name: '陈静', role_name: '质量审批员' },
]

const aircraftList = [
  { aircraft_id: 1, aircraft_code: 'AC-1001', aircraft_model: 'Falcon-A', manufacturer: '中航工业', service_status: 'active', enabled_at: '2022-03-10' },
  { aircraft_id: 2, aircraft_code: 'AC-1002', aircraft_model: 'WingScout-UAV', manufacturer: '无人机系统公司', service_status: 'active', enabled_at: '2023-05-18' },
  { aircraft_id: 3, aircraft_code: 'AC-1003', aircraft_model: 'Trainer-T1', manufacturer: '洪都航空', service_status: 'active', enabled_at: '2021-09-01' },
]

const models = [
  { model_id: 1, model_code: 'ENG-X1', model_name: '涡扇发动机 X1', category_name: '发动机', design_life_hours: 8000, maintenance_cycle_hours: 1200 },
  { model_id: 2, model_code: 'RAD-A1', model_name: '机头雷达 A1', category_name: '雷达', design_life_hours: 5000, maintenance_cycle_hours: 800 },
  { model_id: 3, model_code: 'BAT-U1', model_name: '锂电池组 U1', category_name: '电池', design_life_hours: 2000, maintenance_cycle_hours: 300 },
  { model_id: 4, model_code: 'NAV-N1', model_name: '导航计算机 N1', category_name: '导航', design_life_hours: 6000, maintenance_cycle_hours: 1000 },
  { model_id: 5, model_code: 'GEAR-L1', model_name: '起落架 L1', category_name: '起落架', design_life_hours: 7000, maintenance_cycle_hours: 1500 },
]

const components = [
  { component_id: 1, component_code: 'CMP-ENG-001', model_code: 'ENG-X1', model_name: '涡扇发动机 X1', category_name: '发动机', batch_no: 'B-24A', serial_no: 'SN-001', manufacture_date: '2024-01-15', current_status: 'installed', total_runtime_hours: 352.5, aircraft_code: 'AC-1001', position_code: 'LEFT_ENGINE' },
  { component_id: 2, component_code: 'CMP-ENG-002', model_code: 'ENG-X1', model_name: '涡扇发动机 X1', category_name: '发动机', batch_no: 'B-23C', serial_no: 'SN-002', manufacture_date: '2023-08-10', current_status: 'available', total_runtime_hours: 620.0, aircraft_code: null, position_code: null },
  { component_id: 3, component_code: 'CMP-ENG-003', model_code: 'ENG-X1', model_name: '涡扇发动机 X1', category_name: '发动机', batch_no: 'B-25B', serial_no: 'SN-003', manufacture_date: '2025-01-12', current_status: 'installed', total_runtime_hours: 120.0, aircraft_code: 'AC-1001', position_code: 'RIGHT_ENGINE' },
  { component_id: 4, component_code: 'CMP-RAD-001', model_code: 'RAD-A1', model_name: '机头雷达 A1', category_name: '雷达', batch_no: 'B-R24A', serial_no: 'SN-R001', manufacture_date: '2024-02-08', current_status: 'installed', total_runtime_hours: 180.2, aircraft_code: 'AC-1001', position_code: 'NOSE' },
  { component_id: 5, component_code: 'CMP-BAT-001', model_code: 'BAT-U1', model_name: '锂电池组 U1', category_name: '电池', batch_no: 'B-B24A', serial_no: 'SN-B001', manufacture_date: '2024-03-01', current_status: 'available', total_runtime_hours: 95.0, aircraft_code: null, position_code: null },
  { component_id: 6, component_code: 'CMP-BAT-002', model_code: 'BAT-U1', model_name: '锂电池组 U1', category_name: '电池', batch_no: 'B-B25A', serial_no: 'SN-B002', manufacture_date: '2025-02-11', current_status: 'installed', total_runtime_hours: 42.3, aircraft_code: 'AC-1002', position_code: 'BELLY' },
  { component_id: 7, component_code: 'CMP-NAV-001', model_code: 'NAV-N1', model_name: '导航计算机 N1', category_name: '导航', batch_no: 'B-N24A', serial_no: 'SN-N001', manufacture_date: '2024-04-06', current_status: 'maintenance', total_runtime_hours: 210.0, aircraft_code: null, position_code: null },
  { component_id: 8, component_code: 'CMP-GEAR-001', model_code: 'GEAR-L1', model_name: '起落架 L1', category_name: '起落架', batch_no: 'B-G25A', serial_no: 'SN-G001', manufacture_date: '2025-01-20', current_status: 'installed', total_runtime_hours: 68.0, aircraft_code: 'AC-1003', position_code: 'FRONT_GEAR' },
  { component_id: 9, component_code: 'CMP-CTRL-001', model_code: 'CTRL-C1', model_name: '飞控单元 C1', category_name: '控制', batch_no: 'B-C24A', serial_no: 'SN-C001', manufacture_date: '2024-06-22', current_status: 'damaged', total_runtime_hours: 155.0, aircraft_code: null, position_code: null },
  { component_id: 10, component_code: 'CMP-RAD-RET-001', model_code: 'RAD-A1', model_name: '机头雷达 A1', category_name: '雷达', batch_no: 'B-R22X', serial_no: 'SN-R999', manufacture_date: '2022-05-18', current_status: 'retired', total_runtime_hours: 890.0, aircraft_code: null, position_code: null },
]

const activeInstallations = [
  { installation_id: 1, component_code: 'CMP-ENG-001', aircraft_code: 'AC-1001', aircraft_model: 'Falcon-A', position_code: 'LEFT_ENGINE', installed_at: '2026-01-05 09:00:00', install_reason: '初始装机', installed_by_name: '王明' },
  { installation_id: 4, component_code: 'CMP-RAD-001', aircraft_code: 'AC-1001', aircraft_model: 'Falcon-A', position_code: 'NOSE', installed_at: '2026-02-01 14:00:00', install_reason: '任务升级装机', installed_by_name: '王明' },
  { installation_id: 5, component_code: 'CMP-ENG-003', aircraft_code: 'AC-1001', aircraft_model: 'Falcon-A', position_code: 'RIGHT_ENGINE', installed_at: '2026-02-10 10:00:00', install_reason: '更换安装：右发替换', installed_by_name: '张力' },
  { installation_id: 6, component_code: 'CMP-BAT-002', aircraft_code: 'AC-1002', aircraft_model: 'WingScout-UAV', position_code: 'BELLY', installed_at: '2026-03-10 09:30:00', install_reason: '更换安装：电池替换', installed_by_name: '张力' },
  { installation_id: 7, component_code: 'CMP-GEAR-001', aircraft_code: 'AC-1003', aircraft_model: 'Trainer-T1', position_code: 'FRONT_GEAR', installed_at: '2026-03-01 09:00:00', install_reason: '起落架检修后回装', installed_by_name: '王明' },
]

const historyInstallations = [
  { installation_id: 2, component_code: 'CMP-ENG-002', aircraft_code: 'AC-1001', position_code: 'RIGHT_ENGINE', installed_at: '2025-10-01 08:30:00', uninstalled_at: '2026-02-10 10:00:00', install_reason: '初始装机', uninstall_reason: '达到维修阈值，执行替换' },
  { installation_id: 3, component_code: 'CMP-BAT-001', aircraft_code: 'AC-1002', position_code: 'BELLY', installed_at: '2025-12-05 12:00:00', uninstalled_at: '2026-03-10 09:30:00', install_reason: '初始装机', uninstall_reason: '续航衰减，执行更换' },
  { installation_id: 8, component_code: 'CMP-RAD-RET-001', aircraft_code: 'AC-1002', position_code: 'SENSOR_BAY', installed_at: '2025-09-15 10:00:00', uninstalled_at: '2025-12-01 14:30:00', install_reason: '历史装机', uninstall_reason: '故障拆卸送修' },
]

const maintenanceRecords = [
  { work_order_no: 'WO-1001', component_code: 'CMP-ENG-002', maintenance_type: 'repair', start_time: '2026-02-11 09:00:00', end_time: '2026-02-20 17:30:00', result_status: 'repair_success', technician_name: '张力', notes: '更换密封件并通过台架测试' },
  { work_order_no: 'WO-1002', component_code: 'CMP-BAT-001', maintenance_type: 'inspection', start_time: '2026-03-11 08:00:00', end_time: '2026-03-15 16:00:00', result_status: 'inspection_pass', technician_name: '张力', notes: '容量衰减复测，可继续使用' },
  { work_order_no: 'WO-1003', component_code: 'CMP-NAV-001', maintenance_type: 'diagnosis', start_time: '2026-03-18 10:30:00', end_time: null, result_status: 'in_progress', technician_name: '张力', notes: '导航计算误差复现中' },
  { work_order_no: 'WO-1004', component_code: 'CMP-CTRL-001', maintenance_type: 'repair', start_time: '2026-02-02 09:10:00', end_time: '2026-02-09 15:00:00', result_status: 'repair_failed', technician_name: '张力', notes: '关键芯片损坏，修复失败' },
]

const flightLogs = [
  { mission_no: 'MSN-FA-001', aircraft_code: 'AC-1001', aircraft_model: 'Falcon-A', mission_type: '运输', takeoff_at: '2026-01-15 08:00:00', landing_at: '2026-01-15 10:00:00', duration_minutes: 120, remarks: '跨区运输任务' },
  { mission_no: 'MSN-FA-002', aircraft_code: 'AC-1001', aircraft_model: 'Falcon-A', mission_type: '巡检', takeoff_at: '2026-01-28 13:10:00', landing_at: '2026-01-28 14:40:00', duration_minutes: 90, remarks: '航线巡检' },
  { mission_no: 'MSN-FA-003', aircraft_code: 'AC-1001', aircraft_model: 'Falcon-A', mission_type: '运输', takeoff_at: '2026-02-18 09:20:00', landing_at: '2026-02-18 11:50:00', duration_minutes: 150, remarks: '更换右发后验证飞行' },
  { mission_no: 'MSN-WS-101', aircraft_code: 'AC-1002', aircraft_model: 'WingScout-UAV', mission_type: '巡逻', takeoff_at: '2026-01-10 08:20:00', landing_at: '2026-01-10 09:05:00', duration_minutes: 45, remarks: '边界巡逻' },
  { mission_no: 'MSN-WS-102', aircraft_code: 'AC-1002', aircraft_model: 'WingScout-UAV', mission_type: '测绘', takeoff_at: '2026-02-22 10:00:00', landing_at: '2026-02-22 11:00:00', duration_minutes: 60, remarks: '测绘任务' },
  { mission_no: 'MSN-T1-301', aircraft_code: 'AC-1003', aircraft_model: 'Trainer-T1', mission_type: '训练', takeoff_at: '2026-03-08 09:00:00', landing_at: '2026-03-08 10:06:00', duration_minutes: 66, remarks: '起落架测试飞行' },
]

const retirementRecords = [
  { retired_at: '2026-01-15 09:15:00', component_code: 'CMP-RAD-RET-001', model_code: 'RAD-A1', retirement_reason: '风洞罩体破损且修复失败', approved_by_name: '陈静', remarks: '批准退役，用于拦截演示' },
]

// ==================== 模拟 API ====================

function delay(ms = 200) {
  return new Promise(resolve => setTimeout(resolve, ms))
}

export async function fetchDashboardData() {
  await delay()
  const statusCount = {}
  components.forEach(c => {
    statusCount[c.current_status] = (statusCount[c.current_status] || 0) + 1
  })
  const statusRows = Object.entries(statusCount).map(([k, v]) => ({ current_status: k, cnt: v }))

  const aircraftRows = aircraftList.map(a => {
    const count = activeInstallations.filter(i => i.aircraft_code === a.aircraft_code).length
    return { ...a, installed_component_count: count }
  })

  const recentEvents = [
    { event_time: '2026-03-18 10:30', event_text: '维修工单 WO-1003 / CMP-NAV-001' },
    { event_time: '2026-03-15 16:00', event_text: '维修完成 WO-1002 / CMP-BAT-001' },
    { event_time: '2026-03-10 09:30', event_text: '安装 CMP-BAT-002 -> AC-1002/BELLY' },
    { event_time: '2026-03-08 09:00', event_text: '飞行任务 MSN-T1-301 / AC-1003' },
    { event_time: '2026-03-01 09:00', event_text: '安装 CMP-GEAR-001 -> AC-1003/FRONT_GEAR' },
    { event_time: '2026-02-20 17:30', event_text: '维修完成 WO-1001 / CMP-ENG-002' },
    { event_time: '2026-02-10 10:00', event_text: '安装 CMP-ENG-003 -> AC-1001/RIGHT_ENGINE' },
    { event_time: '2026-02-01 14:00', event_text: '安装 CMP-RAD-001 -> AC-1001/NOSE' },
    { event_time: '2026-01-15 09:15', event_text: '退役 CMP-RAD-RET-001' },
    { event_time: '2026-01-05 09:00', event_text: '安装 CMP-ENG-001 -> AC-1001/LEFT_ENGINE' },
  ]

  return {
    stats: {
      aircraft_count: aircraftList.length,
      component_count: components.length,
      active_installations: activeInstallations.length,
      maintenance_open: maintenanceRecords.filter(m => m.result_status === 'in_progress').length,
      retired_count: components.filter(c => c.current_status === 'retired').length,
    },
    status_rows: statusRows,
    aircraft_rows: aircraftRows,
    recent_events: recentEvents,
  }
}

export async function fetchComponents(search = '', status = '') {
  await delay()
  let result = [...components]
  if (search) {
    const s = search.toLowerCase()
    result = result.filter(c =>
      c.component_code.toLowerCase().includes(s) ||
      c.model_code.toLowerCase().includes(s) ||
      c.model_name.toLowerCase().includes(s)
    )
  }
  if (status) result = result.filter(c => c.current_status === status)
  return result
}

export async function fetchReferenceData() {
  await delay()
  return {
    operators,
    aircraft: aircraftList.filter(a => a.service_status !== 'retired'),
    models,
    install_candidates: components.filter(c => ['available', 'repaired'].includes(c.current_status)),
    installed_components: components.filter(c => c.current_status === 'installed'),
    maintainable_components: components.filter(c => ['available', 'repaired', 'damaged'].includes(c.current_status)),
    retirable_components: components.filter(c => ['available', 'repaired', 'damaged'].includes(c.current_status)),
    open_workorders: maintenanceRecords.filter(m => m.result_status === 'in_progress'),
    active_location_rows: activeInstallations.map(i => ({
      component_code: i.component_code,
      aircraft_code: i.aircraft_code,
      position_code: i.position_code,
    })),
  }
}

export async function fetchInstallations() { await delay(); return { active: activeInstallations, history: historyInstallations } }
export async function fetchMaintenance() { await delay(); return maintenanceRecords }
export async function fetchFlights() { await delay(); return flightLogs }
export async function fetchRetirements() { await delay(); return retirementRecords }
export async function fetchAircraft() { await delay(); return aircraftList }

export async function performAction(action, payload) {
  await delay(300)
  return { success: true, msg: `${action} 操作成功` }
}

export async function performIllegalAction(action) {
  await delay(300)
  const errors = {
    'retired-install': '错误：退役部件不能再次安装 — 触发器 trg_installation_before_insert 拦截（SQLSTATE 45000）',
    'duplicate-install': '错误：同一部件不能同时存在多条有效安装记录 — 触发器 trg_installation_before_insert 拦截（SQLSTATE 45000）',
    'delete-component': '错误：核心业务数据不允许物理删除 — 触发器 trg_component_no_delete 拦截（SQLSTATE 45000）',
  }
  return { success: false, error: errors[action] || '未知非法操作' }
}

// 生命周期数据
const lifecycleMap = {
  'CMP-ENG-001': {
    component: { component_code: 'CMP-ENG-001', model_code: 'ENG-X1', model_name: '涡扇发动机 X1', category_name: '发动机', batch_no: 'B-24A', serial_no: 'SN-001', manufacture_date: '2024-01-15', current_status: 'installed', total_runtime_hours: 352.5, current_aircraft: 'AC-1001', current_position: 'LEFT_ENGINE' },
    installRows: [{ aircraft_code: 'AC-1001', position_code: 'LEFT_ENGINE', installed_at: '2026-01-05 09:00:00', uninstalled_at: null, install_reason: '初始装机', uninstall_reason: null }],
    maintenanceRows: [],
    retirementRow: null,
    flights: [
      { mission_no: 'MSN-FA-001', aircraft_code: 'AC-1001', mission_type: '运输', takeoff_at: '2026-01-15 08:00:00', landing_at: '2026-01-15 10:00:00', duration_minutes: 120 },
      { mission_no: 'MSN-FA-002', aircraft_code: 'AC-1001', mission_type: '巡检', takeoff_at: '2026-01-28 13:10:00', landing_at: '2026-01-28 14:40:00', duration_minutes: 90 },
      { mission_no: 'MSN-FA-003', aircraft_code: 'AC-1001', mission_type: '运输', takeoff_at: '2026-02-18 09:20:00', landing_at: '2026-02-18 11:50:00', duration_minutes: 150 },
    ],
    flightSummary: { flight_count: 3, flight_hours: 6.0 },
  },
  'CMP-ENG-002': {
    component: { component_code: 'CMP-ENG-002', model_code: 'ENG-X1', model_name: '涡扇发动机 X1', category_name: '发动机', batch_no: 'B-23C', serial_no: 'SN-002', manufacture_date: '2023-08-10', current_status: 'available', total_runtime_hours: 620.0, current_aircraft: null, current_position: null },
    installRows: [{ aircraft_code: 'AC-1001', position_code: 'RIGHT_ENGINE', installed_at: '2025-10-01 08:30:00', uninstalled_at: '2026-02-10 10:00:00', install_reason: '初始装机', uninstall_reason: '达到维修阈值，执行替换' }],
    maintenanceRows: [{ work_order_no: 'WO-1001', maintenance_type: 'repair', start_time: '2026-02-11 09:00:00', end_time: '2026-02-20 17:30:00', result_status: 'repair_success', notes: '更换密封件并通过台架测试' }],
    retirementRow: null,
    flights: [],
    flightSummary: { flight_count: 0, flight_hours: 0 },
  },
  'CMP-RAD-RET-001': {
    component: { component_code: 'CMP-RAD-RET-001', model_code: 'RAD-A1', model_name: '机头雷达 A1', category_name: '雷达', batch_no: 'B-R22X', serial_no: 'SN-R999', manufacture_date: '2022-05-18', current_status: 'retired', total_runtime_hours: 890.0, current_aircraft: null, current_position: null },
    installRows: [
      { aircraft_code: 'AC-1002', position_code: 'SENSOR_BAY', installed_at: '2025-09-15 10:00:00', uninstalled_at: '2025-12-01 14:30:00', install_reason: '历史装机', uninstall_reason: '故障拆卸送修' },
    ],
    maintenanceRows: [{ work_order_no: 'WO-9001', maintenance_type: 'repair', start_time: '2025-12-02 09:00:00', end_time: '2025-12-10 16:40:00', result_status: 'repair_failed', notes: '不可修复，建议退役' }],
    retirementRow: { retired_at: '2026-01-15 09:15:00', retirement_reason: '风洞罩体破损且修复失败', approved_by_name: '陈静', remarks: '批准退役' },
    flights: [],
    flightSummary: { flight_count: 0, flight_hours: 0 },
  },
}

export async function fetchLifecycle(componentCode) {
  await delay(500)
  const data = lifecycleMap[componentCode]
  return { data: data || null }
}

// 状态映射
export const statusMap = {
  available: '可用',
  installed: '已安装',
  maintenance: '维修中',
  repaired: '已修复',
  damaged: '已损坏',
  retired: '已退役',
}

export const statusColors = {
  available: '#52c41a',
  installed: '#1890ff',
  maintenance: '#faad14',
  repaired: '#13c2c2',
  damaged: '#ff4d4f',
  retired: '#8c8c8c',
}
