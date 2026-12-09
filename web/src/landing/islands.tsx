/**
 * React islands for the static landing page (index.html). Each `[data-threeui]` element gets one
 * ThreeUI shader ground mounted behind its content. Components load lazily, one chunk each, and
 * only once their host is near the viewport. Under reduced motion they render a single still frame
 * (speed 0).
 */
import { createElement, type ComponentType } from 'react'
import { createRoot, type Root } from 'react-dom/client'
import './islands.css'
import { warmApi } from '../lib/warm'

// Wake the sleeping API while the reader is still on the landing page.
warmApi()

type Loader = () => Promise<ComponentType<Record<string, unknown>>>

const loaders: Record<string, Loader> = {
  // ThreeUI's shader on raw WebGL (see EmeraldHorizon.tsx): the package's version ships all of three.js
  'emerald-horizon': () =>
    import('./EmeraldHorizon').then((m) => m.EmeraldHorizon as ComponentType<Record<string, unknown>>),
  'stream-convergence': () =>
    import('@designcodeio/threeui/components/StreamConvergenceBackground').then(
      (m) => m.StreamConvergenceBackground as ComponentType<Record<string, unknown>>,
    ),
}

// Browser-only entry (a plain <script type="module"> on index.html), so window is always defined.
// Hold the grounds still under reduced motion, and on a machine with two cores or fewer or with
// Save-Data on: one painted frame looks the same and leaves the CPU to the page.
const nav = navigator as Navigator & { connection?: { saveData?: boolean } }
const still =
  window.matchMedia('(prefers-reduced-motion: reduce)').matches ||
  (nav.hardwareConcurrency ?? 4) <= 2 ||
  nav.connection?.saveData === true

function readProps(host: HTMLElement): Record<string, unknown> {
  try {
    return JSON.parse(host.dataset.threeuiProps ?? '{}') as Record<string, unknown>
  } catch {
    return {}
  }
}

const roots: Root[] = []

async function mount(host: HTMLElement) {
  const load = loaders[host.dataset.threeui ?? '']
  if (!load) return
  const Component = await load()
  const layer = document.createElement('div')
  layer.className = 'tu-layer'
  layer.setAttribute('aria-hidden', 'true')
  host.prepend(layer)
  const props = { ...readProps(host), ...(still ? { speed: 0 } : {}) }
  const root = createRoot(layer)
  root.render(createElement(Component, props))
  roots.push(root)
  host.classList.add('tu-live')
}

const hosts = Array.from(document.querySelectorAll<HTMLElement>('[data-threeui]'))
let started = 0
const near = new IntersectionObserver(
  (entries) => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue
      near.unobserve(entry.target)
      void mount(entry.target as HTMLElement)
      if (++started === hosts.length) near.disconnect()
    }
  },
  { rootMargin: '400px 0px' },
)
hosts.forEach((host) => near.observe(host))

// Dev only: a hot update re-runs this module, so tear the old islands down first.
import.meta.hot?.dispose(() => {
  near.disconnect()
  roots.splice(0).forEach((root) => root.unmount())
  document.querySelectorAll('.tu-layer').forEach((layer) => layer.remove())
})
