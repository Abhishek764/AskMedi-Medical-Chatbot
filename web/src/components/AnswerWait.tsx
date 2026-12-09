import { Check } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'

/**
 * What the reader sees between sending a question and the first sentence: the elevator mirror.
 * The wait is the same; it feels shorter when there is something true to watch and something to do.
 *
 * - The real pipeline, step by step, driven by the server's status events (never faked ahead).
 * - The three sources lighting up in turn while the library is searched.
 * - A running clock, so the wait is a number, not a guess.
 * - If nothing has moved after a few seconds, the honest reason (the free server is waking up,
 *   about a minute) and an optional breathing guide to follow meanwhile.
 *
 * Motion is transform and opacity only, on a handful of small elements, so it stays smooth on a
 * one-core CPU; under reduced motion everything holds still and the words carry the state.
 */

const STEPS = [
  { key: 'safety', label: 'Safety rules', detail: 'Emergency, crisis and medicine checks' },
  { key: 'retrieving', label: 'Searching 1,677 documents', detail: 'By keyword and by meaning at once' },
  { key: 'checking sources', label: 'Checking each passage', detail: 'Only passages that answer the question' },
  { key: 'writing', label: 'Writing a cited answer', detail: 'Every sentence tied to its source' },
] as const

const SOURCES = ['MedlinePlus', 'FDA drug labels', 'PubMed Central']

/** After this long with no stage past the first, the server is most likely waking from sleep. */
const COLD_AFTER_MS = 6000

function stepIndex(stage?: string): number {
  const s = (stage ?? '').toLowerCase()
  if (s.startsWith('checking')) return 2
  if (s.startsWith('retriev') || s.startsWith('search')) return 1
  if (s.startsWith('writ') || s.startsWith('generat')) return 3
  return 0
}

export function AnswerWait({ stage }: { stage?: string }) {
  const active = stepIndex(stage)
  const started = useRef(performance.now())
  const [elapsed, setElapsed] = useState(0)
  const [breathing, setBreathing] = useState(false)

  // Ten ticks a second is plenty for a clock showing tenths; nothing else re-renders on it.
  useEffect(() => {
    const t = window.setInterval(() => setElapsed(performance.now() - started.current), 100)
    return () => window.clearInterval(t)
  }, [])

  const cold = active === 0 && elapsed > COLD_AFTER_MS
  const seconds = (elapsed / 1000).toFixed(1)

  return (
    <div aria-live="polite" aria-busy="true" className="space-y-4">
      <div className="flex items-center gap-3">
        <span aria-hidden className="wait-orb" />
        <p className="min-w-0 flex-1 font-display text-[0.95rem] font-semibold text-fg">{STEPS[active].label}…</p>
        <span className="font-mono text-xs tabular-nums text-faint" aria-label={`${seconds} seconds`}>
          {seconds} s
        </span>
      </div>

      <ol className="grid gap-1.5">
        {STEPS.map((step, i) => {
          const state = i < active ? 'done' : i === active ? 'now' : 'next'
          return (
            <li key={step.key} className={`wait-step wait-step--${state}`}>
              <span aria-hidden className="wait-step__dot">
                {state === 'done' ? <Check className="size-3" strokeWidth={3} /> : null}
              </span>
              <span className="min-w-0">
                <span className="block text-sm font-medium">{step.label}</span>
                {state === 'now' ? <span className="block text-xs text-faint">{step.detail}</span> : null}
              </span>
            </li>
          )
        })}
      </ol>

      {active === 1 ? (
        <div aria-hidden className="flex flex-wrap gap-1.5">
          {SOURCES.map((s, i) => (
            <span key={s} className="wait-source" style={{ animationDelay: `${i * 0.45}s` }}>
              {s}
            </span>
          ))}
        </div>
      ) : null}

      {cold ? (
        <div className="rounded-xl border border-line bg-tint p-3.5">
          <p className="text-sm text-fg">
            The free server is waking up after a quiet spell. The first answer can take about a minute; the next
            ones are quick.
          </p>
          {breathing ? (
            <Breathe onStop={() => setBreathing(false)} />
          ) : (
            <button type="button" onClick={() => setBreathing(true)} className="link mt-2 text-sm">
              Breathe along while you wait
            </button>
          )}
        </div>
      ) : null}
    </div>
  )
}

/** Box-free calm breathing: 4 s in, 4 s out, the circle growing and shrinking with the words. */
function Breathe({ onStop }: { onStop: () => void }) {
  const [phase, setPhase] = useState<'in' | 'out'>('in')
  useEffect(() => {
    const t = window.setInterval(() => setPhase((p) => (p === 'in' ? 'out' : 'in')), 4000)
    return () => window.clearInterval(t)
  }, [])
  return (
    <div className="mt-3 flex items-center gap-4">
      <span aria-hidden className={`breathe breathe--${phase}`} />
      <p className="flex-1 font-display text-base font-semibold text-fg" aria-live="polite">
        {phase === 'in' ? 'Breathe in…' : 'Breathe out…'}
      </p>
      <button type="button" onClick={onStop} className="text-xs text-faint underline underline-offset-2 hover:text-fg">
        Stop
      </button>
    </div>
  )
}
