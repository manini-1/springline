// The sample day from the design's prototype, in the server's own format.
//
//     node sample.mjs '{"screen":"tokens","days":30}' > pose.json
//
// With LIVE set, all times lie around the real now, for scripts/sample-server.mjs.
const H = 3600, D = 24 * H
const ask = { screen: 'limits', days: 7, by: 'agent', ...JSON.parse(process.argv[2] ?? '{}') }
const real = new Date()
const date = (d, h = 0, m = 0, mo = 11, y = 2026) =>
  process.env.LIVE ? new Date(real.getFullYear() + y - 2026, real.getMonth() + mo - 11, real.getDate() + d - 23, h, m) : new Date(y, mo, d, h, m)
const NOW = process.env.LIVE ? Math.floor(real / 1000) : date(23, 14, 20) / 1000
// The limits' windows keep their distance from now.
const at = (...a) => date(...a) / 1000 + (process.env.LIVE ? NOW - date(23, 14, 20) / 1000 : 0)
const midnight = (d) => date(d) / 1000

const plan = (id, name, plan, origin, ago, ...limits) => ({ id, name, plan, origin, read_at: NOW - ago, error: '', limits })
const plans = [
  plan('codex', 'Codex', 'ChatGPT Plus', 'asked', 40, ['five_hour', at(23, 12), at(23, 17), 82], ['weekly', at(21, 10), at(28, 10), 27]),
  plan('claude', 'Claude', 'Max', 'asked', 240, ['five_hour', at(23, 11), at(23, 16), 38], ['weekly', at(18, 9), at(25, 9), 61]),
  plan('go', 'OpenCode Go', '', 'asked', 120, ['five_hour', at(23, 13, 5), at(23, 18, 5), 12], ['weekly', at(21, 2), at(28, 2), 30], ['monthly', at(6), at(6, 0, 0, 0, 2027), 41]),
  plan('agy', 'Antigravity', 'Google AI Pro', 'asked', 540, ['five_hour', at(23, 12, 40), at(23, 17, 40), 24, 'gemini'], ['weekly', at(20, 8), at(27, 8), 35, 'gemini'], ['five_hour', at(23, 13, 30), at(23, 18, 30), 15, '3p'], ['weekly', at(20, 8), at(27, 8), 41, '3p']),
]

if (ask.long) { plans[2].name = 'OpenCode Go for Teams'; plans[2].plan = 'Business plan with extra usage'; plans[3].plan = 'Google AI Ultra for Business' }

let seed = 7
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647
const recs = []
for (let d = 29; d >= 0; d--) {
  const wk = date(23 - d).getDay(), q = wk === 5 ? 0.25 : wk === 6 ? 0.6 : 1
  for (let h = 8; h < 24; h++) {
    if (d === 0 && h > 14) break
    ;[0.82, 0.5, 0.3, 0.28].forEach((p, a) => {
      if (rnd() > p * q + 0.08) return
      const sz = [1.5, 1.15, 0.8, 0.65][a] * (0.35 + rnd() * 1.3) * (d < 9 ? 1.25 : 1)
      const m = a === 0 ? (rnd() < 0.62 ? 0 : 4) : a === 1 ? 1 : a === 2 ? 2 : rnd() < 0.8 ? 3 : 4, r = rnd()
      recs.push({ d, h, agent: a, model: m, project: r < 0.42 ? 0 : r < 0.72 ? 1 : r < 0.92 ? 2 : 3, sum: { fresh: sz * 62e3, output: sz * 31e3, cache_write: sz * 88e3, cache_read: sz * 1.35e6 } })
    })
  }
}

