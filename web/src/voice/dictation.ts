export type DictationError = 'denied' | 'noSpeech' | 'model' | 'unsupported' | 'tooLong'

export type Dictation =
  | { kind: 'idle' }
  | { kind: 'needsModel'; bytes: number }
  | { kind: 'downloading'; progress: number }
  | { kind: 'recording'; startedAt: number }
  | { kind: 'transcribing' }
  | { kind: 'error'; reason: DictationError }

export type DictationEvent =
  | { type: 'askConsent'; bytes: number }
  | { type: 'agree' }
  | { type: 'progress'; progress: number }
  | { type: 'record'; now: number }
  | { type: 'stop' }
  | { type: 'finish' }
  | { type: 'cancel' }
  | { type: 'fail'; reason: DictationError }
  | { type: 'dismiss' }

export const idle: Dictation = { kind: 'idle' }

/** Every transition the flow allows. An event that does not fit the current state returns the same state object. */
export function dictationReducer(s: Dictation, e: DictationEvent): Dictation {
  switch (e.type) {
    case 'askConsent':
      return s.kind === 'idle' ? { kind: 'needsModel', bytes: e.bytes } : s
    case 'agree':
      return s.kind === 'needsModel' ? { kind: 'downloading', progress: 0 } : s
    case 'progress':
      return s.kind === 'downloading' ? { kind: 'downloading', progress: Math.min(1, Math.max(0, e.progress)) } : s
    case 'record':
      return s.kind === 'idle' || s.kind === 'downloading' ? { kind: 'recording', startedAt: e.now } : s
    case 'stop':
      return s.kind === 'recording' ? { kind: 'transcribing' } : s
    case 'finish':
      return s.kind === 'transcribing' ? idle : s
    case 'cancel':
      return s.kind === 'needsModel' || s.kind === 'downloading' || s.kind === 'recording' ? idle : s
    case 'fail':
      return s.kind === 'idle' || s.kind === 'error' ? s : { kind: 'error', reason: e.reason }
    case 'dismiss':
      return s.kind === 'error' ? idle : s
  }
}

export const ERROR_TEXT: Record<DictationError, string> = {
  denied: 'Microphone access is blocked. Allow the microphone for this site in your browser settings, then tap the mic again.',
  noSpeech: "Didn't catch that. Move closer to the microphone and try again.",
  model: 'The voice model could not be loaded. Check your connection and try again.',
  unsupported: 'Voice typing is not supported in this browser.',
  tooLong: 'That recording was too long. Keep it under two minutes.',
}
