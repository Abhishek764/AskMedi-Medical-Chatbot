/** The newest N mic levels, written by the recorder and read by the waveform on every animation frame. */
export class LevelBuffer {
  readonly data: Float32Array
  /** Index the next level is written to. */
  head = 0
  lastPushAt = 0
  constructor(size = 96) {
    this.data = new Float32Array(size)
  }
  push(level: number) {
    this.data[this.head] = level
    this.head = (this.head + 1) % this.data.length
    this.lastPushAt = performance.now()
  }
  /** Oldest to newest. */
  at(i: number) {
    return this.data[(this.head + i) % this.data.length]
  }
  get latest() {
    return this.data[(this.head + this.data.length - 1) % this.data.length]
  }
  reset() {
    this.data.fill(0)
    this.head = 0
  }
}

export const LEVEL_INTERVAL_MS = 60
export const TARGET_RATE = 16000

export function voiceSupported(): boolean {
  return (
    typeof navigator !== 'undefined' &&
    typeof navigator.mediaDevices?.getUserMedia === 'function' &&
    typeof MediaRecorder !== 'undefined' &&
    typeof Worker !== 'undefined' &&
    typeof WebAssembly !== 'undefined'
  )
}

export class MicDenied extends Error {}

/** One recording: mic stream, MediaRecorder for the audio, an analyser for the live levels. */
export class Recorder {
  private stream: MediaStream | null = null
  private media: MediaRecorder | null = null
  private ctx: AudioContext | null = null
  private timer = 0
  private chunks: Blob[] = []

  private readonly levels: LevelBuffer
  constructor(levels: LevelBuffer) {
    this.levels = levels
  }

  async start(): Promise<void> {
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: true, noiseSuppression: true, channelCount: 1 },
      })
    } catch (err) {
      const name = (err as DOMException).name
      throw name === 'NotAllowedError' || name === 'SecurityError' ? new MicDenied() : err
    }
    this.ctx = new AudioContext()
    const analyser = this.ctx.createAnalyser()
    analyser.fftSize = 1024
    this.ctx.createMediaStreamSource(this.stream).connect(analyser)
    const buf = new Float32Array(analyser.fftSize)
    this.timer = window.setInterval(() => {
      analyser.getFloatTimeDomainData(buf)
      let sum = 0
      for (const v of buf) sum += v * v
      this.levels.push(Math.sqrt(sum / buf.length))
    }, LEVEL_INTERVAL_MS)
    this.media = new MediaRecorder(this.stream)
    this.media.ondataavailable = (e) => e.data.size && this.chunks.push(e.data)
    this.media.start()
  }

  /** Stop and return the audio as 16 kHz mono samples, the format Whisper takes. */
  async stop(): Promise<Float32Array> {
    const media = this.media
    if (!media) return new Float32Array(0)
    const stopped = new Promise<void>((done) => (media.onstop = () => done()))
    media.stop()
    await stopped
    const blob = new Blob(this.chunks, { type: media.mimeType })
    this.release()
    if (!blob.size) return new Float32Array(0)
    const decoder = new AudioContext({ sampleRate: TARGET_RATE })
    try {
      const audio = await decoder.decodeAudioData(await blob.arrayBuffer())
      return audio.getChannelData(0).slice()
    } finally {
      void decoder.close()
    }
  }

  /** Drop the recording without decoding it. */
  cancel() {
    if (this.media?.state === 'recording') this.media.stop()
    this.release()
  }

  private release() {
    window.clearInterval(this.timer)
    this.stream?.getTracks().forEach((t) => t.stop())
    void this.ctx?.close()
    this.stream = this.media = this.ctx = null
    this.chunks = []
  }
}
