// A year of days as squares. It fills up while you scroll, and you can drag across it.
import { agents } from './agents.js'
import { byId, calm, clamp, onWidthChange } from './page.js'

const section = byId('year')
const squares = byId('year-squares')
const tip = byId('year-tip')

// The made-up year

// Always the same numbers, so that the page looks the same on every visit.
let seed = 7
const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647

// In the order of the agents:
const RESTS = [0.2, 0.12, 0.55, 0.6, 0.72] // how often a day passes without it
const APPETITE = [1.7, 2.6, 0.8, 0.7, 0.6] // how many tokens on an average day
const DOLLARS_PER_MILLION = [6.1, 7.4, 4.2, 3.6, 2.3]

const sum = (numbers) => numbers.reduce((total, number) => total + number, 0)
const indexOfLargest = (numbers) => numbers.indexOf(Math.max(...numbers))

const today = new Date()
today.setHours(12, 0, 0, 0)
const weekday = (today.getDay() + 6) % 7 // Monday is 0
const DAYS = 365 + weekday // whole weeks, up to today

const days = Array.from({ length: DAYS }, (_, i) => {
  const date = new Date(today)
  date.setDate(date.getDate() - (DAYS - 1) + i)
  const isWeekend = date.getDay() % 6 === 0
  const growth = 0.45 + i / 371
  const isBusy = random() > (isWeekend ? 0.45 : 0.06)
  const tokens = agents.map((_, agent) => {
    if (!isBusy || random() <= RESTS[agent]) return 0
    const millions = (0.4 + random() * 1.6) * APPETITE[agent] * growth * (isWeekend ? 0.5 : 1)
    return Math.round(millions * 100) / 100
  })
  const sessions = isBusy ? 1 + Math.floor(random() * 13) : 0
  return { date, tokens, total: sum(tokens), sessions }
})
const busiest = Math.max(...days.map((day) => day.total))
const lastDay = days.length - 1

// What is shown

let columns = 53
let cell = 20 // side of one square with its gap, in pixels
let firstDay = 0 // phones show half a year
let filled = 0 // from 0 to 1, from today back
let selection = null // [from, to]
let dragStart = null
let wasTouched = false // from then on scrolling no longer fills the year

function drawSquares(width) {
  columns = width < 520 ? 27 : 53
  cell = width / columns
  firstDay = Math.max(0, days.length - (columns - 1) * 7 - (weekday + 1))
  squares.setAttribute('height', cell * 7)
  squares.innerHTML = days
    .slice(firstDay)
    .map(({ tokens, total }, i) => {
      const side = cell * (total ? 0.42 + 0.5 * Math.sqrt(total / busiest) : 0.14)
      const middleX = (Math.floor(i / 7) + 0.5) * cell
      const middleY = ((i % 7) + 0.5) * cell
      const color = total ? agents[indexOfLargest(tokens)].onDark : '#ffffff30'
      return `<rect x="${middleX - side / 2}" y="${middleY - side / 2}" width="${side}" height="${side}" rx="${side * 0.27}" fill="${color}" style="transform-origin:${middleX}px ${middleY}px"/>`
    })
    .join('')
  update()
}

function update() {
  const shownDays = days.length - firstDay
  ;[...squares.children].forEach((square, i) => {
    const day = firstDay + i
    const isThere = (lastDay - day) / shownDays <= filled
    const isChosen = !selection || (day >= selection[0] && day <= selection[1])
    square.style.transform = isThere ? '' : 'scale(.18)'
    square.style.opacity = isThere ? (isChosen ? 1 : 0.28) : 0.35
  })
  byId('year-arch').setAttribute('stroke-dasharray', `${filled * 100} 200`)

  const firstThere = Math.max(firstDay, Math.ceil(lastDay - filled * shownDays))
  const [from, to] = selection ?? [firstThere, lastDay]
  const range = days.slice(from, to + 1)
  drawFigures(range)
  drawLines(range)
}

const shortDate = (date) => date.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' })

