/**
 * The API runs on free hosting that sleeps after a quiet spell and takes about a minute to wake.
 * Knock on its door as soon as a page loads, so it is waking while the reader signs in or types
 * their first question, instead of after they press send. Fire and forget: errors don't matter.
 */
let warmed = false
export function warmApi() {
  if (warmed) return
  warmed = true
  fetch('/healthz', { cache: 'no-store', credentials: 'omit' }).catch(() => {})
}
