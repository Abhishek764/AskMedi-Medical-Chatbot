/**
 * Script for the static landing page (index.html).
 * - Wakes the sleeping API while the reader is still on the page.
 * - Runs each `video[data-film]`: the real app recorded answering a question. It plays muted and looped
 *   only while it is on screen, and has a pause button (anything moving past 5 s needs one). Under
 *   reduced motion, Save-Data, or on a machine with two cores or fewer, it holds its poster until the
 *   reader presses play.
 */
import { warmApi } from '../lib/warm'

warmApi()

const ICON_PAUSE =
  '<svg viewBox="0 0 16 16" aria-hidden="true"><rect x="4" y="3" width="2.6" height="10" rx="1"/><rect x="9.4" y="3" width="2.6" height="10" rx="1"/></svg>'
const ICON_PLAY =
  '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M5.25 3.7v8.6c0 .62.68 1 1.2.66l6.5-4.3c.47-.31.47-1 0-1.32l-6.5-4.3c-.52-.34-1.2.04-1.2.66Z"/></svg>'

const nav = navigator as Navigator & { connection?: { saveData?: boolean } }
const holdStill =
  window.matchMedia('(prefers-reduced-motion: reduce)').matches ||
  (nav.hardwareConcurrency ?? 4) <= 2 ||
  nav.connection?.saveData === true

function setupFilm(video: HTMLVideoElement) {
  const frame = video.parentElement
  if (!frame) return
  const button = document.createElement('button')
  button.type = 'button'
  button.className = 'loop-pause'
  frame.append(button)

  // The reader's choice wins over visibility: a paused film stays paused when it scrolls back in.
  let wanted = !holdStill
  let visible = false
  const show = () => {
    const playing = wanted
    button.innerHTML = playing ? ICON_PAUSE : ICON_PLAY
    button.setAttribute('aria-label', playing ? 'Pause film' : 'Play film')
    button.title = button.getAttribute('aria-label') ?? ''
    button.classList.toggle('is-paused', !playing)
  }
  const sync = () => {
    if (wanted && visible) {
      if (video.preload === 'none') video.preload = 'auto'
      video.play().catch(() => {
        wanted = false
        show()
      })
    } else if (!video.paused) video.pause()
  }
  button.addEventListener('click', () => {
    wanted = !wanted
    show()
    sync()
  })
  new IntersectionObserver(
    ([entry]) => {
      visible = entry.isIntersecting
      sync()
    },
    { threshold: 0.25 },
  ).observe(video)
  show()
}

document.querySelectorAll<HTMLVideoElement>('video[data-film]').forEach(setupFilm)
