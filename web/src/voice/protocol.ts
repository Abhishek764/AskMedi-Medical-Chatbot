import type { Device } from './model'

export type ToWorker =
  | { type: 'load'; device: Device }
  | { type: 'transcribe'; id: number; audio: Float32Array }

export type FromWorker =
  | { type: 'progress'; progress: number }
  | { type: 'ready'; device: Device }
  | { type: 'loadError'; message: string }
  | { type: 'result'; id: number; text: string }
  | { type: 'resultError'; id: number; message: string }
