import { get, post } from '../client'
import { DEFAULT_AS_OF_TIME } from '../config'

export function listComponents(params = {}) {
  return get('/api/v1/components', params)
}

export async function loadComponentOptions({ maxItems = 500 } = {}) {
  const pageSize = 100
  const rows = []
  let page = 1
  let total = 0

  do {
    const response = await listComponents({ page, page_size: pageSize })
    const pageRows = response.data || []
    total = Number(response.meta?.total ?? pageRows.length)
    rows.push(...pageRows)
    if (pageRows.length < pageSize) break
    page += 1
  } while (rows.length < Math.min(total, maxItems))

  const uniqueRows = new Map()
  for (const row of rows.slice(0, maxItems)) uniqueRows.set(row.component_no, row)
  const options = [...uniqueRows.values()].sort((left, right) => left.component_no.localeCompare(right.component_no))
  return { options, total, truncated: total > options.length }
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

export function getComponentTimelineRange(componentNo, params) {
  return get(`/api/v1/components/${encodeURIComponent(componentNo)}/timeline-range`, params)
}
