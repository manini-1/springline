// A Mac full of things you can throw, with walls that keep them in.
import { agents } from './agents.js'
import { byId, calm, clamp, onFirstSight, onWidthChange } from './page.js'

const room = byId('room')

const things = [
  { name: 'Project names', color: '#8cb2ff', size: 1 },
  { name: 'Token counts', color: '#f09f7f', size: 1.12 },
  { name: 'What you pay', color: '#f1cc6c', size: 1.05 },
  { name: 'Your history', color: '#7fd6c0', size: 1.15 },
  { name: 'Your limits', color: '#e58bbf', size: 0.95 },
  { name: 'Your habits', color: '#b7a4ea', size: 0.98 },
]

const GRAVITY = 1500 // pixels per second, each second
const FASTEST = 3200
const HARD_HIT = 620 // only a throw counts as a try, not a roll

let width = 0
let height = 0
let balls = []
let held = null
let wasSeen = false
let tries = 0
let lastHit = 0

const thingMarkup = ({ name, color }, radius) =>
  `<div class="thing" style="background:radial-gradient(circle at 50% 20%,#fff8,transparent 48%),${color};width:${2 * radius}px;height:${2 * radius}px">${name}</div>`

function fillRoom() {
  width = room.clientWidth
  height = room.clientHeight
  const unit = clamp(width * 0.074, 43, 72)
  const perRow = width < 520 ? 3 : 6
  room.innerHTML = things.map((thing) => thingMarkup(thing, unit * thing.size)).join('')
  balls = things.map((thing, i) => {
    const radius = unit * thing.size
    const row = Math.floor(i / perRow)
    // They lie on the ground until someone looks, then they fall in from above.
    const isLying = calm || !wasSeen
    return {
      element: room.children[i],
      radius,
      x: (width * ((i % perRow) + 0.5)) / perRow,
      y: isLying ? height - radius - row * unit * 2.2 : -radius - i * 70,
      velocityX: (i % 2 ? 1 : -1) * (40 + i * 22),
      velocityY: 0,
    }
  })
  balls.forEach(draw)
  if (wasSeen) wake()
}

function draw({ element, radius, x, y, velocityX, velocityY }) {
  // Stretched along its way, more when it is fast.
  const stretch = Math.min(0.16, Math.hypot(velocityX, velocityY) / 9000)
  const angle = Math.atan2(velocityY, velocityX)
  element.style.transform = `translate(${x - radius}px,${y - radius}px) rotate(${angle}rad) scale(${1 + stretch},${1 - stretch}) rotate(${-angle}rad)`
}

// The movement

let isRunning = false
let lastFrame = 0
let quietFrames = 0

function wake() {
  quietFrames = 0
  if (isRunning || calm) return
  isRunning = true
  lastFrame = performance.now()
  requestAnimationFrame(frame)
}

function frame(now) {
  const seconds = Math.min(0.03, (now - lastFrame) / 1000)
  lastFrame = now
  for (let step = 0; step < 3; step++) {
    for (const ball of balls) {
      if (ball !== held) fall(ball, seconds / 3)
      stayInside(ball)
    }
    balls.forEach((ball, i) => {
      for (const other of balls.slice(i + 1)) pushApart(ball, other)
    })
  }
  balls.forEach(draw)

  const speed = balls.reduce((sum, ball) => sum + Math.abs(ball.velocityX) + Math.abs(ball.velocityY), 0)
  quietFrames = speed < 150 ? quietFrames + 1 : 0
  isRunning = held !== null || quietFrames < 40
  if (isRunning) requestAnimationFrame(frame)
}

function fall(ball, seconds) {
  ball.velocityY += GRAVITY * seconds
  ball.velocityX *= 1 - 0.35 * seconds
  ball.x += ball.velocityX * seconds
  ball.y += ball.velocityY * seconds
}

