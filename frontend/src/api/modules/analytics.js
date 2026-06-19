import { get } from '../client'
import { DEFAULT_AS_OF_TIME } from '../config'

export function getModelMaintenanceStats() {
  return get('/api/v1/analytics/maintenance/models')
}

export function getMaintenanceIntervals(params = {}) {
  return get('/api/v1/analytics/maintenance/intervals', params)
}

export function getReplacements() {
  return get('/api/v1/analytics/replacements')
}

export function getRetirements(params = {}) {
  return get('/api/v1/analytics/retirements', {
    as_of_time: DEFAULT_AS_OF_TIME,
    ...params,
  })
}

export function getOperators() {
  return get('/api/v1/analytics/operators')
}
