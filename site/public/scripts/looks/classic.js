// Classic: every limit on one page, with the exact time it resets.
import { agentIcon, countUp, footer } from './parts.js'
import { headline, sample } from './sample.js'

// The pole of the "runs out" flag stands at the tip of the bar. 74 px is the column of numbers.
const flagPlace = (used) => `left:calc((100% - 74px)*${(used - 0.5) / 100})`

function track({ used, elapsed, runsOut }) {
  const bars = runsOut
    ? `<span class="used" style="width:${elapsed}%"></span>
       <span class="too-fast" style="left:${elapsed}%;width:${used - elapsed}%"></span>`
    : `<span class="used" style="width:${used}%"></span>
       <span class="spare" style="left:${used - 1}%;width:${elapsed - used + 1}%"></span>`
  return `<div class="track">${bars}<span class="pace" style="left:${elapsed}%"></span></div>`
}

const limitRow = (limit, agentName) => `
  <div class="limit">
    <div><span>${agentName ? `<b class="agent-name">${agentName}</b> ` : ''}${limit.name}</span><span>Resets in ${limit.resetsIn}</span></div>
    <div class="limit-bar">${track(limit)}<span class="${limit.runsOut ? 'warning' : ''}"><b>${countUp(limit.used)}</b> used</span></div>
    ${limit.runsOut ? `<div class="flag"><i style="${flagPlace(limit.used)}"></i><span style="${flagPlace(limit.used)}">${limit.runsOut}</span></div>` : ''}
  </div>`

const agentCard = ({ name, limits }, i) => `
  <div class="agent-card drops-in" style="--order:${i + 1}">
    ${agentIcon(i)}
    <div>${limits.map((limit, j) => limitRow(limit, j === 0 && name)).join('')}</div>
  </div>`

export const classic = {
  name: 'Classic',
  words: 'Every limit on one page, with the exact time it resets.',
  width: () => 379,
  draw: () => `
    <header class="drops-in" style="--order:0">${headline}</header>
    ${sample.map(agentCard).join('')}
    ${footer}`,
}
