import {
  ArrowUp,
  BadgeCheck,
  ChevronRight,
  FileSearch,
  FlaskConical,
  LayoutDashboard,
  LogOut,
  Menu,
  PlusCircle,
  Pill,
  Settings as SettingsIcon,
  Square,
  Stethoscope,
  Trash2,
  X,
} from 'lucide-react'
import { useCallback, useEffect, useLayoutEffect, useRef, useState, type FormEvent, type KeyboardEvent, type ReactNode } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api } from '../api/client'
import { ApiError, type Conversation } from '../api/types'
import { useAuth } from '../auth/AuthContext'
import { DISCLAIMER, Logo, Mark, Skeleton, TopProgress } from '../components/Layout'
import { ThemeToggle } from '../components/ThemeToggle'
import { gsap, MOTION_OK, useGSAP } from '../lib/motion'
import { Turn, TurnSkeleton, type TurnModel } from '../components/Turn'
import { applyEvent, pendingAssistant, turnsFromMessages, userTurn } from '../components/turns'
import { useDictation } from '../voice/useDictation'
import { appendDictation } from '../voice/transcript'
import { MicButton, VoiceBar, VoiceNotice } from '../voice/VoiceBar'

// Short pills under the composer: a label people scan, the full question it asks.
const EXAMPLES = [
  { icon: Stethoscope, label: 'Dengue symptoms', q: 'What are the symptoms of dengue?' },
  { icon: Pill, label: 'Metformin side effects', q: 'What are the common side effects of metformin?' },
  { icon: FileSearch, label: 'How TB spreads', q: 'How is tuberculosis spread?' },
  { icon: FlaskConical, label: 'Vitamin D evidence', q: 'Is there evidence that vitamin D supplements help?' },
]

const MAX = 1000

