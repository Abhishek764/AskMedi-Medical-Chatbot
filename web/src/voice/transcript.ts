/** Shortest recording worth sending to Whisper. */
export const MIN_SECONDS = 0.6
/** The recorder stops itself here; anything much longer than this was not made by it. */
export const MAX_SECONDS = 120
/** Quietest 30 ms window that still counts as sound (linear RMS, 1.0 is full scale). */
const SOUND_RMS = 0.008

export type AudioVerdict = 'ok' | 'noSpeech' | 'tooLong'

/** Whisper invents text on silence, so judge the audio before it gets there. */
export function judgeAudio(samples: Float32Array, rate = 16000): AudioVerdict {
  const seconds = samples.length / rate
  if (seconds > MAX_SECONDS + 5) return 'tooLong'
  if (seconds < MIN_SECONDS) return 'noSpeech'
  const win = Math.floor(rate * 0.03)
  let loud = 0
  for (let i = 0; i + win <= samples.length; i += win) {
    let sum = 0
    for (let j = i; j < i + win; j++) sum += samples[j] * samples[j]
    if (Math.sqrt(sum / win) >= SOUND_RMS) loud++
  }
  // at least 0.15 s of sound, in total
  return loud * 0.03 >= 0.15 ? 'ok' : 'noSpeech'
}

/** Drop Whisper's non-speech tags, like [BLANK_AUDIO], (music) or *sighs*, and tidy the spaces. */
export function cleanTranscript(raw: string): string {
  return raw
    .replace(/\[[^\]]*\]|\([^)]*\)|\*[^*]*\*/g, ' ')
    .replace(/\s+/g, ' ')
    .replace(/\s+([,.!?;:])/g, '$1')
    .trim()
}

/** Add dictated text to what is already typed, never past the field's limit. */
export function appendDictation(draft: string, text: string, max: number): string {
  if (!text) return draft
  const joined = draft.trim() ? `${draft.replace(/\s+$/, '')} ${text}` : text
  return joined.slice(0, max)
}
