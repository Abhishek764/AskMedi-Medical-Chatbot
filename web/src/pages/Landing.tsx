import { ArrowRight } from 'lucide-react'
import { useRef } from 'react'
import { Link } from 'react-router-dom'
import DitherImage from '../components/DitherImage'
import { DISCLAIMER, Logo, Mark } from '../components/Layout'
import { gsap, MOTION_OK, useGSAP } from '../lib/motion'

const POINTS = [
  [
    'Trusted sources only',
    'MedlinePlus health topics, FDA drug labels and peer-reviewed research reviews. Nothing scraped from forums.',
  ],
  ['Every sentence is cited', 'Tap a number to see exactly which document and section a claim came from.'],
  ['Says "I don\'t know"', 'When the sources don\'t cover your question, AskMedi tells you instead of guessing.'],
  ['Safety comes first', 'Emergency and crisis messages get helpline numbers straight away, not a chat reply.'],
]

// The real pipeline, in order: numbering here carries meaning.
const STEPS = [
  ['You ask', 'A question about a condition, a symptom or a medicine, in your own words.'],
  ['It searches 1,677 documents', 'Keyword and meaning search across the medical library, then the best passages are ranked.'],
  ['Every sentence is checked', 'Claims the sources don\'t support are dropped. What is left comes back with its citations.'],
]

const SOURCES = [
  ['1,000+', 'MedlinePlus topics'],
  ['300+', 'FDA drug labels'],
  ['359', 'research reviews'],
]

const ART_CREDIT = 'https://commons.wikimedia.org/wiki/File:Dresden,_Deutsches_Hygiene-Museum,_anatomisches_Modell,_Herz.jpg'

function Cite({ n }: { n: number }) {
  return <sup className="ml-0.5 font-mono text-[10px] font-semibold text-accent">[{n}]</sup>
}

/** A real answer, as it appears in the app: the page shows the product instead of describing it. */
function DemoAnswer() {
  return (
    <figure className="panel rounded-3xl p-6 sm:p-8">
      <p className="ml-auto w-fit max-w-[85%] rounded-2xl rounded-br-md bg-accent px-4 py-2 text-sm font-medium text-accent-ink">
        What are the symptoms of dengue?
      </p>
      <blockquote className="mt-5 text-[0.9375rem] leading-relaxed text-fg">
        Dengue usually starts with a sudden high fever, severe headache and pain behind the eyes
        <Cite n={1} />. Muscle and joint pain, nausea and a rash are also common
        <Cite n={1} />
        <Cite n={2} />.
      </blockquote>
      <figcaption className="mt-5 space-y-1 border-t border-line pt-4 font-mono text-xs text-muted">
        <p>[1] Dengue Fever · MedlinePlus</p>
        <p>[2] Dengue: clinical review · PMC</p>
      </figcaption>
    </figure>
  )
}

