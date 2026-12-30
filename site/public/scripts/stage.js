// The panel in the middle of the page, with the list of looks beside it. When the look
// changes, the panel changes its shape on two springs instead of being swapped.
import { chooseLook, chosenLook, fillPanel, looks } from './looks/index.js'
import { byId, onWidthChange } from './page.js'
import { createAppSpring } from './springs.js'

const stage = byId('stage')
const picker = byId('look-picker')
let size = null

function drawPicker() {
  picker.innerHTML = looks
    .map(
      ({ name, words }) =>
        `<button type="button" id="look-${name}" data-look="${name}" aria-pressed="${name === chosenLook().name}"><b>${name}</b><span>${words}</span></button>`,
    )
    .join('')
}

export function showOnStage({ atOnce = false } = {}) {
  drawPicker()
  if (!stage.firstChild) stage.innerHTML = '<div class="panel-shell"></div>'
  const shell = stage.firstChild
  const padding = parseFloat(getComputedStyle(stage).paddingLeft) * 2
  const { width, height } = fillPanel(shell, stage.clientWidth - padding)
  if (size && !atOnce) {
    size.width.moveTo(width)
    size.height.moveTo(height)
    return
  }
  size = {
    width: createAppSpring(width, 0.3, 0.84, (now) => (shell.style.width = `${now}px`)),
    height: createAppSpring(height, 0.36, 0.86, (now) => (shell.style.height = `${now}px`)),
  }
}

onWidthChange(stage, () => showOnStage({ atOnce: true }))

picker.onclick = (event) => {
  const name = event.target.closest('button')?.dataset.look
  if (!name) return
  chooseLook(name)
  showOnStage()
  byId(`look-${name}`).focus({ preventScroll: true }) // the old button is gone
}
