// The menu bar at the top. Its icon does what the app's icon does: it leaves the bar, becomes
// the character in the panel, and the panel springs out from under it.
import { fillPanel } from './looks/index.js'
import { byId, calm, clamp } from './page.js'
import { appDamping, appStiffness, createAppSpring } from './springs.js'

const popup = byId('popup')
const statusItem = byId('status-item')
const flyingIcon = byId('flying-icon')
const hint = byId('hint')

// The panel starts as a small pill behind the icon.
const PILL = { width: 30, height: 20 }
const EDGE = 8
const TOP = 54 // the menu bar and the gap below it

// Everything about the open panel, or null. While it closes, `closing` is true.
let panel = null

const barIcon = () => statusItem.querySelector('.agent-icon').getBoundingClientRect()
const leftFor = (middle, width) => clamp(middle - width / 2, EDGE, innerWidth - EDGE - width)

function fillPopup() {
  const size = fillPanel(popup, innerWidth - 2 * EDGE, innerHeight - TOP - EDGE)
  return { ...size, landingSpot: popup.querySelector('[data-flies]') }
}

function drawPanel() {
  if (!panel) return // the springs may still swing for a moment after it is closed
  const width = Math.max(PILL.width, panel.widthSpring.position)
  const height = Math.max(PILL.height, panel.heightSpring.position)
  const opened = clamp((width - PILL.width) / (panel.width - PILL.width), 0, 1.2)
  const { style } = popup
  style.width = `${width}px`
  style.height = `${height}px`
  // From centred on the icon to its own place on the screen.
  style.left = `${panel.middle - (panel.middle - panel.left) * opened - (1 - opened) * (PILL.width / 2)}px`
  style.borderRadius = `${10 + 10 * clamp(height / (panel.height * 0.6), 0, 1)}px`
  style.opacity = clamp((height - 14) / (panel.height * 0.14), 0, 1)
  popup.firstChild.style.opacity = panel.closing ? clamp((height / panel.height - 0.3) / 0.55, 0, 1) : 1
}

function drawIcon() {
  if (!panel) return
  const { x, y, size } = panel.icon
  flyingIcon.style.transform = `translate(${x.position}px,${y.position}px) scale(${size.position / 28})`
}

function sendIconTo(box) {
  panel.icon.x.moveTo(box.left)
  panel.icon.y.moveTo(box.top)
  panel.icon.size.moveTo(box.width)
}

/** Where the icon will land once the panel's own opening movement is over. */
function restingPlaceOf(spot) {
  const animated = popup.querySelectorAll('.floats-up, .drops-in, .friend')
  for (const element of animated) element.style.animationName = 'none'
  const box = spot.getBoundingClientRect()
  for (const element of animated) element.style.animationName = ''
  return box
}

function openPanel() {
  const from = barIcon()
  popup.hidden = false
  const { width, height, landingSpot } = fillPopup()
  const middle = from.left + from.width / 2
  const left = leftFor(middle, width)
  Object.assign(popup.style, { left: `${left}px`, width: `${width}px`, height: `${height}px` })
  const opening = { width, height, middle, left, landingSpot, closing: false }
  panel = opening
  if (calm) return

  const landing = restingPlaceOf(landingSpot)
  landingSpot.style.visibility = 'hidden'
  flyingIcon.hidden = false

  // The springs draw together, so they get their drawing only once all of them exist.
  const still = () => {}
  panel.widthSpring = createAppSpring(PILL.width, 0.3, 0.84, still)
  panel.heightSpring = createAppSpring(PILL.height, 0.36, 0.86, still)
  panel.icon = {
    x: createAppSpring(from.left, 0.27, 0.92, still),
    y: createAppSpring(from.top, 0.34, 0.74, still),
    size: createAppSpring(from.width, 0.4, 0.7, still),
  }
  panel.widthSpring.onMove = panel.heightSpring.onMove = drawPanel
  for (const spring of Object.values(panel.icon)) spring.onMove = drawIcon
  drawPanel()
  drawIcon()
  panel.widthSpring.moveTo(width)
  panel.heightSpring.moveTo(height)
  sendIconTo(landing)
  setTimeout(() => {
    if (panel !== opening || panel.closing) return
    flyingIcon.hidden = true
    panel.landingSpot.style.visibility = ''
  }, 620)
}

function closePanel() {
  const closing = panel
  panel.closing = true
  if (calm) {
    popup.hidden = true
    panel = null
    return
  }
  const { icon, landingSpot } = panel
  if (flyingIcon.hidden) {
    const box = landingSpot.getBoundingClientRect()
    icon.x.position = box.left
    icon.y.position = box.top
    icon.size.position = box.width
  }
  landingSpot.style.visibility = 'hidden'
  flyingIcon.hidden = false

  // The way back is quicker and doesn't bounce.
  const hurry = (spring, response) => {
    spring.stiffness = appStiffness(response)
    spring.damping = appDamping(response, 1)
  }
  hurry(panel.widthSpring, 0.19)
  hurry(panel.heightSpring, 0.17)
  hurry(icon.x, 0.17)
  hurry(icon.y, 0.19)
  hurry(icon.size, 0.17)
  panel.widthSpring.moveTo(PILL.width)
  panel.heightSpring.moveTo(PILL.height)
  sendIconTo(barIcon())
  setTimeout(() => {
    if (panel !== closing) return
    popup.hidden = true
    flyingIcon.hidden = true
    panel = null
    statusItem.classList.remove('icon-away')
  }, 230)
}

export function togglePopup(shouldOpen) {
  hint.style.display = 'none'
  statusItem.setAttribute('aria-expanded', shouldOpen)
  if (shouldOpen) openPanel()
  else if (panel && !panel.closing) closePanel()
  statusItem.classList.toggle('icon-away', !calm && panel !== null)
}

/** Draws the open panel again, for a replay or another look. */
export function redrawPopup() {
  const { width, height, landingSpot } = fillPopup()
  flyingIcon.hidden = true
  Object.assign(panel, { width, height, landingSpot, left: leftFor(panel.middle, width) })
  if (calm) {
    Object.assign(popup.style, { left: `${panel.left}px`, width: `${width}px`, height: `${height}px` })
    return
  }
  panel.widthSpring.moveTo(width)
  panel.heightSpring.moveTo(height)
}

statusItem.onclick = () => togglePopup(statusItem.getAttribute('aria-expanded') !== 'true')

addEventListener('pointerdown', (event) => {
  if (panel && !event.target.closest('#popup, #status-item')) togglePopup(false)
})
addEventListener('keydown', (event) => {
  if (event.key !== 'Escape' || !panel || panel.closing) return
  togglePopup(false)
  statusItem.focus({ preventScroll: true }) // what had the focus in the panel is gone
})
addEventListener('resize', () => {
  if (panel && !panel.closing) togglePopup(false)
})
addEventListener('scroll', () => (hint.style.visibility = scrollY > 200 ? 'hidden' : ''), { passive: true })

// The clock

function showTime() {
  const time = new Date().toLocaleString('en-GB', { weekday: 'short', hour: '2-digit', minute: '2-digit' })
  byId('clock').textContent = time.replace(',', '')
}
showTime()
setInterval(showTime, 5000)
