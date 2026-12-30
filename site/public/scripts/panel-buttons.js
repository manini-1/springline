// The three buttons at the bottom of every panel, on the page and in the menu bar.
import { chooseNextLook } from './looks/index.js'
import { redrawPopup, togglePopup } from './menu-bar.js'
import { byId } from './page.js'
import { showOnStage } from './stage.js'

addEventListener('click', (event) => {
  const button = event.target.closest('[data-does]')
  if (!button) return
  const { does } = button.dataset
  const isInPopup = button.closest('#popup') !== null

  if (does === 'open-app') {
    if (isInPopup) togglePopup(false)
    byId('year').scrollIntoView()
    return
  }
  if (does === 'next-look') chooseNextLook()
  if (does === 'next-look' || !isInPopup) showOnStage()
  if (isInPopup) redrawPopup()

  // The panel was drawn anew, so the focus goes to the same button in the new one.
  const panel = byId(isInPopup ? 'popup' : 'stage')
  panel.querySelector(`[data-does="${does}"]`).focus({ preventScroll: true })
})
