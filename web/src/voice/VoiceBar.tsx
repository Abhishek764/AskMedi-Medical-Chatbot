import { Check, Mic, ShieldCheck, X } from 'lucide-react'
import { useEffect, useRef, useState, type KeyboardEvent } from 'react'
import { MOTION_OK } from '../lib/motion'
import { ERROR_TEXT, type Dictation } from './dictation'
import { megabytes } from './model'
import { LEVEL_INTERVAL_MS, type LevelBuffer } from './recorder'

const BAR = 3
const GAP = 3
const FLATTEN_MS = 450

const reducedMotion = () => !window.matchMedia(MOTION_OK).matches

export function MicButton({ onClick }: { onClick: () => void }) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label="Dictate your question"
      title="Voice typing"
      className="grid size-10 shrink-0 place-items-center rounded-full text-muted transition hover:bg-fg/5 hover:text-fg"
    >
      <Mic className="size-5" aria-hidden />
    </button>
  )
}

/** Consent, download progress and errors: the states that show a note instead of the text box. */
export function VoiceNotice(props: {
  state: Dictation
  onAgree(): void
  onCancel(): void
  onDismiss(): void
}) {
  const { state } = props
  if (state.kind === 'needsModel') {
    return (
      <div className="m-2.5 rounded-xl border border-line bg-tint p-3.5 text-sm">
        <p className="flex items-center gap-2 font-medium text-fg">
          <ShieldCheck className="size-4 text-accent" aria-hidden />
          Voice typing stays on your device
        </p>
        <p className="mt-1.5 leading-relaxed text-muted">
          What you say is turned into text right here in your browser and never leaves it. This needs a one-time download
          of about {megabytes(state.bytes)} MB, kept on this device.
        </p>
        <div className="mt-3 flex gap-2">
          <button type="button" onClick={props.onAgree} className="btn btn-primary min-h-10 px-4 text-sm">
            Download
          </button>
          <button type="button" onClick={props.onCancel} className="btn btn-ghost min-h-10 px-4 text-sm">
            Not now
          </button>
        </div>
      </div>
    )
  }
  if (state.kind === 'downloading') {
    const pct = Math.round(state.progress * 100)
    return (
      <div className="m-2.5 rounded-xl border border-line bg-tint p-3.5 text-sm">
        <div className="flex items-center justify-between gap-3">
          <p className="font-medium text-fg">Downloading the voice model… {pct}%</p>
          <button type="button" onClick={props.onCancel} className="btn btn-ghost min-h-10 px-4 text-sm">
            Cancel
          </button>
        </div>
        <div
          role="progressbar"
          aria-label="Voice model download"
          aria-valuemin={0}
          aria-valuemax={100}
          aria-valuenow={pct}
          className="mt-2 h-1.5 overflow-hidden rounded-full bg-fg/10"
        >
          <div className="h-full rounded-full bg-accent transition-[width] duration-200" style={{ width: `${pct}%` }} />
        </div>
      </div>
    )
  }
  if (state.kind === 'error') {
    return (
      <div role="alert" className="m-2.5 flex items-start gap-2 rounded-xl border border-danger/30 bg-danger/10 px-3 py-2 text-sm text-danger">
        <p className="flex-1 leading-relaxed">{ERROR_TEXT[state.reason]}</p>
        <button type="button" onClick={props.onDismiss} aria-label="Dismiss" className="grid size-8 shrink-0 place-items-center rounded-lg hover:bg-danger/15">
          <X className="size-4" aria-hidden />
        </button>
      </div>
    )
  }
  return null
}

