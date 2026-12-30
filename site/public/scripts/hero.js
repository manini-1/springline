// The big arch. The ball is what you have used, the space above it is the headroom.
import { agents } from './agents.js'
import { byId, calm, clamp, onWidthChange } from './page.js'
import { createSpring } from './springs.js'

// The ball

const FLOOR = 380 // where the ball rests, in the drawing's own units
const PER_PERCENT = 1.88
const CEILING = 146

const ball = byId('ball')
let used = 38 // percent of the limit

function verdict(percent) {
  if (percent < 25) return 'Plenty of room. Go build something.'
  if (percent < 55) return 'Comfortable. No need to look again today.'
  if (percent < 78) return 'Getting closer. Still fine at this pace.'
  if (percent < 96) return 'Mind your head. It runs out before it resets.'
  return 'That was your forehead. Resets in 2 hours.'
}

const ballSpring = createSpring(0, 170, 13, (position, velocity) => {
  const height = clamp(position, -4, 102)
  const y = FLOOR - height * PER_PERCENT
  // A fast ball is squashed a little, a slow one is round.
  const squash = clamp(velocity / 900, -0.22, 0.22)
  const wide = 1 - squash * Math.sign(velocity || 1) * 0.6
  const tall = 1 + Math.abs(squash) * 0.6
  byId('ball-body').setAttribute('transform', `translate(300 ${y}) scale(${wide} ${tall})`)
  byId('ball-shadow').setAttribute('rx', 46 - height * 0.26)

  const percent = clamp(height, 0, 100)
  byId('used-arc').setAttribute('stroke-dasharray', `${percent} 200`)
  byId('room-percent').textContent = `${Math.round(100 - percent)}%`
  const ballTop = y - 54
  byId('room-line').setAttribute('d', ballTop > CEILING ? `M300 140V${ballTop}` : '')
})

function setUsed(percent) {
  clearTimeout(firstRise)
  used = clamp(Math.round(percent), 0, 100)
  ballSpring.moveTo(used)
  byId('verdict').textContent = verdict(used)
  ball.setAttribute('aria-valuenow', used)
}

// It rises to an ordinary day by itself, unless someone was quicker.
const firstRise = setTimeout(() => setUsed(used), calm ? 0 : 900)

function percentUnder(event) {
  const toDrawing = byId('arch').getScreenCTM().inverse()
  return (FLOOR - (event.clientY * toDrawing.d + toDrawing.f)) / PER_PERCENT
}

let grip = null // how far from the ball's middle it was picked up

ball.onpointerdown = (event) => {
  grip = percentUnder(event) - used
  ball.setPointerCapture(event.pointerId)
}
ball.onpointermove = (event) => {
  if (grip !== null) setUsed(percentUnder(event) - grip)
}
ball.onpointerup = ball.onpointercancel = () => {
  grip = null
}
ball.onkeydown = (event) => {
  const step = { ArrowUp: 5, ArrowRight: 5, ArrowDown: -5, ArrowLeft: -5 }[event.key]
  if (!step) return
  event.preventDefault()
  setUsed(used + step)
}

// The balloons beside it. A click gives one a push.

const sky = byId('sky')

// Where each one floats, as a share of the sky, in the order of the agents.
const places = [
  { across: 0.07, up: 0.5 },
  { across: 0.19, up: 0.27 },
  { across: 0.81, up: 0.24 },
  { across: 0.93, up: 0.46 },
  { across: 0.265, up: 0.5 },
]

function balloonsFor(width) {
  const all = places.map((place, i) => ({ ...place, agent: agents[i] }))
  if (width > 900) return all
  if (width > 560) return all.slice(0, 4)
  return [all[0], { ...all[3], across: 0.965 }]
}

const balloonDrawing = ({ agent }) => `
  <g class="balloon">
    <path fill="none" stroke="${agent.onDark}" stroke-width="2.5" stroke-linecap="round"/>
    <g>
      <rect x="-22" y="-22" width="44" height="44" rx="12" fill="${agent.onDark}"/>
      <text y="7.5" fill="${agent.inkOnDark}">${agent.letter}</text>
    </g>
  </g>`

onWidthChange(sky, (width) => {
  const height = sky.clientHeight
  const balloons = balloonsFor(width)
  sky.innerHTML = balloons.map(balloonDrawing).join('')

  balloons.forEach(({ across, up }, i) => {
    const x = across * width
    const restingHeight = up * height
    const [string, body] = sky.children[i].children
    const spring = createSpring(0, 60, 6.5, (y) => {
      const slack = (1 - y / restingHeight) * 60 + 16
      const tilt = (y - restingHeight) * 0.06
      body.setAttribute('transform', `translate(${x} ${height - y - 22}) rotate(${tilt})`)
      string.setAttribute(
        'd',
        `M${x} ${height - y}C${x - slack} ${height - y * 0.7} ${x + slack} ${height - y * 0.35} ${x} ${height}`,
      )
    })
    setTimeout(() => spring.moveTo(restingHeight), calm ? 0 : 300 + i * 110)
    sky.children[i].onclick = () => {
      spring.velocity += 620
      spring.moveTo(restingHeight)
    }
  })
})
