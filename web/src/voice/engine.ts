import type { Device } from './model'
import type { FromWorker, ToWorker } from './protocol'

/** The Whisper worker, started on first use. Transformers.js lives only in that worker's chunk. */
class Engine {
  private worker: Worker | null = null
  private next = 0
  private onProgress: ((p: number) => void) | null = null
  private loadWaiters: { ok: (d: Device) => void; fail: (e: Error) => void }[] = []
  private jobs = new Map<number, { ok: (t: string) => void; fail: (e: Error) => void }>()
  private ready: Promise<Device> | null = null

  private start() {
    if (this.worker) return this.worker
    const w = new Worker(new URL('./whisper.worker.ts', import.meta.url), { type: 'module' })
    w.onmessage = (e: MessageEvent<FromWorker>) => {
      const m = e.data
      if (m.type === 'progress') this.onProgress?.(m.progress)
      else if (m.type === 'ready') this.loadWaiters.splice(0).forEach((x) => x.ok(m.device))
      else if (m.type === 'loadError') this.loadWaiters.splice(0).forEach((x) => x.fail(new Error(m.message)))
      else {
        const job = this.jobs.get(m.id)
        this.jobs.delete(m.id)
        if (m.type === 'result') job?.ok(m.text)
        else job?.fail(new Error(m.message))
      }
    }
    this.worker = w
    return w
  }

  private send(m: ToWorker, transfer: Transferable[] = []) {
    this.start().postMessage(m, transfer)
  }

  /** Download (first time) and build the model. Safe to call again: the same promise comes back until it fails. */
  load(device: Device, onProgress?: (p: number) => void): Promise<Device> {
    this.onProgress = onProgress ?? null
    this.ready ??= new Promise<Device>((ok, fail) => {
      this.loadWaiters.push({ ok, fail })
      this.send({ type: 'load', device })
    }).catch((err) => {
      this.ready = null
      throw err
    })
    return this.ready
  }

  transcribe(audio: Float32Array): Promise<string> {
    const id = this.next++
    return new Promise((ok, fail) => {
      this.jobs.set(id, { ok, fail })
      this.send({ type: 'transcribe', id, audio }, [audio.buffer])
    })
  }
}

export const engine = new Engine()
