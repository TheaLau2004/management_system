import { get } from '../client'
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
