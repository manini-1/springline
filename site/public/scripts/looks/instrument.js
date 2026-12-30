// Instrument: a dial from a cockpit. The left needle is the 5-hour limit, the right one the week.
import { agents } from '../agents.js'
import { fliesHere, footer } from './parts.js'
import { headline, sample } from './sample.js'

// Angles in degrees, 0 is straight up. Both scales start at the bottom and end near the top.
const LEFT_SCALE = [-136, -16]
const RIGHT_SCALE = [136, 16]
const ROUND_SCALE = [-136, 136]

const point = (radius, angle) => {
  const radians = (angle * Math.PI) / 180
  return `${(radius * Math.sin(radians)).toFixed(1)} ${(-radius * Math.cos(radians)).toFixed(1)}`
}

const arc = (radius, from, to) => {
  const isLarge = Math.abs(to - from) > 180 ? 1 : 0
  const isClockwise = to > from ? 1 : 0
  return `M${point(radius, from)}A${radius} ${radius} 0 ${isLarge} ${isClockwise} ${point(radius, to)}`
}

const angleAt = ([from, to], percent) => from + ((to - from) * percent) / 100

const stroke = (path, color, width, more = '') =>
  `<path d="${path}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" ${more}/>`

const gauge = (radius, scale, percent, width, color) =>
  stroke(arc(radius, ...scale), 'light-dark(#dcdbd5,#2c2d31)', width) +
  stroke(
    arc(radius, scale[0], angleAt(scale, percent)),
    color,
    width,
    'class="sweeps" pathLength="100" stroke-dasharray="100 100"',
  )

function tickMarks() {
  let path = ''
  for (const scale of [LEFT_SCALE, RIGHT_SCALE]) {
    for (let i = 0; i <= 20; i++) {
      const angle = angleAt(scale, i * 5)
      path += `M${point(90, angle)}L${point(i % 5 === 0 ? 83 : 87, angle)}`
    }
  }
  return `<path d="${path}" stroke="light-dark(#4c4c4c,#e9e8e4)" stroke-width="1.1"/>`
}

const paceMark = (scale, percent) =>
  `<path transform="rotate(${angleAt(scale, percent)}) translate(0 -86)" d="M0 5L-4 -3.5H4Z" fill="light-dark(#1c1c1e,#fff)"/>`

const scaleNumber = (x, y, number) =>
  `<text x="${x}" y="${y}" fill="light-dark(#4c4c4c,#c9c9cc)" font-size="12">${number}</text>`

// One digit of the counter below the hub.
const digit = (x, character, width, height, fontSize) =>
  `<rect x="${x - width / 2}" y="${59 - height / 2}" width="${width}" height="${height}" rx="2.6" fill="light-dark(#1c1c1e,#2b2b2f)"/>
   <text x="${x}" y="${59 + fontSize * 0.36}" font-size="${fontSize}" fill="#fff">${character}</text>`

const needle = (scale, percent, shape, color, swingsFrom) =>
  `<g class="needle" style="--from:${swingsFrom}deg"><path d="${shape}" fill="${color}" transform="rotate(${angleAt(scale, percent)})"/></g>`

const warningSign = `
  <g transform="translate(-34 76) scale(.75)">
    <path d="M0-5.5L5.6 4.5H-5.6Z" fill="var(--warning)" stroke="var(--warning)" stroke-width="1.6" stroke-linejoin="round"/>
    <path d="M0-2.4V1.2M0 3.1V3.2" stroke="light-dark(#fff,#1c1c1a)" stroke-width="1.3" stroke-linecap="round"/>
  </g>`

const label = (x, y, text, style = 'fill="var(--panel-soft)"') =>
  `<text x="${x}" y="${y}" font-size="11.5" ${style}>${text}</text>`

