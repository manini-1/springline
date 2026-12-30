// A month of use against the price of a plan. The bar bursts when it passes the plan's mark.
import { byId, calm, onWidthChange } from './page.js'
import { createSpring } from './springs.js'

const PRICE = 20
const MOST_DOLLARS = 80 // the right end of the bar
const LAST_DAY = 30

const bar = byId('plan-bar')
const slider = byId('plan-day')

/** What the month's tokens would have cost at API prices up to this day. Made up. */
const costUntil = (day) => day * 1.62 + day * day * 0.034 + Math.sin(day * 1.7) * 0.8

const allDays = Array.from({ length: LAST_DAY }, (_, i) => i + 1)
const dayItPaysOff = allDays.find((day) => costUntil(day) >= PRICE)

let day = 6
let wasPaidOff = false
let burstStart = 0

const daySpring = createSpring(day, 400, 40, drawBar)

function drawBar(shownDay) {
  const width = bar.clientWidth || 600
  const middle = 104
  const cost = Math.max(0, costUntil(shownDay))
  const costX = (cost / MOST_DOLLARS) * width
  const priceX = (PRICE / MOST_DOLLARS) * width
  bar.innerHTML = `
    <rect y="${middle - 13}" width="${width}" height="26" rx="13" fill="#ffffff30"/>
    <rect y="${middle - 13}" width="${Math.max(26, costX)}" height="26" rx="13" fill="#fff"/>
    <path d="M${priceX} ${middle - 26}V${middle + 26}" stroke="#12300a" stroke-width="5" stroke-linecap="round"/>
    <text x="${priceX}" y="${middle + 46}" text-anchor="middle">Your plan, $${PRICE}</text>
    <g id="plan-burst"></g>`

  const isPaidOff = cost >= PRICE
  if (isPaidOff && !wasPaidOff && !calm) {
    burstStart = performance.now()
    requestAnimationFrame(drawBurst)
  }
  wasPaidOff = isPaidOff
}

function drawBurst(now) {
  const burst = byId('plan-burst')
  const progress = (now - burstStart) / 1400
  if (progress > 1) {
    burst.innerHTML = ''
    return
  }
  const priceX = (PRICE / MOST_DOLLARS) * bar.clientWidth
  const radius = 14 + (1 - (1 - progress) ** 3) * 74
  burst.innerHTML = Array.from({ length: 15 }, (_, i) => {
    const angle = (Math.PI * i) / 14
    const isGreen = i % 2 === 1
    return `<circle cx="${priceX - Math.cos(angle) * radius}" cy="${84 - Math.sin(angle) * radius}" r="${isGreen ? 3.4 : 5.4}" fill="${isGreen ? '#9bdb78' : '#fff'}" opacity="${1 - progress ** 2}"/>`
  }).join('')
  requestAnimationFrame(drawBurst)
}

function setDay(next) {
  day = next
  slider.value = day
  daySpring.moveTo(day)
  const cost = costUntil(day)
  byId('plan-verdict').textContent =
    cost >= PRICE
      ? `Paid for itself on day ${dayItPaysOff}. At API prices that’s now ${(cost / PRICE).toFixed(1)} times your plan.`
      : `Day ${day}. $${(PRICE - cost).toFixed(2)} to go.`
}

let passing // the timer while a month passes

slider.oninput = () => {
  clearInterval(passing)
  setDay(Number(slider.value))
}

byId('plan-play').onclick = () => {
  clearInterval(passing)
  if (calm) {
    setDay(LAST_DAY)
    return
  }
  setDay(1)
  passing = setInterval(() => {
    if (day < LAST_DAY) setDay(day + 1)
    else clearInterval(passing)
  }, 130)
}

setDay(day)
onWidthChange(bar, () => drawBar(daySpring.position))
