// Which look is chosen, and how a panel is filled with it. The panel on the page and the one
// in the menu bar always show the same look.
import { calm, clamp } from '../page.js'
import { air } from './air.js'
import { classic } from './classic.js'
import { companion } from './companion.js'
import { instrument } from './instrument.js'

export const looks = [classic, air, instrument, companion]

let chosen = air
export const chosenLook = () => chosen
export const chooseLook = (name) => {
  chosen = looks.find((look) => look.name === name)
}
export const chooseNextLook = () => {
  chosen = looks[(looks.indexOf(chosen) + 1) % looks.length]
}

/**
 * Draws the chosen look into `shell` and returns its size. A look that is too wide is made
 * smaller, and one that is higher than `highest` scrolls.
 */
export function fillPanel(shell, widest, highest) {
  const width = chosen.width(widest)
  const zoom = Math.min(1, widest / width)
  // The zoom is for all lengths in the style, so the height has to be divided by it.
  const scrolls = highest ? `;max-height:${highest / zoom}px;overflow:auto` : ''
  shell.innerHTML = `<div class="panel" style="width:${width}px;zoom:${zoom}${scrolls}">${chosen.draw(width)}</div>`
  const panel = shell.firstChild
  countNumbersUp(panel)
  return { width: width * zoom, height: panel.getBoundingClientRect().height }
}

function countNumbersUp(panel) {
  const numbers = panel.querySelectorAll('[data-count]')
  if (calm || numbers.length === 0) return
  const start = performance.now()
  const frame = (now) => {
    const progress = clamp((now - start - 150) / 700, 0, 1)
    const eased = 1 - (1 - progress) ** 3
    for (const number of numbers) number.textContent = Math.round(number.dataset.count * eased)
    if (progress < 1) requestAnimationFrame(frame)
  }
  frame(start)
}
