import { useEffect, useRef } from 'react'
import { subscribeTheme } from '../lib/theme'

/**
 * One-colour stipple of a greyscale image (Atkinson error diffusion), drawn in the ink colour on
 * transparent so the page's paper shows through: the duotone print look.
 *
 * Dithering runs in the browser at `dot` CSS pixels per cell, so the grain stays crisp at every size.
 * The image develops top to bottom once, unless the user prefers reduced motion.
 */
export default function DitherImage({
  src,
  alt,
  dot = 2,
  className = '',
}: {
  src: string
  alt: string
  dot?: number
  className?: string
}) {
  const ref = useRef<HTMLCanvasElement>(null)

  useEffect(() => {
    const canvas = ref.current
    const ctx = canvas?.getContext('2d')
    // Same-origin static assets only: a cross-origin image would taint the canvas (and has no business here).
    if (!canvas || !ctx || !/^\/(?!\/)[\w\-./]+$/.test(src)) return
    const still = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    const inkRgb = () => hex(getComputedStyle(document.documentElement).getPropertyValue('--color-accent').trim())
    let [r, g, b] = inkRgb()
    const img = new Image()
    let raf = 0
    let lastCols = 0
    let revealed = false

    const render = () => {
      const width = canvas.parentElement?.clientWidth ?? 0
      // Snap each cell to whole device pixels so the grain stays even on fractional DPRs.
      const dpr = window.devicePixelRatio || 1
      const cell = Math.max(1, Math.round(dot * dpr))
      const cols = Math.max(1, Math.floor((width * dpr) / cell))
      if (!img.naturalWidth || cols === lastCols) return
      lastCols = cols
      const rows = Math.round((cols * img.naturalHeight) / img.naturalWidth)

      // Sample the source at the cell grid.
      const probe = document.createElement('canvas')
      probe.width = cols
      probe.height = rows
      const pctx = probe.getContext('2d', { willReadFrequently: true })
      if (!pctx) return
      pctx.imageSmoothingQuality = 'high'
      pctx.drawImage(img, 0, 0, cols, rows)
      const src = pctx.getImageData(0, 0, cols, rows).data
      const lum = new Float32Array(cols * rows)
      for (let i = 0; i < lum.length; i++) lum[i] = src[i * 4] * 0.299 + src[i * 4 + 1] * 0.587 + src[i * 4 + 2] * 0.114

      // Atkinson: spread 6/8 of the error, which keeps highlights open and shadows solid.
      const out = new ImageData(cols, rows)
      const px = out.data
      for (let y = 0; y < rows; y++) {
        for (let x = 0; x < cols; x++) {
          const i = y * cols + x
          const old = lum[i]
          const val = old < 128 ? 0 : 255
          const err = (old - val) / 8
          if (val === 0) {
            px[i * 4] = r
            px[i * 4 + 1] = g
            px[i * 4 + 2] = b
            px[i * 4 + 3] = 255
          }
          if (x + 1 < cols) lum[i + 1] += err
          if (x + 2 < cols) lum[i + 2] += err
          if (y + 1 < rows) {
            if (x > 0) lum[i + cols - 1] += err
            lum[i + cols] += err
            if (x + 1 < cols) lum[i + cols + 1] += err
          }
          if (y + 2 < rows) lum[i + 2 * cols] += err
        }
      }

      // Dither at cell resolution, then blit up by an integer factor with no smoothing.
      const grid = document.createElement('canvas')
      grid.width = cols
      grid.height = rows
      const gctx = grid.getContext('2d')
      if (!gctx) return
      gctx.putImageData(out, 0, 0)
      canvas.width = cols * cell
      canvas.height = rows * cell
      canvas.style.width = `${(cols * cell) / dpr}px`
      ctx.imageSmoothingEnabled = false
      const blit = (y0: number, y1: number) =>
        ctx.drawImage(grid, 0, y0, cols, y1 - y0, 0, y0 * cell, cols * cell, (y1 - y0) * cell)
      cancelAnimationFrame(raf)
      if (still || revealed) {
        blit(0, rows)
        return
      }
      // Develop: rows appear top to bottom over ~1.1 s.
      revealed = true
      const start = performance.now()
      let drawn = 0
      const step = (t: number) => {
        const target = Math.min(rows, Math.ceil(((t - start) / 1100) * rows))
        if (target > drawn) {
          blit(drawn, target)
          drawn = target
        }
        if (drawn < rows) raf = requestAnimationFrame(step)
      }
      raf = requestAnimationFrame(step)
    }

    // Theme switch: redraw the same grain in the new ink, without the develop animation.
    const unsubscribe = subscribeTheme(() => {
      ;[r, g, b] = inkRgb()
      lastCols = 0
      render()
    })
    const ro = new ResizeObserver(render)
    img.onload = () => {
      render()
      if (canvas.parentElement) ro.observe(canvas.parentElement)
    }
    img.src = src

    return () => {
      cancelAnimationFrame(raf)
      unsubscribe()
      ro.disconnect()
      img.onload = null
    }
  }, [src, dot])

  return (
    <canvas
      ref={ref}
      role="img"
      aria-label={alt}
      className={`block h-auto max-w-full ${className}`}
    />
  )
}

function hex(color: string): [number, number, number] {
  const m = /^#?([\da-f]{2})([\da-f]{2})([\da-f]{2})$/i.exec(color)
  return m ? [parseInt(m[1], 16), parseInt(m[2], 16), parseInt(m[3], 16)] : [10, 71, 224]
}
