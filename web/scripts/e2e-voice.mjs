// Real-browser check of voice typing: fake mic fed from a speech WAV, real model download, real Whisper.
//   PW_DIR=<folder with playwright-core installed> WAV=<speech.wav> node scripts/e2e-voice.mjs
// Needs the dev server on :5173 (npm run dev). The /v1 API is stubbed, so no backend is required.
import { createRequire } from 'node:module'
import { join } from 'node:path'

const { chromium } = createRequire(join(process.env.PW_DIR, 'x.js'))('playwright-core')
const shots = process.env.SHOTS ?? '.'
const url = process.env.URL ?? 'http://localhost:5173/chat'
const theme = process.env.THEME ?? 'light'

const browser = await chromium.launch({
  executablePath: process.env.CHROME,
  headless: !process.env.HEADED,
  args: [
    '--use-fake-ui-for-media-stream',
    '--use-fake-device-for-media-stream',
    `--use-file-for-fake-audio-capture=${process.env.WAV}`,
    ...(process.env.NOGPU ? ['--disable-gpu'] : []),
  ],
})
const ctx = await browser.newContext({ viewport: { width: 1100, height: 800 }, permissions: ['microphone'] })
const page = await ctx.newPage()
try {
  await page.addInitScript((t) => localStorage.setItem('askmedi-theme', t), theme)

  const user = { id: 'u1', email: 'demo@example.com', role: 'public', email_verified: true, consent_required: false, created_at: '2026-01-01' }
  await ctx.route('**/v1/**', (route) => {
    const p = new URL(route.request().url()).pathname
    const json = (body) => route.fulfill({ contentType: 'application/json', body: JSON.stringify(body) })
    if (p.endsWith('/auth/refresh')) return json({ access_token: 'a', refresh_token: 'r', token_type: 'bearer' })
    if (p.endsWith('/users/me')) return json(user)
    return json([])
  })

  let hfBytes = 0
  ctx.on('response', async (r) => {
    if (!r.url().includes('huggingface.co') && !r.url().includes('hf.co')) return
    hfBytes += Number((await r.allHeaders().catch(() => ({})))['content-length'] ?? 0)
  })
  const logs = []
  page.on('pageerror', (e) => logs.push(`pageerror ${e.message}`))

  await page.goto(url)
  const t0 = Date.now()
  await page.getByRole('button', { name: 'Dictate your question' }).click()
  await page.getByText(/never leaves it/).waitFor()
  const consent = await page.getByText(/one-time download/).innerText()
  await page.screenshot({ path: join(shots, `1-consent-${theme}.png`) })
  await page.getByRole('button', { name: 'Download' }).click()
  await page.getByRole('progressbar').waitFor()
  await page.screenshot({ path: join(shots, `2-downloading-${theme}.png`) })
  await page.getByRole('button', { name: 'Done, turn my voice into text' }).waitFor({ timeout: 600000 })
  const downloadMs = Date.now() - t0
  await page.waitForTimeout(2500)
  await page.screenshot({ path: join(shots, `3-recording-${theme}.png`) })
  await page.waitForTimeout(3500)
  const tDone = Date.now()
  await page.getByRole('button', { name: 'Done, turn my voice into text' }).click()
  await page.screenshot({ path: join(shots, `4-transcribing-${theme}.png`) })
  await page.getByText('Transcribing…').waitFor()
  const box = page.getByRole('textbox', { name: 'Your question' })
  await box.waitFor({ timeout: 300000 })
  const transcribeMs = Date.now() - tDone
  const text = await box.inputValue()
  await page.screenshot({ path: join(shots, `5-text-${theme}.png`) })
  const focused = await box.evaluate((el) => el === document.activeElement)
  // second take: the model is cached and loaded, so this is the everyday latency
  await box.fill('')
  await page.getByRole('button', { name: 'Dictate your question' }).click()
  await page.getByRole('button', { name: 'Done, turn my voice into text' }).waitFor()
  await page.waitForTimeout(6000)
  const t2 = Date.now()
  await page.getByRole('button', { name: 'Done, turn my voice into text' }).click()
  await page.getByRole('textbox', { name: 'Your question' }).waitFor({ timeout: 300000 })
  const secondMs = Date.now() - t2
  const second = await page.getByRole('textbox', { name: 'Your question' }).inputValue()
  const gpu = await page.evaluate(async () => Boolean(await navigator.gpu?.requestAdapter?.().catch(() => null)))
  console.log(JSON.stringify({ text, focused, consent, gpuAdapter: gpu, second, secondMs, hfMB: +(hfBytes / 1048576).toFixed(1), downloadMs, transcribeMs, logs }, null, 1))
  if (!/headache/i.test(text) || !/headache/i.test(second)) process.exitCode = 1
} finally {
  await browser.close() // also removes the temporary browser profile
}