export default function Landing() {
  const root = useRef<HTMLDivElement>(null)

  useGSAP(
    () => {
      const mm = gsap.matchMedia()
      mm.add(MOTION_OK, () => {
        gsap
          .timeline({ defaults: { ease: 'power3.out' } })
          .from('.hero-line', { y: 24, autoAlpha: 0, duration: 0.7, stagger: 0.08 })
        gsap.utils.toArray<HTMLElement>('.reveal').forEach((el) => {
          gsap.from(el, {
            y: 24,
            autoAlpha: 0,
            duration: 0.7,
            ease: 'power3.out',
            scrollTrigger: { trigger: el, start: 'top 88%', once: true },
          })
        })
      })
      return () => mm.revert()
    },
    { scope: root },
  )

  return (
    <div ref={root} className="min-h-dvh overflow-x-clip">
      <header className="mx-auto flex max-w-7xl items-center justify-between px-5 py-6 sm:px-10">
        <Logo />
        <nav className="flex items-center gap-2 text-sm sm:gap-4">
          <Link to="/login" className="px-2 font-semibold text-fg hover:underline">
            Sign in
          </Link>
          <Link to="/register" className="btn btn-ghost min-h-10 px-4 text-sm">
            Get started <ArrowRight className="size-4" aria-hidden />
          </Link>
        </nav>
      </header>

      <main>
        <section className="mx-auto grid max-w-7xl items-center gap-6 px-5 pt-6 sm:px-10 lg:grid-cols-[1fr_1.05fr] lg:pt-2">
          <div className="lg:pb-10">
            <p className="hero-line eyebrow eyebrow-rule">Health questions, answered</p>
            <h1 className="hero-line mt-6 font-display text-[2.75rem] font-extrabold leading-[0.98] tracking-[-0.035em] text-accent sm:text-6xl xl:text-7xl">
              Answers with
              <br />
              the sources
              <br />
              showing.
            </h1>
            <p className="hero-line mt-7 max-w-md text-lg leading-relaxed text-fg">
              Ask about a condition, a symptom or a medicine. AskMedi answers in plain language from trusted medical
              sources and shows where every sentence came from.
            </p>
            <div className="hero-line mt-9 flex flex-wrap items-center gap-x-6 gap-y-4">
              <Link to="/register" className="btn btn-primary h-13 px-7 text-base">
                Ask your first question <ArrowRight className="size-4" aria-hidden />
              </Link>
              <Link to="/login" className="link text-base">
                I have an account
              </Link>
            </div>
          </div>
          <div className="mx-auto w-full max-w-[680px]">
            <DitherImage
              src="/art/heart-tone.jpg"
              alt="Stippled illustration of an anatomical model of the human heart"
              dot={2}
              className="mx-auto"
            />
          </div>
        </section>

        <section aria-label="What AskMedi reads" className="mx-auto max-w-7xl px-5 sm:px-10">
          <dl className="grid grid-cols-3 border-y-[1.5px] border-fg">
            {SOURCES.map(([n, label], i) => (
              <div key={label} className={`py-6 sm:py-8 ${i ? 'border-l-[1.5px] border-fg pl-4 sm:pl-8' : ''}`}>
                <dt className="sr-only">{label}</dt>
                <dd className="font-display text-3xl font-extrabold tracking-tight text-accent sm:text-5xl">{n}</dd>
                <dd className="mt-1 text-sm font-medium text-fg">{label}</dd>
              </div>
            ))}
          </dl>
        </section>

        <section aria-labelledby="answer" className="mx-auto mt-28 grid max-w-7xl gap-12 px-5 sm:px-10 lg:grid-cols-2 lg:items-center">
          <div className="reveal">
            <p className="eyebrow eyebrow-rule">What you get</p>
            <h2 id="answer" className="mt-5 font-display text-3xl font-extrabold tracking-tight text-accent sm:text-5xl">
              Built to be checked, not trusted blindly.
            </h2>
            <ul className="mt-10 grid gap-x-10 gap-y-8 sm:grid-cols-2">
              {POINTS.map(([title, body]) => (
                <li key={title} className="border-t-[1.5px] border-fg pt-4">
                  <h3 className="font-display font-bold text-fg">{title}</h3>
                  <p className="mt-1.5 text-sm leading-relaxed text-muted">{body}</p>
                </li>
              ))}
            </ul>
          </div>
          <div className="reveal">
            <DemoAnswer />
          </div>
        </section>

        <section aria-labelledby="how" className="mx-auto mt-28 max-w-7xl px-5 sm:px-10">
          <p className="reveal eyebrow eyebrow-rule">How it works</p>
          <h2 id="how" className="reveal mt-5 max-w-2xl font-display text-3xl font-extrabold tracking-tight text-accent sm:text-5xl">
            From question to cited answer.
          </h2>
          <ol className="mt-12 grid gap-10 md:grid-cols-3">
            {STEPS.map(([title, body], i) => (
              <li key={title} className="reveal">
                <span className="font-display text-6xl font-extrabold leading-none text-accent">0{i + 1}</span>
                <h3 className="mt-4 font-display text-lg font-bold text-fg">{title}</h3>
                <p className="mt-1.5 max-w-sm text-sm leading-relaxed text-muted">{body}</p>
              </li>
            ))}
          </ol>
        </section>

        <section className="reveal mx-auto mt-28 max-w-7xl px-5 sm:px-10">
          <div className="rounded-3xl bg-accent p-8 text-accent-ink sm:p-12">
            <h2 className="font-display text-2xl font-extrabold tracking-tight sm:text-3xl">What AskMedi is not</h2>
            <p className="mt-3 max-w-3xl leading-relaxed">
              It does not diagnose you, prescribe medicine or recommend a dose for you. It is not a therapist or a
              replacement for your doctor or pharmacist. {DISCLAIMER}
            </p>
          </div>
        </section>
      </main>

      <footer className="mx-auto mt-16 flex max-w-7xl flex-wrap items-center justify-between gap-4 border-t-[1.5px] border-fg px-5 py-8 text-xs text-fg sm:px-10">
        <span className="flex items-center gap-2 font-display font-bold text-accent">
          <Mark className="size-5" /> AskMedi
        </span>
        <span>Sources: MedlinePlus (NLM), openFDA, PubMed Central.</span>
        <span>
          Heart illustration from a photo by{' '}
          <a className="underline underline-offset-2" href={ART_CREDIT} target="_blank" rel="noreferrer">
            Dguendel
          </a>
          ,{' '}
          <a
            className="underline underline-offset-2"
            href="https://creativecommons.org/licenses/by/4.0/"
            target="_blank"
            rel="noreferrer"
          >
            CC BY 4.0
          </a>
          , stippled.
        </span>
      </footer>
    </div>
  )
}
