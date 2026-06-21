import { get, post } from '../client'

export function listFlightLogs(params = {}) {
  return get('/api/v1/flights', params)
}

export function createFlightLog(payload) {
  return post('/api/v1/flights', payload)
}
