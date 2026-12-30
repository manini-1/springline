// Springs, drawn frame by frame. A spring has a target and no fixed duration, so it can be
// sent somewhere else in the middle of a movement and carries its speed along.
import { calm } from './page.js'

const moving = new Set()
let running = false
let lastFrame = 0

const STEPS_PER_FRAME = 4
const LONGEST_FRAME = 0.034

function frame(now) {
  const seconds = Math.min(LONGEST_FRAME, (now - lastFrame) / 1000)
  lastFrame = now
  for (const spring of moving) {
    const step = seconds / STEPS_PER_FRAME
    for (let i = 0; i < STEPS_PER_FRAME; i++) {
      const pull = -spring.stiffness * (spring.position - spring.target)
      spring.velocity += (pull - spring.damping * spring.velocity) * step
      spring.position += spring.velocity * step
    }
    if (Math.abs(spring.velocity) < 0.02 && Math.abs(spring.position - spring.target) < 0.02) {
      spring.position = spring.target
      spring.velocity = 0
      moving.delete(spring)
    }
    spring.onMove(spring.position, spring.velocity)
  }
  // The loop ends when everything rests, so a page nobody touches costs nothing.
  running = moving.size > 0
  if (running) requestAnimationFrame(frame)
}

export function createSpring(start, stiffness, damping, onMove) {
  const spring = {
    position: start,
    velocity: 0,
    target: start,
    stiffness,
    damping,
    onMove,
    moveTo(target) {
      spring.target = target
      if (calm) {
        spring.position = target
        spring.velocity = 0
        spring.onMove(target, 0)
        return
      }
      moving.add(spring)
      if (running) return
      running = true
      lastFrame = performance.now()
      requestAnimationFrame(frame)
    },
  }
  onMove(start, 0)
  return spring
}

/** Apple describes a spring by its response in seconds and a damping ratio; so does the app. */
export const appStiffness = (response) => ((2 * Math.PI) / response) ** 2
export const appDamping = (response, ratio) => (4 * Math.PI * ratio) / response

export const createAppSpring = (start, response, ratio, onMove) =>
  createSpring(start, appStiffness(response), appDamping(response, ratio), onMove)

/** The same kind of spring as a CSS easing, for things that only move once. */
function springEasing(response, bounce) {
  const ratio = 1 - bounce
  const speed = (2 * Math.PI) / response
  const seconds = Math.min(3, Math.log(200) / (ratio * speed))
  const swing = speed * Math.sqrt(1 - ratio * ratio)
  const points = []
  for (let i = 0; i < 48; i++) {
    const t = (seconds * i) / 48
    const wave = Math.cos(swing * t) + ((ratio * speed) / swing) * Math.sin(swing * t)
    points.push((1 - Math.exp(-ratio * speed * t) * wave).toFixed(4))
  }
  return { easing: `linear(${points.join()},1)`, duration: `${seconds.toFixed(2)}s` }
}

const cssSprings = {
  balloon: springEasing(0.55, 0.22),
  needle: springEasing(0.55, 0.36),
  friend: springEasing(0.5, 0.5),
}

for (const [name, { easing, duration }] of Object.entries(cssSprings)) {
  document.documentElement.style.setProperty(`--${name}-spring`, easing)
  document.documentElement.style.setProperty(`--${name}-time`, duration)
}
