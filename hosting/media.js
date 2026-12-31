// 動画と曲を、求められた範囲だけ切り出して返す（通す場所は wrangler.jsonc）。
// Cloudflare は置いたファイルを丸ごとしか返さず、Safari はそれでは再生できない
export default {
  async fetch(request, env) {
    const whole = await env.ASSETS.fetch(request)
    if (whole.status !== 200) return whole

    const headers = new Headers(whole.headers)
    headers.set('Accept-Ranges', 'bytes')
    headers.set('Cache-Control', 'public, max-age=86400')

    const range = /^bytes=(\d*)-(\d*)$/.exec(request.headers.get('Range') ?? '')
    const known = request.headers.get('If-Range')
    const isStale = known !== null && known !== headers.get('ETag')
    if (request.method !== 'GET' || !range || range[0] === 'bytes=-' || isStale) {
      return new Response(whole.body, { headers })
    }

    const bytes = await whole.arrayBuffer()
    const size = bytes.byteLength
    // 「bytes=-500」は、終わりの500バイト
    const start = range[1] === '' ? Math.max(size - Number(range[2]), 0) : Number(range[1])
    const end = range[1] === '' || range[2] === '' ? size - 1 : Math.min(Number(range[2]), size - 1)
    if (start > end) {
      headers.set('Content-Range', `bytes */${size}`)
      headers.delete('Content-Length')
      return new Response(null, { status: 416, headers })
    }

    headers.set('Content-Range', `bytes ${start}-${end}/${size}`)
    headers.set('Content-Length', String(end - start + 1))
    return new Response(bytes.slice(start, end + 1), { status: 206, headers })
  }
}
