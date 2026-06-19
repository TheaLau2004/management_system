import { get } from '../client'

export function getHealth() {
  return get('/api/v1/health')
}
