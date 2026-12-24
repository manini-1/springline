// Stands in for the server with a made-up day, so that the real app can be looked at without
// anyone's own numbers: node scripts/sample-server.mjs FOLDER PORT ['{"out":true}']
import { execFileSync } from 'node:child_process'
import { mkdirSync, writeFileSync } from 'node:fs'
import { createServer } from 'node:http'

const [folder, port, pose = '{}'] = process.argv.slice(2)
mkdirSync(folder, { recursive: true, mode: 0o700 })
writeFileSync(`${folder}/client-token`, 'sample', { mode: 0o600 })
const more = JSON.parse(pose)
const generator = new URL('../shots/sample.mjs', import.meta.url).pathname
const kept = new Map()
const sample = (ask) => {
  const key = JSON.stringify({ ...more, ...ask })
  if (!kept.has(key)) {
    const env = { ...process.env, LIVE: '1' }
    kept.set(key, JSON.parse(execFileSync('node', [generator, key], { env })))
  }
  return kept.get(key)
}
const state = sample({})
const settings = state.settings
const streams = new Set()
const changed = () => streams.forEach((s) => s.write('event: changed\ndata: {}\n\n'))

createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x')
  let body = ''
  for await (const part of req) body += part
  // For check-window.py, which looks at what the app asks for.
  console.log(`${req.method} ${req.url} ${body}`.trim())
  const send = (value) => {
    res.writeHead(value === undefined ? 204 : 200, { 'content-type': 'application/json' })
    res.end(value === undefined ? undefined : JSON.stringify(value))
  }
  const [, , what, id] = url.pathname.split('/')
  switch (what) {
    case 'now': return send(state.now)
    case 'usage': {
      const from = Number(url.searchParams.get('from')), today = new Date().setHours(0, 0, 0, 0) / 1000
      const days = from === 0 ? 0 : Math.round((today - from) / 86400) + 1
      return send(sample({ days, by: url.searchParams.get('by') }).usage)
    }
    case 'settings':
      if (req.method === 'PUT') { Object.assign(settings, JSON.parse(body)); changed() }
      return send(settings)
    case 'refresh':
      state.now.asking = true
      changed()
      setTimeout(() => { state.now.asking = false; changed() }, 1500)
      return send()
    case 'stream':
      res.writeHead(200, { 'content-type': 'text/event-stream' })
      res.write(': hello\n\n')
      streams.add(res)
      req.on('close', () => streams.delete(res))
      return
    case 'sources':
      if (id) Object.assign(state.sources.find((s) => s.id === id), { enabled: JSON.parse(body).enabled })
      return send(state.sources)
    case 'connect':
      return send({ id, file: '~/.agent/settings.json', text: '{\n  "statusLine": "headroom statusline"\n}\n' })
  }
  res.writeHead(404).end()
}).listen(Number(port), '127.0.0.1')
