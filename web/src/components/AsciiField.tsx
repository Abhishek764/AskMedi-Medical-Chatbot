import { useEffect, useRef } from 'react'

/**
 * Animated ASCII backdrop: a slow plasma rendered as characters on a 2D canvas.
 * Cobalt glyphs carry the field, the brightest cells flare neon yellow, and the pointer leaves a ripple.
 * Cheap by design: ~20 fps, glyphs batched by colour, paused when the tab is hidden, one still frame
 * when the user prefers reduced motion.
 */
const RAMP = ' .:-=+*#%@'
const CELL_W = 11
const CELL_H = 18
const FPS = 20
// Cobalt alpha steps for the ramp; the last bucket is the yellow flare.
const LEVELS = 7

export default function AsciiField({ className = '' }: { className?: string }) {
  const ref = useRef<HTMLCanvasElement>(null)

  useEffect(() => {
    const canvas = ref.current
    const ctx = canvas?.getContext('2d')
    if (!canvas || !ctx) return

    const still = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    const css = getComputedStyle(document.documentElement)
    const cobalt = css.getPropertyValue('--color-cobalt').trim() || '#2b5bff'
    const yellow = css.getPropertyValue('--color-accent').trim() || '#e5ff1f'

    let cols = 0
    let rows = 0
    let raf = 0
    let last = 0
    const pointer = { x: -1e4, y: -1e4, energy: 0 }
    const buckets: { x: number; y: number; ch: string }[][] = Array.from({ length: LEVELS + 1 }, () => [])

    const resize = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2)
      const { width, height } = canvas.getBoundingClientRect()
      canvas.width = Math.round(width * dpr)
      canvas.height = Math.round(height * dpr)
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
      ctx.font = `500 ${CELL_H - 5}px 'JetBrains Mono', ui-monospace, monospace`
      ctx.textBaseline = 'top'
      cols = Math.ceil(width / CELL_W)
      rows = Math.ceil(height / CELL_H)
    }

    const draw = (t: number) => {
      const time = t / 1000
      const { width, height } = canvas.getBoundingClientRect()
      ctx.clearRect(0, 0, width, height)
      for (const b of buckets) b.length = 0

      const cx = cols * 0.62 + Math.sin(time * 0.15) * cols * 0.12
      const cy = rows * 0.35 + Math.cos(time * 0.11) * rows * 0.1
      const px = pointer.x / CELL_W
      const py = pointer.y / CELL_H

      for (let y = 0; y < rows; y++) {
        for (let x = 0; x < cols; x++) {
          const d = Math.hypot(x - cx, (y - cy) * 1.6)
          let v =
            Math.sin(x * 0.07 + time * 0.6) +
            Math.sin(y * 0.13 - time * 0.45) +
            Math.sin((x + y) * 0.045 + time * 0.3) +
            Math.sin(d * 0.16 - time * 1.1)
          v = (v + 4) / 8 // 0..1
          if (pointer.energy > 0.01) {
            const pd = Math.hypot(x - px, (y - py) * 1.6)
            v += Math.max(0, 1 - pd / 14) * 0.5 * pointer.energy * (0.6 + 0.4 * Math.sin(pd * 0.9 - time * 6))
          }
          // Sink the field towards the edges so the content sits on calm ground.
          v *= 0.7 + 0.3 * Math.max(0, 1 - d / (cols * 0.75))
          if (v < 0.28) continue
          const idx = Math.min(RAMP.length - 1, Math.floor(v * RAMP.length))
          const ch = RAMP[idx]
          if (ch === ' ') continue
          const level = v > 0.86 ? LEVELS : Math.min(LEVELS - 1, Math.floor(((v - 0.28) / 0.58) * LEVELS))
          buckets[level].push({ x: x * CELL_W, y: y * CELL_H, ch })
        }
      }

      for (let l = 0; l <= LEVELS; l++) {
        const cells = buckets[l]
        if (!cells.length) continue
        if (l === LEVELS) {
          ctx.globalAlpha = 0.95
          ctx.fillStyle = yellow
        } else {
          ctx.globalAlpha = 0.22 + (l / LEVELS) * 0.7
          ctx.fillStyle = cobalt
        }
        for (const c of cells) ctx.fillText(c.ch, c.x, c.y)
      }
      ctx.globalAlpha = 1
      pointer.energy *= 0.94
    }

    const loop = (t: number) => {
      raf = requestAnimationFrame(loop)
      if (document.hidden || t - last < 1000 / FPS) return
      last = t
      draw(t)
    }

    const onMove = (e: PointerEvent) => {
      const r = canvas.getBoundingClientRect()
      pointer.x = e.clientX - r.left
      pointer.y = e.clientY - r.top
      pointer.energy = 1
    }

    const ro = new ResizeObserver(() => {
      resize()
      if (still) draw(8000)
    })
    ro.observe(canvas)
    resize()
    // Wait for the mono font so the first frame is not drawn in a fallback face.
    void document.fonts?.ready.then(() => {
      resize()
      if (still) draw(8000)
    })

    if (still) {
      draw(8000)
    } else {
      window.addEventListener('pointermove', onMove, { passive: true })
      raf = requestAnimationFrame(loop)
    }

    return () => {
      cancelAnimationFrame(raf)
      ro.disconnect()
      window.removeEventListener('pointermove', onMove)
    }
  }, [])

  return <canvas ref={ref} aria-hidden className={`block h-full w-full ${className}`} />
}
