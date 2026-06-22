import { get, post } from '../client'
import { DEFAULT_AS_OF_TIME } from '../config'

export function listMaintenanceOrders(params = {}) {
  return get('/api/v1/maintenance/orders', params)
}

export function getBacklog(params = {}) {
  return get('/api/v1/maintenance/backlog', {
    as_of_time: DEFAULT_AS_OF_TIME,
    ...params,
  })
}

export function createMaintenanceOrder(payload) {
  return post('/api/v1/operations/maintenance/create', payload)
}

export function startMaintenance(payload) {
  return post('/api/v1/operations/maintenance/start', payload)
}

export function completeMaintenance(payload) {
  return post('/api/v1/operations/maintenance/complete', payload)
}

export function cancelMaintenance(payload) {
  return post('/api/v1/operations/maintenance/cancel', payload)
}