const bigDial = `
  <svg viewBox="-170 -115 340 218" width="340" height="218" style="filter:drop-shadow(0 5px 7px #0003)">
    <defs><linearGradient id="rim" x1="0" y1="0" x2="0" y2="1"><stop stop-color="light-dark(#fff,#91929b)"/><stop offset="1" stop-color="light-dark(#a9a9ac,#5d5e66)"/></linearGradient></defs>
    <circle r="98" fill="url(#rim)"/>
    <circle r="92.5" fill="light-dark(#fefefc,#15161a)" stroke="light-dark(#a9a9ac,#3a3b41)" stroke-width="1.5"/>
    ${tickMarks()}
    ${paceMark(LEFT_SCALE, 53)}${paceMark(RIGHT_SCALE, 69)}
    ${gauge(74, LEFT_SCALE, 18, 9, 'light-dark(#e99f48,#e49e44)')}
    ${stroke(arc(74, -134, -118), '#fff', 2, 'opacity=".6"')}
    ${gauge(74, RIGHT_SCALE, 73, 5, 'var(--codex)')}
    ${scaleNumber(0, -58, 100)}${scaleNumber(-57, -9, 50)}${scaleNumber(57, -9, 50)}${scaleNumber(-54, 70, 0)}${scaleNumber(54, 70, 0)}
    ${needle(LEFT_SCALE, 18, 'M-3 0L0 -76L3 0Z', '#e2622c', -22)}
    ${needle(RIGHT_SCALE, 73, 'M-2.4 0L0 -74L2.4 0Z', 'light-dark(#1c1c1e,#fff)', 88)}
    <circle r="22.5" fill="url(#rim)"/>
    <g ${fliesHere(0)}><rect x="-15.5" y="-15.5" width="31" height="31" rx="5" fill="var(--codex)"/><text y="6.6" font-size="19" font-weight="600" fill="#fff">C</text></g>
    ${label(-23, 43, '5-hour', 'font-weight="600" fill="var(--panel-ink)"')}${label(23, 43, 'Weekly')}
    ${digit(-38.5, 1, 13, 19, 14)}${digit(-23, 8, 13, 19, 14)}${digit(-7.5, '%', 13, 19, 10)}
    ${digit(10, 7, 11, 16, 12)}${digit(23, 3, 11, 16, 12)}${digit(36, '%', 11, 16, 8.5)}
    ${label(-15, 80, 'left')}${warningSign}${label(23, 80, 'left')}
  </svg>`

/** One limit gets the whole circle and a needle, two share it like on the big dial. */
function smallDial(agent, first, second) {
  const { color, ink, letter } = agents[agent]
  const gauges =
    second === undefined
      ? gauge(18, ROUND_SCALE, first, 3, color) +
        needle(ROUND_SCALE, first, 'M-1.2 0L0 -18L1.2 0Z', 'light-dark(#1c1c1e,#fff)', -190)
      : gauge(18, LEFT_SCALE, first, 2.2, color) + gauge(18, RIGHT_SCALE, second, 3, color)
  return `
    <svg viewBox="-25 -25 50 50" width="50" height="50">
      <circle r="23.6" fill="light-dark(#fdfdfb,#141518)" stroke="light-dark(#b9b9b6,#85858c)" stroke-width="1.4"/>
      ${gauges}
      <rect x="-10" y="-10" width="20" height="20" rx="4.5" fill="${color}"/>
      <text y="4" font-size="11.5" font-weight="600" fill="${ink}">${letter}</text>
    </svg>`
}

const others = [
  { agent: 1, percents: [62, 39], lines: ['5-hour: 62% left', 'Weekly: 39% left', 'Resets in 2 days'] },
  { agent: 2, percents: [88, 59], lines: ['5-hour: 88% left', 'Monthly: 59% left', 'Resets in 13 days'] },
  { agent: 3, percents: [85, 59], lines: ['5-hour: 85% left', 'Weekly: 59% left', 'Resets in 4 days'] },
  { agent: 4, percents: [66], lines: ['5-hour', '66% left', 'Resets in 2 hr'] },
]

const otherAgent = ({ agent, percents, lines: [first, tightest, resets] }, i) => `
  <div class="drops-in" style="--order:${i}">
    ${smallDial(agent, ...percents)}
    <p style="padding-top:7px"><b class="agent-name">${sample[agent].name}</b><br>${first}<br><b>${tightest}</b><br>${resets}</p>
  </div>`

export const instrument = {
  name: 'Instrument',
  words: 'A dial from a cockpit, with needles that swing.',
  width: () => 340,
  draw: () => `
    <div class="look-instrument">
      ${bigDial}
      <header>${headline}</header>
      <p class="warning">Codex 5-hour: 18% left. Runs out in 30 min</p>
      <p>Weekly: 73% left. Resets in 5 days</p>
      <div class="small-dials">${others.map(otherAgent).join('')}</div>
      ${footer}
    </div>`,
}
