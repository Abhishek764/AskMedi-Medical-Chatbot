import { MODEL_ID, plan, type Device } from './model'

// Transformers.js keeps every downloaded file in this Cache Storage bucket, keyed by URL.
const CACHE = 'transformers-cache'

async function entries(): Promise<{ cache: Cache; requests: Request[] } | null> {
  if (typeof caches === 'undefined') return null
  const cache = await caches.open(CACHE)
  const requests = (await cache.keys()).filter((r) => r.url.includes(`/${MODEL_ID}/`))
  return { cache, requests }
}

/** True when every file the device's plan needs is already stored. */
export async function isModelCached(device: Device): Promise<boolean> {
  const found = await entries().catch(() => null)
  if (!found) return false
  return plan(device).files.every((f) => found.requests.some((r) => r.url.endsWith(`/${f}`)))
}

/** Bytes the stored model files take, 0 when none. */
export async function cachedBytes(): Promise<number> {
  const found = await entries().catch(() => null)
  if (!found) return 0
  let total = 0
  for (const r of found.requests) {
    const size = Number((await found.cache.match(r))?.headers.get('content-length'))
    if (size > 0) total += size
  }
  return total
}

/** Delete this model's files so the next use asks again and downloads again. */
export async function removeModel(): Promise<void> {
  const found = await entries()
  if (found) await Promise.all(found.requests.map((r) => found.cache.delete(r)))
}
