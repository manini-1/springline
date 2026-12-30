// Companion: soft little friends who tell you when they are tired.
import { agentIcon, countUp, footer } from './parts.js'
import { sample, shortHeadline } from './sample.js'

// Drawn from back to front. No friend is a perfect circle.
const friends = [
  {
    agent: 0,
    x: 47,
    y: 54,
    width: 120,
    height: 116,
    color: '#8eafed',
    ink: '#101f45',
    shape: '49% 51% 50% 50%/52% 49% 51% 48%',
  },
  {
    agent: 1,
    x: 172,
    y: 33,
    width: 130,
    height: 125,
    color: '#ea9b7a',
    ink: '#3d1206',
    shape: '53% 47% 48% 52%/50% 48% 52% 50%',
  },
  {
    agent: 3,
    x: 22,
    y: 178,
    width: 138,
    height: 131,
    color: '#f0cb6f',
    ink: '#33270a',
    shape: '48% 52% 52% 48%/52% 52% 48% 48%',
  },
  {
    agent: 2,
    x: 179,
    y: 164,
    width: 132,
    height: 137,
    color: '#7ed1be',
    ink: '#0b3029',
    shape: '52% 48% 47% 53%/54% 52% 48% 46%',
  },
  {
    agent: 4,
    x: 104,
    y: 294,
    width: 140,
    height: 133,
    color: '#da76ac',
    ink: '#33051e',
    shape: '50% 50% 48% 52%/52% 54% 46% 48%',
  },
]

function drawFriend({ agent, x, y, width, height, color, ink, shape }, i) {
  const { name, tightest } = sample[agent]
  const place = `left:${x}px;top:${y}px;width:${width}px;height:${height}px`
  return `
    <div class="friend-shadow" style="left:${x + 2}px;top:${y + height - 12}px;width:${width + 8}px"></div>
    <button type="button" class="friend" aria-label="${name}, ${tightest.left}% left" style="--order:${i};--color:${color};--ink:${ink};${place};border-radius:${shape}">
      ${agentIcon(agent, 29, 'border-radius:6px')}
      <b>${countUp(tightest.left)}<small> left</small></b>
      <span>${tightest.runsOut ? 'Runs out' : 'Resets'} in ${tightest.wait}<br>${tightest.name}</span>
    </button>`
}

export const companion = {
  name: 'Companion',
  words: 'Soft little friends who tell you when they are tired.',
  width: () => 340,
  draw: () => `
    <div class="look-companion">
      <header>Codex could use a break.<small>${shortHeadline}</small></header>
      <div style="position:relative;height:462px">${friends.map(drawFriend).join('')}</div>
      ${footer}
    </div>`,
}
