// "So light you'll forget it's there": every picture is drawn to scale.
import { byId, calm, clamp, onFirstSight, onWidthChange } from './page.js'

// Memory: 16 GB are 16,384 MB, and 21 MB go into that 780 times.

const SQUARES = 780
const SQUARE = 'h10a3 3 0 0 1 3 3v10a3 3 0 0 1-3 3h-10a3 3 0 0 1-3-3v-10a3 3 0 0 1 3-3z'
const memory = byId('memory')
let columns = 0

onWidthChange(memory, (width) => {
  const next = width > 620 ? 52 : 26
  if (next === columns) return
  columns = next
  const rows = SQUARES / columns
  memory.setAttribute('viewBox', `0 0 ${columns * 20 - 4} ${rows * 20 - 4}`)
  let drawing = ''
  for (let column = 0; column < columns; column++) {
    let path = ''
    for (let row = 0; row < rows; row++) {
      const isSpringline = column === 0 && row === 0
      if (!isSpringline) path += `M${column * 20 + 3} ${row * 20}${SQUARE}`
    }
    drawing += `<path class="column" style="--order:${(column * 52) / columns}" d="${path}"/>`
  }
  memory.innerHTML = `${drawing}<rect class="springline" width="16" height="16" rx="3"/>`
})

// Work: 16 seconds on a dial of one hour.

const RADIUS = 100
const workAngle = (16 / 3600) * 2 * Math.PI
const workEnd = `${RADIUS * Math.sin(workAngle)} ${-RADIUS * Math.cos(workAngle)}`
byId('work-arc').setAttribute('d', `M0 ${-RADIUS}A${RADIUS} ${RADIUS} 0 0 1 ${workEnd}`)
byId('minutes').innerHTML = Array.from({ length: 60 }, (_, minute) => {
  const isFive = minute % 5 === 0
  return `<path class="${isFive ? 'five' : ''}" d="M0-${isFive ? 114 : 118}V-125" transform="rotate(${minute * 6})"/>`
}).join('')

// Click: a pointer comes, clicks, and the panel is there.

const clickPicture = byId('click-picture')
let clickTimers = []

function playClick() {
  clickTimers.forEach(clearTimeout)
  clickPicture.classList.toggle('pointer-there', calm)
  clickPicture.classList.toggle('open', calm)
  if (calm) return
  clickTimers = [
    setTimeout(() => clickPicture.classList.add('pointer-there'), 350),
    setTimeout(() => clickPicture.classList.add('open'), 1400),
  ]
}

// Reading: a year fills up in the nine seconds that Springline needs for 95,000 replies.

const READ_SECONDS = 9
const REPLIES = 95000
const DAYS_IN_MONTH = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const calendar = byId('calendar')

calendar.innerHTML = DAYS_IN_MONTH.map((days, month) => {
  const x = (month % 4) * 86
  const y = Math.floor(month / 4) * 94
  const squares = Array.from(
    { length: days },
    (_, day) =>
      `<rect x="${x + (day % 7) * 10.6}" y="${y + 18 + Math.floor(day / 7) * 12.6}" width="8.6" height="10.6" rx="2"/>`,
  )
  return `<text x="${x}" y="${y + 10}">${'JFMAMJJASOND'[month]}</text>${squares.join('')}`
}).join('')

const calendarDays = calendar.querySelectorAll('rect')
let reading = 0

function showRead(share) {
  calendarDays.forEach((day, i) => day.classList.toggle('done', i < share * calendarDays.length))
  const replies = Math.round((share * REPLIES) / 100) * 100
  byId('read-count').textContent = replies.toLocaleString('en-US')
  byId('read-seconds').textContent = `${Math.round(share * READ_SECONDS)} sec`
}

function playReading() {
  cancelAnimationFrame(reading)
  if (calm) return
  const start = performance.now()
  const frame = (now) => {
    const share = clamp((now - start) / (READ_SECONDS * 1000), 0, 1)
    showRead(share)
    if (share < 1) reading = requestAnimationFrame(frame)
  }
  reading = requestAnimationFrame(frame)
}

// Each picture plays when it comes into view, and again on a click.

showRead(1)
if (calm) playClick()
for (const [id, play] of [
  ['click', playClick],
  ['read', playReading],
]) {
  byId(id).onclick = play
  onFirstSight(byId(id), 0.6, play)
}

// The rest of the movement is CSS and stops while the section can't be seen.
const section = byId('speed')
new IntersectionObserver(([entry]) => section.classList.toggle('in-view', entry.isIntersecting)).observe(
  section,
)