export default function Chat() {
  const { id } = useParams()
  const navigate = useNavigate()
  const { user, logout } = useAuth()
  const [conversations, setConversations] = useState<Conversation[] | null>(null)
  const [turns, setTurns] = useState<TurnModel[]>([])
  const [loadingConv, setLoadingConv] = useState(false)
  const [input, setInput] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [menuOpen, setMenuOpen] = useState(false)
  const abort = useRef<AbortController | null>(null)
  const bottom = useRef<HTMLDivElement>(null)
  const box = useRef<HTMLTextAreaElement>(null)
  // A conversation this page just created and is streaming into: its URL change must not
  // reload it from the server, or the empty server copy would replace the live reply.
  const justCreated = useRef<string | null>(null)
  // Set when dictation adds text: the box takes focus once it is back on screen.
  const refocus = useRef(false)
  const dictation = useDictation((text) => {
    refocus.current = true
    setInput((cur) => appendDictation(cur, text, MAX))
  })
  const voiceKind = dictation.state.kind
  const voiceBusy = voiceKind === 'recording' || voiceKind === 'transcribing'

  const loadList = useCallback(
    () =>
      api
        .listConversations()
        .then(setConversations)
        .catch(() => setConversations((c) => c ?? [])),
    [],
  )
  useEffect(() => {
    loadList()
  }, [loadList])

  useEffect(() => {
    setError(null)
    if (!id) return setTurns([])
    if (id === justCreated.current) {
      justCreated.current = null
      return
    }
    setLoadingConv(true)
    api
      .getConversation(id)
      .then((c) => setTurns(turnsFromMessages(c.messages)))
      .catch(() => navigate('/chat', { replace: true }))
      .finally(() => setLoadingConv(false))
  }, [id, navigate])

  useEffect(() => {
    bottom.current?.scrollIntoView({ behavior: 'smooth', block: 'end' })
  }, [turns])

  // Grow the composer with its content, up to a cap.
  useLayoutEffect(() => {
    const el = box.current
    if (!el) return
    el.style.height = 'auto'
    el.style.height = `${Math.min(el.scrollHeight, 200)}px`
  }, [input, voiceKind])

  useEffect(() => {
    const el = box.current
    if (voiceKind !== 'idle' || !refocus.current || !el) return
    refocus.current = false
    el.focus()
    el.setSelectionRange(el.value.length, el.value.length)
  }, [voiceKind])

  const ask = async (question: string, answer?: { step: number; choices: string[] }) => {
    const q = question.trim()
    if (!q || busy) return
    setBusy(true)
    setError(null)
    setInput('')
    let convId = id
    // Show the question and the live wait at once: creating the conversation is the slow step when
    // the free server is waking, and an empty screen is what makes a wait feel long.
    const key = crypto.randomUUID()
    setTurns((t) => [...t, userTurn(`${key}-q`, q), pendingAssistant(key)])
    try {
      if (!convId) {
        convId = (await api.createConversation()).id
        justCreated.current = convId
        navigate(`/chat/${convId}`, { replace: true })
      }
      abort.current = new AbortController()
      for await (const ev of api.ask(convId, answer ?? q, abort.current.signal)) {
        setTurns((t) => t.map((turn) => (turn.key === key ? applyEvent(turn, ev) : turn)))
      }
      loadList()
    } catch (err) {
      if ((err as Error).name !== 'AbortError') {
        setError(err instanceof ApiError ? err.message : 'Connection problem. Check your network and send again.')
        const created = Boolean(convId)
        setTurns((t) => t.filter((turn) => turn.status !== 'streaming' && (created || turn.key !== `${key}-q`)))
        // The conversation never started: put the question back so it can be sent again in one tap.
        if (!created) setInput(q)
      }
    } finally {
      setBusy(false)
      abort.current = null
    }
  }

  const submit = (e: FormEvent) => {
    e.preventDefault()
    void ask(input)
  }
  const onKey = (e: KeyboardEvent<HTMLTextAreaElement>) => {
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault()
      void ask(input)
    }
  }

  const remove = async (convId: string) => {
    await api.deleteConversation(convId)
    if (convId === id) navigate('/chat')
    loadList()
  }

  const close = () => setMenuOpen(false)
  const initial = (user?.email ?? '?').charAt(0).toUpperCase()
  const empty = !loadingConv && turns.length === 0

  const errorNote = error ? (
    <p role="alert" className="mb-2 rounded-xl border border-danger/30 bg-danger/10 px-3 py-2 text-sm text-danger">
      {error}
    </p>
  ) : null

  // One composer: large and centred on a new chat, a slim bar under the conversation.
  const composer = (big: boolean) => (
    <div
      className={`rounded-2xl border border-line bg-canvas text-left transition-[box-shadow,border-color] focus-within:border-accent/50 focus-within:ring-4 focus-within:ring-accent/10 ${
        big ? 'shadow-[var(--shadow-lift)]' : 'shadow-[var(--shadow-card)]'
      }`}
    >
      <VoiceNotice
        state={dictation.state}
        onAgree={dictation.agree}
        onCancel={dictation.cancel}
        onDismiss={dictation.dismiss}
      />
      <p role="status" className="sr-only">
        {voiceKind === 'recording' ? 'Recording' : voiceKind === 'transcribing' ? 'Turning your voice into text' : ''}
      </p>
      {dictation.state.kind === 'recording' || dictation.state.kind === 'transcribing' ? (
        <VoiceBar
          state={dictation.state}
          levels={dictation.levels}
          tall={big}
          onStop={dictation.stop}
          onCancel={dictation.cancel}
        />
      ) : (
        <textarea
          ref={box}
          value={input}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={onKey}
          rows={big ? 3 : 1}
          maxLength={MAX}
          placeholder="Ask a health or medicine question…"
          aria-label="Your question"
          className={`block max-h-[200px] w-full resize-none bg-transparent px-4 pt-3.5 text-base text-fg outline-none placeholder:text-faint ${
            big ? 'min-h-24' : 'min-h-11'
          }`}
        />
      )}
      <div className="flex items-center justify-between gap-2 px-2.5 pb-2.5">
        <span className="inline-flex items-center gap-1.5 rounded-full bg-accent/10 px-2.5 py-1 text-xs font-medium text-accent">
          <BadgeCheck className="size-3.5" aria-hidden />
          Cited answers
        </span>
        {busy ? (
          <button
            type="button"
            onClick={() => abort.current?.abort()}
            aria-label="Stop answering"
            className="btn btn-ghost size-10 shrink-0 rounded-full p-0"
          >
            <Square className="size-4 fill-current" />
          </button>
        ) : (
          <div className="flex items-center gap-1">
            {dictation.supported && !voiceBusy && voiceKind !== 'downloading' ? <MicButton onClick={dictation.tap} /> : null}
            <button
              disabled={!input.trim() || voiceBusy}
              aria-label="Send"
              className="btn btn-primary size-10 shrink-0 rounded-full p-0 disabled:bg-fg/10 disabled:text-faint disabled:opacity-100"
            >
              <ArrowUp className="size-5" strokeWidth={2.5} />
            </button>
          </div>
        )}
      </div>
    </div>
  )

  return (
    <div className="flex h-dvh text-fg">
      <TopProgress active={busy || loadingConv || conversations === null} />

      {menuOpen ? (
        <button
          aria-label="Close menu"
          onClick={close}
          className="fixed inset-0 z-20 bg-fg/40 md:hidden"
        />
      ) : null}

      <aside
        className={`${menuOpen ? 'translate-x-0' : '-translate-x-full'} fixed inset-y-0 left-0 z-30 flex w-64 flex-col bg-ink transition-transform duration-200 ease-out md:static md:translate-x-0`}
      >
        <div className="flex items-center justify-between p-4">
          <Logo to="/chat" />
          <div className="flex items-center gap-1">
            <ThemeToggle />
            <button className="btn min-h-10 px-2 text-muted hover:text-fg md:hidden" onClick={close} aria-label="Close menu">
              <X className="size-5" />
            </button>
          </div>
        </div>
        <Link
          to="/chat"
          onClick={close}
          className="mx-2 flex min-h-10 items-center gap-2.5 rounded-lg px-3 text-sm font-medium text-accent transition hover:bg-accent/8"
        >
          <PlusCircle className="size-4" aria-hidden />
          New chat
        </Link>

        <p className="mt-6 px-5 text-[0.6875rem] font-semibold uppercase tracking-[0.08em] text-faint">Recent</p>
        <nav className="mt-2 flex-1 space-y-0.5 overflow-y-auto px-2 pb-2" aria-label="Conversations">
          {conversations === null ? (
            Array.from({ length: 6 }, (_, i) => <Skeleton key={i} className="mx-2 my-2 h-5" />)
          ) : conversations.length === 0 ? (
            <p className="px-3 py-2 text-sm text-faint">Your questions will appear here.</p>
          ) : (
            conversations.map((c) => {
              const current = c.id === id
              return (
                <div
                  key={c.id}
                  className={`group relative flex items-center rounded-lg transition-colors ${
                    current ? 'bg-fg/[0.06] text-fg' : 'text-muted hover:bg-fg/[0.04] hover:text-fg'
                  }`}
                >
                  <Link
                    to={`/chat/${c.id}`}
                    onClick={close}
                    aria-current={current ? 'page' : undefined}
                    className="flex-1 truncate px-3 py-2 text-sm"
                    title={c.title}
                  >
                    {c.title}
                  </Link>
                  <button
                    onClick={() => remove(c.id)}
                    aria-label={`Delete ${c.title}`}
                    className="mr-1 grid size-8 shrink-0 place-items-center rounded-lg text-faint transition hover:bg-danger/15 hover:text-danger focus-visible:opacity-100 md:opacity-0 md:group-hover:opacity-100"
                  >
                    <Trash2 className="size-4" />
                  </button>
                </div>
              )
            })
          )}
        </nav>

        <div className="p-3">
          <div className="flex items-center gap-3 rounded-lg px-2 py-2">
            <span className="grid size-9 shrink-0 place-items-center rounded-full bg-accent/12 font-display font-medium text-accent">
              {initial}
            </span>
            <div className="min-w-0">
              <p className="truncate text-sm text-fg" title={user?.email}>
                {user?.email}
              </p>
              <p className="text-[0.6875rem] font-medium uppercase tracking-[0.08em] text-faint">{user?.role ?? 'member'}</p>
            </div>
            <ChevronRight className="ml-auto size-4 shrink-0 text-faint" aria-hidden />
          </div>
          <div className="mt-1 grid gap-0.5 text-sm">
            <SideLink to="/settings" icon={SettingsIcon} label="Settings" onClick={close} />
            <SideLink to="/policies" icon={FileSearch} label="Policy demo" onClick={close} />
            {user?.role === 'admin' ? (
              <SideLink to="/admin" icon={LayoutDashboard} label="Dashboard" onClick={close} />
            ) : null}
            <button
              onClick={() => logout().then(() => navigate('/'))}
              className="flex items-center gap-3 rounded-lg px-2 py-2 text-left text-muted transition hover:bg-fg/5 hover:text-fg"
            >
              <LogOut className="size-4" aria-hidden />
              Sign out
            </button>
          </div>
        </div>
      </aside>

      <main className="relative flex min-w-0 flex-1 flex-col bg-canvas md:my-2 md:mr-2 md:rounded-2xl md:border md:border-line md:shadow-[var(--shadow-card)]">
        <header className="flex items-center gap-2 border-b border-line px-3 py-2.5 md:hidden">
          <button className="btn min-h-10 px-2" onClick={() => setMenuOpen(true)} aria-label="Open menu">
            <Menu className="size-5" />
          </button>
          <Logo to="/chat" />
          <ThemeToggle className="ml-auto" />
        </header>

        {empty ? (
          <form onSubmit={submit} className="flex flex-1 flex-col overflow-y-auto px-4">
            <div className="m-auto w-full max-w-2xl py-10">
              <EmptyState composer={composer(true)} error={errorNote} onAsk={(q) => void ask(q)} />
            </div>
            <p className="mx-auto max-w-2xl pb-4 text-center text-xs leading-relaxed text-faint">{DISCLAIMER}</p>
          </form>
        ) : (
          <>
            <div className="flex-1 overflow-y-auto">
              <div className="mx-auto max-w-3xl space-y-5 px-4 pb-44 pt-8">
                {loadingConv ? (
                  <TurnSkeleton />
                ) : (
                  turns.map((t, i) => (
                    <Turn
                      key={t.key}
                      turn={t}
                      active={!busy && i === turns.length - 1}
                      onAnswer={(step, choices, labels) => ask(labels.join(', '), { step, choices })}
                    />
                  ))
                )}
                <div ref={bottom} />
              </div>
            </div>

            <form
              onSubmit={submit}
              className="pointer-events-none absolute inset-x-0 bottom-0 rounded-b-2xl bg-gradient-to-t from-canvas via-canvas/90 to-transparent px-3 pb-3 pt-10 sm:px-4"
            >
              <div className="pointer-events-auto mx-auto max-w-3xl">
                {errorNote}
                {composer(false)}
                <p className="mt-2 flex justify-between gap-4 px-1 text-xs leading-relaxed text-faint">
                  <span>{DISCLAIMER}</span>
                  {input.length > MAX * 0.8 ? (
                    <span className="shrink-0 tabular-nums">
                      {input.length}/{MAX}
                    </span>
                  ) : null}
                </p>
              </div>
            </form>
          </>
        )}
      </main>
    </div>
  )
}

