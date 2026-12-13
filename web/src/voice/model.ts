export const MODEL_ID = 'onnx-community/whisper-base.en'
export type Device = 'webgpu' | 'wasm'

const KB = 1024
// Sizes are the file sizes on the Hugging Face repo, measured with HEAD requests.
const SHARED = [
  ['config.json', 2197],
  ['generation_config.json', 1556],
  ['preprocessor_config.json', 339],
  ['tokenizer.json', 2405679],
  ['tokenizer_config.json', 282662],
] as const

const WEIGHTS = {
  wasm: [
    ['onnx/encoder_model_quantized.onnx', 23201320],
    ['onnx/decoder_model_merged_quantized.onnx', 53692803],
  ],
  webgpu: [
    ['onnx/encoder_model_quantized.onnx', 23201320],
    ['onnx/decoder_model_merged_quantized.onnx', 53692803],
  ],
} as const

export const DTYPE = {
  wasm: { encoder_model: 'q8', decoder_model_merged: 'q8' },
  webgpu: { encoder_model: 'q8', decoder_model_merged: 'q8' },
} as const

export function plan(device: Device) {
  const files = [...SHARED, ...WEIGHTS[device]]
  return {
    device,
    dtype: DTYPE[device],
    files: files.map(([name]) => name),
    bytes: files.reduce((sum, [, size]) => sum + size, 0),
  }
}

export const megabytes = (bytes: number) => Math.round(bytes / (KB * KB))

let detected: Promise<Device> | null = null
/** WebGPU when the browser hands out an adapter, else WASM. */
export function detectDevice(): Promise<Device> {
  detected ??= (async (): Promise<Device> => {
    try {
      const gpu = (navigator as Navigator & { gpu?: { requestAdapter(): Promise<unknown> } }).gpu
      return gpu && (await gpu.requestAdapter()) ? 'webgpu' : 'wasm'
    } catch {
      return 'wasm'
    }
  })()
  return detected
}
