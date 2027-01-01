import { exports } from 'cloudflare:workers'
import { describe, expect, it } from 'vitest'

describe('ヘルスチェック', () => {
  it('GET /health は 200 と ok を返す', async () => {
    const response = await exports.default.fetch('https://example.com/health')
    expect(response.status).toBe(200)
    expect(await response.json()).toEqual({ status: 'ok' })
  })

  it('ない経路は 404 を返す', async () => {
    const response = await exports.default.fetch('https://example.com/nothing')
    expect(response.status).toBe(404)
  })

  it('POST /health は受け付けず 404 を返す', async () => {
    const response = await exports.default.fetch('https://example.com/health', { method: 'POST' })
    expect(response.status).toBe(404)
  })
})
