import { API_BASE_URL } from './config'

function buildUrl(path, params = {}) {
  const url = new URL(path, API_BASE_URL)
  Object.entries(params || {}).forEach(([key, value]) => {
    if (value === undefined || value === null || value === '') return
    url.searchParams.set(key, value)
  })
  return url.toString()
}

function normalizeError(error, fallbackStatus = 0) {
  if (error && typeof error === 'object' && 'message' in error) {
    return {
      message: error.message || '接口请求失败',
      error_code: error.error_code || 'REQUEST_FAILED',
      details: error.details ?? null,
      status: error.status ?? fallbackStatus,
    }
  }
  return {
    message: String(error || '接口请求失败'),
    error_code: 'REQUEST_FAILED',
    details: null,
    status: fallbackStatus,
  }
}

function parseResponseText(text) {
  if (!text) return { payload: null, rawText: '' }
  try {
    return { payload: JSON.parse(text), rawText: text }
  } catch {
    return { payload: null, rawText: text }
  }
}

function truncateText(text, maxLength = 300) {
  if (!text) return null
  return text.length > maxLength ? `${text.slice(0, maxLength)}...` : text
}

export async function request(path, options = {}) {
  const { params, body, headers, ...rest } = options
  const requestOptions = {
    ...rest,
    headers: {
      ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
      ...(headers || {}),
    },
  }

  if (body !== undefined) {
    requestOptions.body = JSON.stringify(body)
  }

  let response
  let payload = null
  let rawText = ''
  try {
    response = await fetch(buildUrl(path, params), requestOptions)
    rawText = await response.text()
  } catch (error) {
    throw normalizeError(error)
  }
  ;({ payload, rawText } = parseResponseText(rawText))

  if (!response.ok) {
    const isJsonError = payload && typeof payload === 'object'
    throw normalizeError(
      isJsonError
        ? {
            message: payload.message || `HTTP ${response.status}`,
            error_code: payload.error_code || 'HTTP_ERROR',
            details: payload.details ?? payload,
            status: response.status,
          }
        : {
            message: `HTTP ${response.status}：服务器返回了非 JSON 响应`,
            error_code: 'NON_JSON_RESPONSE',
            details: truncateText(rawText),
            status: response.status,
          },
      response.status,
    )
  }

  if (payload && typeof payload.success === 'boolean') {
    if (!payload.success) {
      throw normalizeError(
        {
          message: payload.message,
          error_code: payload.error_code,
          details: payload.details,
          status: response.status,
        },
        response.status,
      )
    }
    return {
      data: payload.data,
      meta: payload.meta || {},
      message: payload.message || 'ok',
    }
  }

  return {
    data: payload,
    meta: {},
    message: 'ok',
  }
}

export function get(path, params) {
  return request(path, { method: 'GET', params })
}

export function post(path, body) {
  return request(path, { method: 'POST', body })
}
