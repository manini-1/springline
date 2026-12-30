// Cloudflare sends static files only whole. A browser asks for a film in parts, so that it can skip through it
// before all of it is there, and Cloudflare names Safari as one that may need them. This cuts the part out.
// Everything else on the site is served without any code.
export default {
  async fetch(request, env) {
    const whole = await env.ASSETS.fetch(new Request(request.url, { method: request.method }))
    if (whole.status !== 200) return whole
    const headers = new Headers(whole.headers)
    headers.set('Accept-Ranges', 'bytes')
    const asked = /^bytes=(\d*)-(\d*)$/.exec(request.headers.get('Range') ?? '')
    if (!asked || (!asked[1] && !asked[2]) || request.method !== 'GET') return new Response(whole.body, { headers })

    const file = await whole.arrayBuffer()
    const size = file.byteLength
    const from = asked[1] ? Number(asked[1]) : Math.max(0, size - Number(asked[2]))
    const to = asked[1] && asked[2] ? Math.min(Number(asked[2]), size - 1) : size - 1
    if (from > to) return new Response(null, { status: 416, headers: { 'Content-Range': `bytes */${size}` } })
    headers.set('Content-Range', `bytes ${from}-${to}/${size}`)
    return new Response(new Uint8Array(file, from, to - from + 1), { status: 206, headers })
  },
}
