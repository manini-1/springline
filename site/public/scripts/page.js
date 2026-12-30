// Small helpers that every part of the page uses.

export const byId = (id) => document.getElementById(id)

/** People who ask their system for less motion get the end state at once. */
export const calm = matchMedia('(prefers-reduced-motion: reduce)').matches

export const clamp = (value, low, high) => Math.min(high, Math.max(low, value))

/** Runs once at the start and again whenever the element's width changes. */
export function onWidthChange(element, run) {
  let width = 0
  new ResizeObserver(() => {
    if (element.clientWidth === width) return
    width = element.clientWidth
    run(width)
  }).observe(element)
}

/** Runs once, when at least `share` of the element can be seen. */
export function onFirstSight(element, share, run) {
  const observer = new IntersectionObserver(
    ([entry]) => {
      if (!entry.isIntersecting) return
      observer.disconnect()
      run()
    },
    { threshold: share },
  )
  observer.observe(element)
}
