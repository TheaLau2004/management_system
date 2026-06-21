import { get, post } from '../client'
import { DEFAULT_AS_OF_TIME } from '../config'

export function listComponents(params = {}) {
  return get('/api/v1/components', params)
}

export function createComponent(payload) {
  return post('/api/v1/components', payload)
}

export function getComponent(componentNo) {
  return get(`/api/v1/components/${encodeURIComponent(componentNo)}`)
}

export function getComponentLifecycle(componentNo, params = {}) {
  return get(`/api/v1/components/${encodeURIComponent(componentNo)}/lifecycle`, {
    as_of_time: DEFAULT_AS_OF_TIME,
    ...params,
  })
}