function SideLink(props: { to: string; icon: typeof SettingsIcon; label: string; onClick: () => void }) {
  const Icon = props.icon
  return (
    <Link
      to={props.to}
      onClick={props.onClick}
      className="flex items-center gap-3 rounded-lg px-2 py-2 text-muted transition hover:bg-fg/5 hover:text-fg"
    >
      <Icon className="size-4" aria-hidden />
      {props.label}
    </Link>
  )
}

function EmptyState({
  composer,
  error,
  onAsk,
}: {
  composer: ReactNode
  error: ReactNode
  onAsk: (q: string) => void
}) {
  const root = useRef<HTMLDivElement>(null)
  useGSAP(
    () => {
      const mm = gsap.matchMedia()
      mm.add(MOTION_OK, () => {
        gsap
          .timeline({ defaults: { ease: 'power3.out' } })
          .from('.es-mark, .es-title, .es-box', { y: 14, autoAlpha: 0, duration: 0.5, stagger: 0.06 })
      })
      return () => mm.revert()
    },
    { scope: root },
  )
  return (
    <div ref={root} className="text-center">
      <span className="es-mark mx-auto grid size-11 place-items-center rounded-xl bg-accent text-accent-ink">
        <Mark className="size-6" />
      </span>
      <h1 className="es-title mt-5 font-display text-3xl font-medium tracking-[-0.02em] text-fg sm:text-4xl">
        How can I help with your health today?
      </h1>
      <div className="es-box mt-7">
        {error}
        {composer}
      </div>
      <div className="mt-4 flex flex-wrap justify-center gap-2">
        {EXAMPLES.map(({ icon: Icon, label, q }, i) => (
          <button
            key={q}
            style={{ animationDelay: `${280 + i * 50}ms` }}
            type="button"
            onClick={() => onAsk(q)}
            title={q}
            className="es-chip inline-flex min-h-10 items-center gap-2 rounded-full border border-line bg-canvas px-3.5 text-sm text-fg transition hover:-translate-y-px hover:border-fg/25 hover:shadow-[var(--shadow-card)]"
          >
            <Icon className="size-4 text-muted" aria-hidden />
            {label}
          </button>
        ))}
      </div>
    </div>
  )
}
