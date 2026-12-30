// Pieces that several looks are drawn with.
import { agents } from '../agents.js'

/** The first agent's icon is the one that flies out of the menu bar into the panel. */
export const fliesHere = (agent) => (agent === 0 ? 'data-flies' : '')

export function agentIcon(agent, size = 28, style = '') {
  const { color, ink, letter } = agents[agent]
  const look = `background:${color};color:${ink};width:${size}px;height:${size}px;font-size:${size * 0.57}px;${style}`
  return `<span class="agent-icon" ${fliesHere(agent)} style="${look}">${letter}</span>`
}

/** Numbers marked like this count up from zero when a panel opens. */
export const countUp = (value, tag = 'span') => `<${tag} data-count="${value}">${value}</${tag}>%`

const lineIcon = (paths) =>
  `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths}</svg>`

const roundArrow = lineIcon('<path d="M19.5 13A7.5 7.5 0 1 1 12 5.5h1.5"/><path d="M11 2.4l3.2 3.1L11 8.6"/>')
const gear = lineIcon(
  '<circle cx="12" cy="12" r="3"/><path d="M12 3l1.3 2.6 2.8-.9 1.1 2.1 2.1 1.1-.9 2.8L21 12l-2.6 1.3.9 2.8-2.1 1.1-1.1 2.1-2.8-.9L12 21l-1.3-2.6-2.8.9-1.1-2.1-2.1-1.1.9-2.8L3 12l2.6-1.3-.9-2.8 2.1-1.1 1.1-2.1 2.8.9z"/>',
)

/** What the three buttons do is in panel-buttons.js. */
export const footer = `
  <footer>
    <button type="button" class="open-app" data-does="open-app">Open Springline</button>
    <span>Updated 40 sec ago<br>Next check in 4 min</span>
    <button type="button" class="replay" data-does="replay" aria-label="Play it again">${roundArrow}</button>
    <button type="button" data-does="next-look" aria-label="Next look">${gear}</button>
  </footer>`