const clock = (ms: number) => {
  const s = Math.max(0, Math.floor(ms / 1000))
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`
}

/** Replaces the text box while recording and while the text is being made. */
export function VoiceBar(props: {
  state: Extract<Dictation, { kind: 'recording' | 'transcribing' }>
  levels: LevelBuffer
  tall: boolean
  onStop(): void
  onCancel(): void
}) {
  const { state } = props
  const recording = state.kind === 'recording'
  const root = useRef<HTMLDivElement>(null)
  const [reduced] = useState(reducedMotion)
  const [now, setNow] = useState(() => Date.now())

  useEffect(() => root.current?.focus(), [])
  useEffect(() => {
    if (!recording) return
    const id = window.setInterval(() => setNow(Date.now()), 250)
    return () => window.clearInterval(id)
  }, [recording])

  const onKey = (e: KeyboardEvent) => {
    if (!recording) return
    if (e.key === 'Escape') {
      e.preventDefault()
      props.onCancel()
    } else if (e.key === 'Enter' && e.target === e.currentTarget) {
      e.preventDefault()
      props.onStop()
    }
  }

  return (
    <div
      ref={root}
      tabIndex={-1}
      onKeyDown={onKey}
      aria-label={recording ? 'Recording. Press Enter to finish, Escape to cancel.' : 'Turning your voice into text'}
      className={`flex items-center gap-2 px-2.5 pt-2.5 outline-none ${props.tall ? 'min-h-24' : 'min-h-14'}`}
    >
      {recording ? (
        <button
          type="button"
          onClick={props.onCancel}
          aria-label="Cancel recording"
          className="grid size-10 shrink-0 place-items-center rounded-full text-muted transition hover:bg-fg/5 hover:text-fg"
        >
          <X className="size-5" aria-hidden />
        </button>
      ) : null}
      {reduced ? (
        <Meter levels={props.levels} live={recording} />
      ) : (
        <Waveform levels={props.levels} live={recording} />
      )}
      {recording ? (
        <>
          <span className="w-11 shrink-0 text-right text-sm tabular-nums text-muted">{clock(now - state.startedAt)}</span>
          <button
            type="button"
            onClick={props.onStop}
            aria-label="Done, turn my voice into text"
            className="btn btn-primary size-10 shrink-0 rounded-full p-0"
          >
            <Check className="size-5" strokeWidth={2.5} aria-hidden />
          </button>
        </>
      ) : (
        <span className="shrink-0 pr-2 text-sm text-muted motion-safe:animate-shimmer">Transcribing…</span>
      )}
    </div>
  )
}

const accent = () => getComputedStyle(document.documentElement).getPropertyValue('--color-accent').trim() || '#1d6b50'

/** Rounded bars from the mic level, newest on the right, drawn straight from the level buffer each frame. */
function Waveform({ levels, live }: { levels: LevelBuffer; live: boolean }) {
  const canvas = useRef<HTMLCanvasElement>(null)
  useEffect(() => {
    const el = canvas.current
    const g = el?.getContext('2d')
    if (!el || !g) return
    let raf = 0
    let color = accent()
    let frames = 0
    const stoppedAt = performance.now()
    const draw = (t: number) => {
      const dpr = window.devicePixelRatio || 1
      const w = el.clientWidth
      const h = el.clientHeight
      if (el.width !== Math.round(w * dpr) || el.height !== Math.round(h * dpr)) {
        el.width = Math.round(w * dpr)
        el.height = Math.round(h * dpr)
      }
      if (frames++ % 30 === 0) color = accent()
      g.setTransform(dpr, 0, 0, dpr, 0, 0)
      g.clearRect(0, 0, w, h)
      g.fillStyle = color
      const step = BAR + GAP
      const count = Math.min(levels.data.length - 1, Math.ceil(w / step) + 1)
      const slide = live ? Math.min(1, (t - levels.lastPushAt) / LEVEL_INTERVAL_MS) * step : 0
      const flat = live ? 0 : Math.min(1, (t - stoppedAt) / FLATTEN_MS)
      for (let i = 0; i < count; i++) {
        const level = levels.at(levels.data.length - count + i)
        const amp = Math.min(1, Math.pow(level * 6, 0.7)) * (1 - flat)
        const bar = Math.max(BAR, amp * h)
        const x = w - (count - i) * step + step - slide - BAR
        if (x + BAR < 0) continue
        g.beginPath()
        g.roundRect(x, (h - bar) / 2, BAR, bar, BAR / 2)
        g.fill()
      }
      raf = requestAnimationFrame(draw)
    }
    raf = requestAnimationFrame(draw)
    return () => cancelAnimationFrame(raf)
  }, [levels, live])
  return <canvas ref={canvas} aria-hidden className="h-10 min-w-0 flex-1" />
}

/** The reduced-motion stand-in: one bar that follows the voice level, nothing scrolls. */
function Meter({ levels, live }: { levels: LevelBuffer; live: boolean }) {
  const fill = useRef<HTMLDivElement>(null)
  useEffect(() => {
    let raf = 0
    const tick = () => {
      const amp = live ? Math.min(1, Math.pow(levels.latest * 6, 0.7)) : 0
      if (fill.current) fill.current.style.transform = `scaleX(${amp})`
      raf = requestAnimationFrame(tick)
    }
    raf = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(raf)
  }, [levels, live])
  return (
    <div aria-hidden className="h-2 min-w-0 flex-1 overflow-hidden rounded-full bg-fg/10">
      <div ref={fill} className="h-full origin-left rounded-full bg-accent" style={{ transform: 'scaleX(0)' }} />
    </div>
  )
}
