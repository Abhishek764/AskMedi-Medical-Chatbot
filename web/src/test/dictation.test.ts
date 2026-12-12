import { describe, expect, it } from 'vitest'
import { dictationReducer, idle, type Dictation, type DictationEvent } from '../voice/dictation'
import { appendDictation, cleanTranscript, judgeAudio } from '../voice/transcript'

const run = (events: DictationEvent[], from: Dictation = idle) => events.reduce(dictationReducer, from)

describe('dictation reducer', () => {
  it('walks the first-use path: consent, download, record, transcribe, done', () => {
    let s = run([{ type: 'askConsent', bytes: 80e6 }])
    expect(s).toEqual({ kind: 'needsModel', bytes: 80e6 })
    s = run([{ type: 'agree' }, { type: 'progress', progress: 0.4 }], s)
    expect(s).toEqual({ kind: 'downloading', progress: 0.4 })
    s = run([{ type: 'record', now: 7 }], s)
    expect(s).toEqual({ kind: 'recording', startedAt: 7 })
    expect(run([{ type: 'stop' }], s)).toEqual({ kind: 'transcribing' })
    expect(run([{ type: 'stop' }, { type: 'finish' }], s)).toEqual(idle)
  })

  it('goes straight to recording when the model is cached', () => {
    expect(run([{ type: 'record', now: 1 }])).toEqual({ kind: 'recording', startedAt: 1 })
  })

  it('cancels from consent, download and recording, never from transcribing', () => {
    for (const from of [
      { kind: 'needsModel', bytes: 1 },
      { kind: 'downloading', progress: 0.1 },
      { kind: 'recording', startedAt: 1 },
    ] as const) {
      expect(run([{ type: 'cancel' }], from)).toEqual(idle)
    }
    const busy: Dictation = { kind: 'transcribing' }
    expect(run([{ type: 'cancel' }], busy)).toBe(busy)
  })

  it('ignores events that do not fit the state', () => {
    const rec: Dictation = { kind: 'recording', startedAt: 1 }
    expect(run([{ type: 'agree' }], rec)).toBe(rec)
    expect(run([{ type: 'askConsent', bytes: 1 }], rec)).toBe(rec)
    expect(run([{ type: 'record', now: 2 }], rec)).toBe(rec)
    expect(run([{ type: 'progress', progress: 0.5 }], rec)).toBe(rec)
    expect(run([{ type: 'finish' }], rec)).toBe(rec)
    expect(run([{ type: 'stop' }])).toBe(idle)
    expect(run([{ type: 'dismiss' }])).toBe(idle)
    expect(run([{ type: 'fail', reason: 'denied' }])).toBe(idle)
  })

  it('moves any active state to error, and dismiss returns to idle', () => {
    const s = run([{ type: 'record', now: 1 }, { type: 'fail', reason: 'denied' }])
    expect(s).toEqual({ kind: 'error', reason: 'denied' })
    expect(run([{ type: 'fail', reason: 'model' }], s)).toBe(s)
    expect(run([{ type: 'dismiss' }], s)).toEqual(idle)
  })

  it('clamps progress to 0..1', () => {
    expect(run([{ type: 'progress', progress: 3 }], { kind: 'downloading', progress: 0 })).toEqual({ kind: 'downloading', progress: 1 })
  })
})

describe('transcript cleaning', () => {
  it('strips bracketed non-speech and collapses spaces', () => {
    expect(cleanTranscript(' [BLANK_AUDIO] ')).toBe('')
    expect(cleanTranscript('I have  a headache (music) and a fever [ Silence ] .')).toBe('I have a headache and a fever.')
    expect(cleanTranscript('*coughs* Hello , doctor')).toBe('Hello, doctor')
  })

  it('appends to a draft with one space and respects the limit', () => {
    expect(appendDictation('', 'a fever', 100)).toBe('a fever')
    expect(appendDictation('I have ', 'a fever', 100)).toBe('I have a fever')
    expect(appendDictation('abc', 'defgh', 6)).toBe('abc de')
    expect(appendDictation('keep', '', 10)).toBe('keep')
  })
})

describe('audio judgement', () => {
  const tone = (seconds: number, amp: number) => Float32Array.from({ length: Math.floor(seconds * 16000) }, (_, i) => amp * Math.sin(i / 8))
  it('rejects clips that are too short or silent, before Whisper', () => {
    expect(judgeAudio(tone(0.3, 0.5))).toBe('noSpeech')
    expect(judgeAudio(new Float32Array(16000 * 3))).toBe('noSpeech')
    expect(judgeAudio(tone(3, 0.002))).toBe('noSpeech')
  })
  it('accepts audible speech-length clips and flags absurd lengths', () => {
    expect(judgeAudio(tone(2, 0.2))).toBe('ok')
    expect(judgeAudio(tone(200, 0.2))).toBe('tooLong')
  })
})
