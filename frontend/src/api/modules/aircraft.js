import { get } from '../client'
import { DEFAULT_AS_OF_TIME } from '../config'

export function listAircraft(params = {}) {
  return get('/api/v1/aircraft', params)
}

export function getAircraftAssembly(aircraftNo, params = {}) {
  return get(`/api/v1/aircraft/${encodeURIComponent(aircraftNo)}/assembly`, {
    as_of_time: DEFAULT_AS_OF_TIME,
    ...params,
  })
}
