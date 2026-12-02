import { useSyncExternalStore } from 'react'
import { gsap } from './motion'

/**
 * Light (yellow paper, cobalt ink) and dark (cobalt night, yellow ink) themes.
 * The choice lives on <html data-theme>; index.html sets it before first paint.
 * Switching plays a short sky: the sun rises through dawn into light, or sets through dusk into dark.
 */
export type Theme = 'light' | 'dark'

const KEY = 'askmedi-theme'
const listeners = new Set<() => void>()
let playing = false

export function currentTheme(): Theme {
  return document.documentElement.dataset.theme === 'dark' ? 'dark' : 'light'
}

function applyTheme(theme: Theme) {
  const root = document.documentElement
  root.dataset.theme = theme
  const ink = getComputedStyle(root).getPropertyValue('--color-ink').trim()
  if (ink) document.querySelector('meta[name="theme-color"]')?.setAttribute('content', ink)
  try {
    localStorage.setItem(KEY, theme)
  } catch {
    // Private mode or blocked storage: the theme still applies for this visit.
  }
  listeners.forEach((l) => l())
}

export function subscribeTheme(listener: () => void): () => void {
  listeners.add(listener)
  return () => listeners.delete(listener)
}

export function useTheme(): Theme {
  return useSyncExternalStore(subscribeTheme, currentTheme, () => 'light')
}

/** Switch theme; `originX` is where the sun rises or sets (the toggle's centre). */
export function toggleTheme(originX?: number) {
  if (playing) return
  const next: Theme = currentTheme() === 'dark' ? 'light' : 'dark'
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
    applyTheme(next)
    return
  }
  playing = true
  playSky(next === 'light' ? 'dawn' : 'dusk', originX ?? window.innerWidth / 2, () => applyTheme(next))
    .catch(() => applyTheme(next)) // never leave the user on the old theme
    .finally(() => {
      playing = false
    })
}

function layer(className: string, parent: HTMLElement): HTMLDivElement {
  const el = document.createElement('div')
  el.className = className
  parent.appendChild(el)
  return el
}

/**
 * Full-screen sky overlay. The theme swaps while the sky covers the page, so the page is
 * never seen half-repainted; the overlay then fades to reveal it.
 */
function playSky(kind: 'dawn' | 'dusk', originX: number, swap: () => void): Promise<void> {
  return new Promise((resolve) => {
    const sky = document.createElement('div')
    sky.className = 'sky'
    sky.setAttribute('aria-hidden', 'true')
    const night = layer('sky-layer sky-night', sky)
    const glow = layer('sky-layer sky-glow', sky)
    const day = layer('sky-layer sky-day', sky)
    const stars = layer('sky-layer sky-stars', sky)
    for (let i = 0; i < 40; i++) {
      const s = layer('sky-star', stars)
      s.style.left = `${Math.random() * 100}%`
      s.style.top = `${Math.random() * 62}%`
      s.style.transform = `scale(${0.5 + Math.random()})`
    }
    const sun = layer('sky-sun', sky)
    sun.style.left = `${Math.min(Math.max(originX, 80), window.innerWidth - 80)}px`
    layer('sky-horizon', sky)
    document.body.appendChild(sky)

    let finished = false
    const done = () => {
      if (finished) return
      finished = true
      sky.remove()
      if (currentTheme() !== (kind === 'dawn' ? 'light' : 'dark')) swap()
      resolve()
    }
    window.setTimeout(done, 3000) // safety net if the timeline is interrupted or a tab is throttled
    const low = '78vh' // sun hidden below the horizon line
    const high = '18vh'
    const tl = gsap.timeline({ onComplete: done, onInterrupt: done })

    if (kind === 'dawn') {
      gsap.set(night, { opacity: 1 })
      gsap.set([glow, day], { opacity: 0 })
      gsap.set(stars, { opacity: 0.9 })
      gsap.set(sun, { y: low, scale: 0.85 })
      tl.from(sky, { opacity: 0, duration: 0.25, ease: 'power1.out' })
        .to(stars, { opacity: 0, duration: 0.5, ease: 'power1.in' }, 0.2)
        .to(glow, { opacity: 1, duration: 0.55, ease: 'power1.out' }, 0.2)
        .to(sun, { y: high, scale: 1, duration: 1.05, ease: 'power2.out' }, 0.2)
        .add(swap, 0.6)
        .to(day, { opacity: 1, duration: 0.5, ease: 'power1.inOut' }, 0.8)
        .to(sky, { opacity: 0, duration: 0.4, ease: 'power1.in' }, 1.3)
    } else {
      gsap.set(day, { opacity: 1 })
      gsap.set([glow, night, stars], { opacity: 0 })
      gsap.set(sun, { y: high, scale: 1 })
      tl.from(sky, { opacity: 0, duration: 0.25, ease: 'power1.out' })
        .to(glow, { opacity: 1, duration: 0.45, ease: 'power1.out' }, 0.15)
        .to(day, { opacity: 0, duration: 0.5, ease: 'power1.in' }, 0.3)
        .to(sun, { y: low, scale: 0.85, duration: 1, ease: 'power2.in' }, 0.2)
        .to(night, { opacity: 1, duration: 0.55, ease: 'power1.inOut' }, 0.6)
        .add(swap, 0.7)
        .to(glow, { opacity: 0, duration: 0.4 }, 0.95)
        .to(stars, { opacity: 0.9, duration: 0.5, ease: 'power1.out' }, 0.95)
        .to(sky, { opacity: 0, duration: 0.4, ease: 'power1.in' }, 1.35)
    }
  })
}
