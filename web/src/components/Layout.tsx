import { useRef, type ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { gsap, MOTION_OK, useGSAP } from '../lib/motion'
import { ThemeToggle } from './ThemeToggle'

export const DISCLAIMER =
  'AskMedi gives general health information from cited sources. It is not medical advice, a diagnosis or a prescription. In an emergency, call your local emergency number.'

/** The answer bubble: a chat bubble with a negative-space medical cross — every reply is health information. */
export function Mark({ className = 'size-7' }: { className?: string }) {
  return (
    <svg viewBox="0 0 256 256" aria-hidden className={className}>
      <path
        fill="currentColor"
        fillRule="evenodd"
        d="M28 228V92a64 64 0 0 1 64-64h72a64 64 0 0 1 64 64v72a64 64 0 0 1-64 64ZM106 68v38H68v44h38v38h44v-38h38v-44h-38V68Z"
      />
    </svg>
  )
}

export function Logo({ to = '/' }: { to?: string }) {
  return (
    <Link to={to} className="flex items-center gap-2 rounded-md text-fg" aria-label="AskMedi home">
      <Mark className="size-7 text-accent" />
      <span className="font-display text-lg font-bold tracking-[-0.02em]">AskMedi</span>
    </Link>
  )
}

/** Thin indeterminate bar pinned to the top: instant feedback for anything slower than ~300 ms. */
export function TopProgress({ active }: { active: boolean }) {
  return (
    <div
      role="progressbar"
      aria-hidden={!active}
      aria-label="Loading"
      className={`pointer-events-none fixed inset-x-0 top-0 z-50 h-[3px] overflow-hidden transition-opacity duration-200 ${
        active ? 'opacity-100' : 'opacity-0'
      }`}
    >
      <div className="h-full w-full origin-left animate-progress bg-accent" />
    </div>
  )
}

export function Skeleton({ className = '' }: { className?: string }) {
  return <div aria-hidden className={`skeleton ${className}`} />
}

/** Full-screen placeholder shown while the session is restored. */
export function AppSkeleton() {
  return (
    <div className="flex h-dvh" aria-busy="true" aria-label="Loading AskMedi">
      <TopProgress active />
      <aside className="hidden w-72 flex-col gap-3 border-r border-line p-4 md:flex">
        <Skeleton className="h-9 w-32" />
        <Skeleton className="mt-2 h-11 w-full rounded-full" />
        {Array.from({ length: 6 }, (_, i) => (
          <Skeleton key={i} className="h-8" />
        ))}
      </aside>
      <main className="flex flex-1 flex-col items-center gap-4 px-4 pt-24">
        <Skeleton className="h-8 w-72 max-w-full" />
        <Skeleton className="h-4 w-96 max-w-full" />
        <div className="mt-6 grid w-full max-w-3xl gap-3 sm:grid-cols-2">
          {Array.from({ length: 4 }, (_, i) => (
            <Skeleton key={i} className="h-20 rounded-2xl" />
          ))}
        </div>
      </main>
    </div>
  )
}

/** Centered card used by sign-in, sign-up and consent screens. */
export function CardPage({ title, subtitle, children }: { title: string; subtitle?: string; children: ReactNode }) {
  const root = useRef<HTMLDivElement>(null)
  useGSAP(
    () => {
      const mm = gsap.matchMedia()
      mm.add(MOTION_OK, () => {
        gsap
          .timeline({ defaults: { ease: 'power3.out' } })
          .from('.cp-logo', { y: -10, autoAlpha: 0, duration: 0.5 })
          .from('.cp-card', { y: 20, autoAlpha: 0, duration: 0.6 }, '-=0.25')
      })
      return () => mm.revert()
    },
    { scope: root },
  )
  return (
    <main className="relative grid min-h-dvh place-items-center px-4 py-10">
      <ThemeToggle className="absolute right-4 top-4" />
      <div ref={root} className="w-full max-w-md">
        <div className="cp-logo mb-8 flex justify-center">
          <Logo />
        </div>
        <section className="cp-card panel panel-lead rounded-xl p-7 sm:p-8">
          <h1 className="font-display text-[1.75rem] font-bold tracking-[-0.02em]">{title}</h1>
          {subtitle ? <p className="mt-1.5 text-sm text-muted">{subtitle}</p> : null}
          <div className="mt-6">{children}</div>
        </section>
        <p className="mt-6 text-balance text-center text-sm leading-relaxed text-fg">{DISCLAIMER}</p>
      </div>
    </main>
  )
}

export function Field(props: {
  label: string
  hint?: string
  type?: string
  value: string
  onChange: (v: string) => void
  autoComplete?: string
  minLength?: number
}) {
  return (
    <label className="block">
      <span className="text-sm font-semibold text-fg">{props.label}</span>
      {props.hint ? <span className="ml-1.5 text-xs text-faint">{props.hint}</span> : null}
      <input
        required
        type={props.type ?? 'text'}
        value={props.value}
        autoComplete={props.autoComplete}
        minLength={props.minLength}
        onChange={(e) => props.onChange(e.target.value)}
        className="input mt-1.5"
      />
    </label>
  )
}

export function ErrorText({ error }: { error: string | null }) {
  return error ? (
    <p role="alert" className="rounded-xl border border-danger/40 bg-danger/10 px-3 py-2 text-sm text-danger">
      {error}
    </p>
  ) : null
}

export const primaryButton = 'btn btn-primary w-full'

/** Slim top bar for secondary pages (settings, policies, dashboard). */
export function PageHeader({ children }: { children?: ReactNode }) {
  return (
    <header className="bar sticky top-0 z-30 flex items-center justify-between border-b px-4 py-3 sm:px-6">
      <Logo to="/chat" />
      <nav className="flex items-center gap-2 text-sm">
        <ThemeToggle />
        {children}
        <Link to="/chat" className="btn btn-ghost min-h-9 px-4 text-sm">
          Back to chat
        </Link>
      </nav>
    </header>
  )
}
