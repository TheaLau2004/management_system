import { post } from '../client'

export function installComponent(payload) {
  return post('/api/v1/operations/install', payload)
}

export function removeComponent(payload) {
  return post('/api/v1/operations/remove', payload)
}

export function replaceComponent(payload) {
  return post('/api/v1/operations/replace', payload)
}

export function retireComponent(payload) {
  return post('/api/v1/operations/retire', payload)
}