if (ask.asking) Object.assign(plans[3], { limits: [], error: "agy isn't signed in. Run agy in a terminal to sign in" })
if (ask.down) for (const p of plans) p.read_at = at(23, 13, 52)
for (const p of plans) p.limits = p.limits.map(([kind, starts_at, resets_at, used, pool = ''], i) => {
  if (ask.out && p.id === 'codex') used = [100, 30][i]
  const past = NOW - starts_at, elapsed = past / (resets_at - starts_at)
  const dry = used >= 100 ? NOW : elapsed < 0.1 ? null : starts_at + (past * 100) / used
  const early = dry && dry < resets_at
  seed = p.id.length * 97 + used
  const steps = [0]
  for (let k = 0; k < 14; k++) steps.push(steps[k] + 0.25 + rnd() * 1.5)
  return {
    id: `${p.id}.${pool}.${kind}`, kind, pool, used, state: used >= 100 ? 'Out' : early || used >= 95 ? 'Low' : 'Fine', read_at: p.read_at, starts_at, resets_at,
    dry_at: used < 100 && early ? Math.round(dry) : null, at_reset: used >= 100 || early ? null : used / elapsed, elapsed,
    points: steps.map((q, k) => ({ at: Math.round(starts_at + (past * k) / 14), used: (q / steps[14]) * used })),
  }
})

const names = {
  agent: ['claude', 'codex', 'go', 'agy'], model: ['Claude Opus', 'GPT', 'Open models', 'Gemini', 'Claude Sonnet'], project: ['storefront', 'mobile-app', 'billing-api', 'scripts'],
}[ask.by]
if (ask.long && ask.by === 'project') names[0] = 'customer-storefront-checkout-experiments-2026'
if (ask.long && ask.by === 'model') names[2] = 'Open models through a self-hosted gateway'
const none = () => ({ fresh: 0, cache_write: 0, output: 0, cache_read: 0 })
const n = ask.days === 1 ? 15 : ask.days || 54
const cells = names.map(() => Array.from({ length: n }, none)), sums = names.map(none)
if (ask.days === 0) for (let k = 0; k < n; k++) names.forEach((_, a) => {
  if (k < [26, 7, 0, 23][a]) return
  const sz = (0.3 + rnd()) * [30, 24, 12, 8][a]
  for (const [f, q] of [['fresh', 62e3], ['output', 31e3], ['cache_write', 88e3], ['cache_read', 1.35e6]]) { cells[a][k][f] += sz * q; sums[a][f] += sz * q }
})
else for (const r of recs) {
  const k = ask.days === 1 ? (r.d === 0 ? r.h : -1) : n - 1 - r.d
  if (k < 0 || k >= n) continue
  for (const f in r.sum) { cells[r[ask.by]][k][f] += r.sum[f]; sums[r[ask.by]][f] += r.sum[f] }
}
for (const t of [...cells.flat(), ...sums]) for (const f in t) t[f] = Math.round(t[f])
const buckets = Array.from({ length: n }, (_, i) => ask.days === 1 ? date(23, i) / 1000 : ask.days === 0 ? midnight(21 - 7 * (n - 1 - i)) : midnight(23 - (n - 1 - i)))

const source = (id, name, ago, limits = 'official', tokens = 'local') => ({ id, name, enabled: true, found: true, last_seen: NOW - ago, last_limits: null, last_tokens: null, limits, tokens, error: '', first: at(16, 9, 0, { claude: 5, codex: 1, go: -1, agy: 4 }[id]), left: ask.reading ? 412 : 0, sealed: id === 'agy' ? 26 : 0, has_key: false })
console.log(JSON.stringify({
  at: NOW, offset: -date(23).getTimezoneOffset() * 60, settings: { alert_dry: true, alert_near: true, alert_back: true, level: 80, tray: 'tight', appearance: 'auto', setup: !ask.first },
  sources: [source('claude', 'Claude', 240), source('codex', 'Codex', 40), source('go', 'OpenCode Go', 120), source('agy', 'Antigravity', 540, 'none')],
  now: { at: NOW, setup: !ask.first, asking: !!ask.asking, plans }, open: 'auto',
  usage: { from: buckets[0], to: NOW, by: ask.by, bucket: ask.days === 1 ? 'hour' : ask.days === 0 ? 'week' : 'day', buckets, groups: names.map((key, i) => ({ key, sum: sums[i] })), cells },
  ...Object.fromEntries(Object.entries(ask).filter(([k]) => !['first', 'out', 'asking', 'reading', 'long'].includes(k))),
}))
