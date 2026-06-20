import { post } from '../client'

export function installComponent(payload) {
  return post('/api/v1/operations/install', payload)
}
