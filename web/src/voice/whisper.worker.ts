/// <reference lib="webworker" />
import { env, pipeline } from '@huggingface/transformers'
import { MODEL_ID, plan, type Device } from './model'
import type { FromWorker, ToWorker } from './protocol'

// Models come from the Hugging Face hub and the browser cache, never from this site's own paths:
// the app's SPA fallback would answer a /models/ probe with HTML.
env.allowLocalModels = false

const post = (m: FromWorker) => self.postMessage(m)

type Asr = (audio: Float32Array, opts: object) => Promise<{ text: string } | { text: string }[]>
let loading: Promise<{ asr: Asr; device: Device }> | null = null

async function build(device: Device): Promise<Asr> {
  const { dtype, bytes } = plan(device)
  const loaded = new Map<string, number>()
  const asr = await pipeline('automatic-speech-recognition', MODEL_ID, {
    device,
    dtype: dtype as never,
    progress_callback: (e: { status: string; file?: string; loaded?: number; total?: number }) => {
      if (e.status === 'progress' && e.file) loaded.set(e.file, e.loaded ?? 0)
      else if (e.status === 'done' && e.file) loaded.set(e.file, e.total ?? loaded.get(e.file) ?? 0)
      else return
      let sum = 0
      for (const v of loaded.values()) sum += v
      post({ type: 'progress', progress: Math.min(1, sum / bytes) })
    },
  })
  return asr as unknown as Asr
}

function load(device: Device) {
  loading ??= (async () => {
    try {
      return { asr: await build(device), device }
    } catch (err) {
      // A browser that reports WebGPU but cannot run the model on it still has WASM.
      if (device === 'wasm') throw err
      return { asr: await build('wasm'), device: 'wasm' as const }
    }
  })()
  loading.catch(() => (loading = null))
  return loading
}

self.onmessage = async (e: MessageEvent<ToWorker>) => {
  const msg = e.data
  if (msg.type === 'load') {
    try {
      const { device } = await load(msg.device)
      console.info(`[voice] model ready on ${device}`)
      post({ type: 'ready', device })
    } catch (err) {
      post({ type: 'loadError', message: String(err) })
    }
    return
  }
  try {
    const { asr } = await load('wasm')
    const out = await asr(msg.audio, { chunk_length_s: 30, stride_length_s: 5, return_timestamps: false })
    const text = Array.isArray(out) ? out.map((o) => o.text).join(' ') : out.text
    post({ type: 'result', id: msg.id, text })
  } catch (err) {
    post({ type: 'resultError', id: msg.id, message: String(err) })
  }
}