function stayInside(ball) {
  const { radius } = ball
  if (ball.x < radius) {
    hitWall(0, ball.y, Math.abs(ball.velocityX))
    ball.x = radius
    ball.velocityX = Math.abs(ball.velocityX) * 0.66
  }
  if (ball.x > width - radius) {
    hitWall(width, ball.y, Math.abs(ball.velocityX))
    ball.x = width - radius
    ball.velocityX = -Math.abs(ball.velocityX) * 0.66
  }
  if (ball.y < radius) {
    hitWall(ball.x, 0, Math.abs(ball.velocityY))
    ball.y = radius
    ball.velocityY = Math.abs(ball.velocityY) * 0.6
  }
  if (ball.y > height - radius) {
    ball.y = height - radius
    ball.velocityY = -Math.abs(ball.velocityY) * 0.45
    if (Math.abs(ball.velocityY) < 60) ball.velocityY = 0
    ball.velocityX *= 0.985
  }
}

function pushApart(a, b) {
  let x = b.x - a.x
  let y = b.y - a.y
  const distance = Math.hypot(x, y) || 1
  const overlap = a.radius + b.radius - distance
  if (overlap <= 0) return
  x /= distance
  y /= distance
  // The one in your hand doesn't give way.
  const shareOfA = a === held ? 0 : b === held ? 1 : 0.5
  a.x -= x * overlap * shareOfA
  a.y -= y * overlap * shareOfA
  b.x += x * overlap * (1 - shareOfA)
  b.y += y * overlap * (1 - shareOfA)
  const approach = (b.velocityX - a.velocityX) * x + (b.velocityY - a.velocityY) * y
  if (approach >= 0) return
  const push = -approach * 0.8
  if (a !== held) {
    a.velocityX -= x * push
    a.velocityY -= y * push
  }
  if (b !== held) {
    b.velocityX += x * push
    b.velocityY += y * push
  }
}

function hitWall(x, y, speed) {
  const now = performance.now()
  if (speed < HARD_HIT || now - lastHit < 140) return
  lastHit = now
  const glow = document.createElement('div')
  glow.className = 'wall-glow'
  glow.style.left = `${x}px`
  glow.style.top = `${y}px`
  room.append(glow)
  setTimeout(() => glow.remove(), 620)
  tries++
  byId('left-count').innerHTML = `<b>0</b> things left this Mac${tries < 2 ? '' : `, after ${tries} tries`}`
}

// The hand

const inRoom = (event) => {
  const box = room.getBoundingClientRect()
  return { x: event.clientX - box.left, y: event.clientY - box.top }
}

room.onpointerdown = (event) => {
  const ball = balls.find(({ element }) => element === event.target.closest('.thing'))
  if (!ball) return
  ball.element.setPointerCapture(event.pointerId)
  const hand = inRoom(event)
  Object.assign(ball, { gripX: ball.x - hand.x, gripY: ball.y - hand.y, velocityX: 0, velocityY: 0 })
  ball.movedAt = performance.now()
  held = ball
  wake()
}

room.onpointermove = (event) => {
  if (!held) return
  const now = performance.now()
  const seconds = Math.max(0.008, (now - held.movedAt) / 1000)
  const hand = inRoom(event)
  const x = hand.x + held.gripX
  const y = hand.y + held.gripY
  const speed = (distance) => clamp(distance / seconds, -FASTEST, FASTEST)
  held.velocityX = held.velocityX * 0.4 + speed(x - held.x) * 0.6
  held.velocityY = held.velocityY * 0.4 + speed(y - held.y) * 0.6
  held.x = x
  held.y = y
  held.movedAt = now
  if (!calm) return
  // Without the movement nothing else keeps it inside, or makes it round again.
  held.x = clamp(x, held.radius, width - held.radius)
  held.y = clamp(y, held.radius, height - held.radius)
  held.velocityX = held.velocityY = 0
  draw(held)
}

room.onpointerup = room.onpointercancel = () => {
  const isResting = held && performance.now() - held.movedAt > 90
  if (isResting) held.velocityX = held.velocityY = 0
  held = null
  wake()
}

onWidthChange(room, fillRoom)
onFirstSight(byId('mac-screen'), 0.35, () => {
  wasSeen = true
  fillRoom()
})

// The one question that goes out: each time it is asked, it goes to the next maker.

const maker = byId('maker')
let nextMaker = 0

function showNextMaker() {
  const { letter, onDark } = agents[nextMaker++ % agents.length]
  maker.textContent = letter
  maker.style.background = onDark
}
showNextMaker()
byId('wire').querySelector('.question').addEventListener('animationiteration', showNextMaker)