function drawFigures(range) {
  const millions = agents.map((_, agent) => sum(range.map((day) => day.tokens[agent])))
  const total = sum(millions)
  const cost = sum(millions.map((amount, agent) => amount * DOLLARS_PER_MILLION[agent]))
  const first = range[0].date
  const last = range.at(-1).date

  let length = [`${range.length} days`, `${shortDate(first)} to ${shortDate(last)}`]
  if (range.length === 1) length = [shortDate(first), 'One day']
  else if (range.length > 300) length[1] = `${first.getFullYear()} to ${last.getFullYear()}`

  const figures = [
    [total >= 1000 ? `${(total / 1000).toFixed(2)}B` : `${total.toFixed(1)}M`, 'New tokens'],
    [`$${Math.round(cost).toLocaleString('en-US')}`, 'At API prices'],
    [sum(range.map((day) => day.sessions)).toLocaleString('en-US'), 'Sessions'],
    length,
  ]
  byId('year-figures').innerHTML = figures
    .map(([figure, words]) => `<div><b>${figure}</b><span>${words}</span></div>`)
    .join('')
}

function drawLines(range) {
  const drawing = byId('year-lines')
  const { clientWidth: width, clientHeight: height } = drawing
  if (!width) return

  // Long ranges are added up, or the lines would be nothing but teeth.
  const step = range.length > 120 ? 14 : range.length > 45 ? 7 : range.length > 21 ? 2 : 1
  let points = []
  for (let i = 0; i < range.length; i += step) {
    const part = range.slice(i, i + step)
    points.push(agents.map((_, agent) => sum(part.map((day) => day.tokens[agent]))))
  }
  if (points.length > 2 && range.length % step) points.pop() // an unfinished step would look like a fall
  if (points.length < 2) points = [points[0], points[0]]

  const highest = Math.max(0.1, ...points.flat())
  const x = (i) => (i / (points.length - 1)) * width
  const y = (value) => height - 4 - (value / highest) * (height - 14)
  const backToFront = [1, 0, 3, 2, 4]
  drawing.innerHTML = backToFront
    .map((agent) => {
      let line = `M0 ${y(points[0][agent])}`
      for (let i = 1; i < points.length; i++) {
        const middle = (x(i - 1) + x(i)) / 2
        const before = y(points[i - 1][agent])
        const now = y(points[i][agent])
        line += `C${middle} ${before} ${middle} ${now} ${x(i)} ${now}`
      }
      const color = agents[agent].onDark
      return `<path d="${line}L${width} ${height}L0 ${height}Z" fill="${color}" opacity=".13"/><path d="${line}" fill="none" stroke="${color}" stroke-width="2.5"/>`
    })
    .join('')
}

byId('year-legend').innerHTML = agents
  .map(({ name, onDark }) => `<span><i style="background:${onDark}"></i>${name}</span>`)
  .join('')

// Dragging

function dayUnder(event) {
  const box = squares.getBoundingClientRect()
  const column = clamp(Math.floor((event.clientX - box.left) / cell), 0, columns - 1)
  const row = clamp(Math.floor((event.clientY - box.top) / cell), 0, 6)
  return clamp(firstDay + column * 7 + row, firstDay, lastDay)
}

squares.onpointerdown = (event) => {
  squares.setPointerCapture(event.pointerId)
  filled = 1
  wasTouched = true
  dragStart = dayUnder(event)
  selection = [dragStart, dragStart]
  tip.textContent = 'Click beside the squares to see the whole year again.'
  update()
}
squares.onpointermove = (event) => {
  if (dragStart === null) return
  const day = dayUnder(event)
  const next = [Math.min(dragStart, day), Math.max(dragStart, day)]
  if (next[0] === selection[0] && next[1] === selection[1]) return
  selection = next
  update()
}
squares.onpointerup = squares.onpointercancel = () => {
  dragStart = null
}
section.addEventListener('click', (event) => {
  if (!selection || event.target.closest('#year-squares')) return
  selection = null
  tip.textContent = 'Drag across the days.'
  update()
})

// Scrolling

function fillByScrolling() {
  if (wasTouched) return
  const box = section.getBoundingClientRect()
  const passed = (innerHeight * 0.35 - box.top) / (box.height - innerHeight * 0.9)
  const next = calm ? 1 : clamp(passed, 0.12, 1)
  if (Math.abs(next - filled) <= 0.004 && !(next === 1 && filled < 1)) return
  filled = next
  update()
}

addEventListener('scroll', fillByScrolling, { passive: true })
onWidthChange(squares, (width) => {
  drawSquares(width)
  fillByScrolling()
})
