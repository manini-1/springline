// Air: balloons on strings. The higher one floats, the more room is left.
import { agents } from '../agents.js'
import { countUp, fliesHere, footer } from './parts.js'
import { headline, sample, shortHeadline } from './sample.js'

const GROUND = 292
const PER_PERCENT = 1.6
const WIDE = 517

/** A string that isn't pulled up lies in a coil on the ground: the lower the balloon, the more. */
function stringPath(height, side, percentLeft) {
  let path = `M0 ${-height}C${-side * 3} ${-height * 0.72} ${side * 2} ${-height * 0.62} ${side * 8} ${-height * 0.42}`
  path += `S${side * 18} ${-height * 0.12} ${side * 15} -1`
  const turns = 0.25 + (1 - percentLeft / 70) * 2.6
  const points = Math.round(turns * 24)
  for (let i = 1; i <= points; i++) {
    const angle = (i / 24) * 2 * Math.PI
    const radius = 13 * (1 - (i / points) * 0.5)
    const x = side * (2 + radius * Math.cos(angle))
    const y = radius * 0.27 * Math.sin(angle)
    path += `L${x.toFixed(1)} ${y.toFixed(1)}`
  }
  return path
}

function balloon(i, x, isWide) {
  const { color, ink, letter } = agents[i]
  const { left, even } = sample[i].tightest
  const height = left * PER_PERCENT
  const evenAt = GROUND - even * PER_PERCENT - 21
  const evenMark = isWide ? `M-40 ${evenAt}h9M31 ${evenAt}h9` : `M-33 ${evenAt}h7M26 ${evenAt}h7`
  const side = i % 2 ? -1 : 1
  return `
    <g transform="translate(${x} 0)" style="--order:${i}">
      <path d="${evenMark}" stroke="light-dark(#8e97ad,#c3c8d6)" stroke-width="1.6"/>
      <g transform="translate(0 ${GROUND})">
        <path class="string-grows" d="${stringPath(height, side, left)}" fill="none" stroke="${color}" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
      </g>
      <g class="floats-up" style="--height:${height}px">
        <g ${fliesHere(i)}>
          <rect x="-21" y="${250 - height}" width="42" height="42" rx="7.5" fill="${color}"/>
          <text y="${279.5 - height}" font-size="24" font-weight="600" fill="${ink}">${letter}</text>
        </g>
        <text y="${243 - height}" fill="var(--air-ink)" font-size="16.5" font-weight="600">${countUp(left, 'tspan')}<tspan font-size="12" font-weight="400"> left</tspan></text>
      </g>
    </g>`
}

function caption({ name, tightest }, i, isWide) {
  const lead = isWide ? (tightest.runsOut ? 'Runs out in ' : 'Resets in ') : 'in '
  return `
    <div class="drops-in" style="--order:${i};white-space:nowrap">
      <b style="font-size:${isWide ? 13 : 12}px;font-weight:600;color:var(--panel-ink)">${isWide ? name : name.split(' ')[0]}</b><br>${tightest.name}<br>
      <span class="${tightest.runsOut ? 'warning' : ''}">${lead}${tightest.wait}</span>
    </div>`
}

export const air = {
  name: 'Air',
  words: 'Balloons on strings. The higher, the more room.',
  width: (available) => (available < WIDE ? Math.min(available, 380) : WIDE),
  draw(width) {
    const isWide = width > 480
    const column = width / 5
    // On the wide panel the outer balloons stand a little further in.
    const middle = (i) => column * (i + 0.5) + (isWide ? (3 - i) * 1.5 : 0)
    return `
      <div class="look-air">
        <header>${isWide ? headline : shortHeadline}<small>The others have plenty of room.</small></header>
        <svg viewBox="0 0 ${width} ${GROUND}" width="${width}" height="300" style="position:absolute;top:0;overflow:visible">
          <defs><radialGradient id="ember"><stop stop-color="light-dark(#f0a04b55,#e8862fb0)"/><stop offset="1" stop-color="#e8862f00"/></radialGradient></defs>
          <ellipse cx="${middle(0)}" cy="${GROUND}" rx="46" ry="12" fill="url(#ember)"/>
          ${agents.map((_, i) => balloon(i, middle(i), isWide)).join('')}
        </svg>
      </div>
      <div class="air-captions" style="font-size:${isWide ? 11.5 : 11}px">${sample.map((agent, i) => caption(agent, i, isWide)).join('')}</div>
      ${footer}`
  },
}
