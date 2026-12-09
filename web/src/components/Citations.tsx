import type { Citation } from '../api/types'

const SOURCE_LABEL: Record<string, string> = {
  medlineplus: 'MedlinePlus (NLM)',
  openfda: 'FDA drug label',
  pmc: 'Research review (PMC)',
  local: 'Reference',
}

export function Citations({ items }: { items: Citation[] }) {
  if (items.length === 0) return null
  return (
    <div className="mt-4 border-t border-line pt-3.5">
      <p className="label flex items-center gap-2 text-faint">
        Sources
        <span className="rounded-full bg-accent/10 px-2 py-px text-[11px] tabular-nums text-accent">{items.length}</span>
      </p>
      <ol className="mt-2 grid gap-1.5 text-[13px] sm:grid-cols-2">
        {items.map((c) => (
          <li
            key={`${c.position}-${c.chunk_id}`}
            id={`cite-${c.position}`}
            className="flex scroll-mt-24 gap-2.5 rounded-xl border border-line px-3 py-2.5 transition-colors target:border-accent target:bg-accent/10 hover:border-accent/50"
          >
            <span className="grid size-5 shrink-0 place-items-center rounded-md bg-accent/10 font-mono text-[11px] font-medium tabular-nums text-accent">
              {c.position}
            </span>
            <span className="min-w-0 text-muted">
              {c.url ? (
                <a
                  href={c.url}
                  target="_blank"
                  rel="noreferrer"
                  className="font-medium text-fg underline decoration-fg/25 underline-offset-2 transition-colors hover:text-accent hover:decoration-accent"
                >
                  {c.title}
                </a>
              ) : (
                <span className="font-medium text-fg">{c.title}</span>
              )}
              {c.section ? <span> › {c.section}</span> : null}
              <span className="block text-faint">{SOURCE_LABEL[c.source] ?? c.source}</span>
            </span>
          </li>
        ))}
      </ol>
    </div>
  )
}

/** Render "text [1] more [2]" with citation markers as superscript links. */
export function WithMarkers({ text }: { text: string }) {
  const parts = text.split(/(\[\d+\])/g)
  return (
    <>
      {parts.map((part, i) => {
        const m = /^\[(\d+)\]$/.exec(part)
        return m ? (
          <a
            key={i}
            href={`#cite-${m[1]}`}
            aria-label={`Source ${m[1]}`}
            className="relative -top-px ml-1 inline-grid h-[18px] min-w-[18px] place-items-center rounded-md bg-accent/12 px-1 align-middle font-mono text-[11px] font-medium tabular-nums leading-none text-accent no-underline transition-colors hover:bg-accent hover:text-accent-ink"
          >
            {m[1]}
          </a>
        ) : (
          <span key={i}>{part}</span>
        )
      })}
    </>
  )
}
