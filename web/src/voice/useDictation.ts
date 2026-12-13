import { useCallback, useEffect, useLayoutEffect, useReducer, useRef, useState } from 'react'
import { dictationReducer, idle, type Dictation, type DictationError } from './dictation'
import { engine } from './engine'
import { detectDevice, plan, type Device } from './model'
import { isModelCached } from './modelCache'
import { LevelBuffer, MicDenied, Recorder, voiceSupported } from './recorder'
import { cleanTranscript, judgeAudio, MAX_SECONDS } from './transcript'

export type DictationApi = {
  state: Dictation
  /** False when this browser cannot record or run the model: hide the mic. */
  supported: boolean
  levels: LevelBuffer
  tap(): void
  agree(): void
  stop(): void
  cancel(): void
  dismiss(): void
}

/** Wires the dictation state machine to the mic, the Whisper worker and the caller's text box. */
export function useDictation(onText: (text: string) => void): DictationApi {
  const [state, dispatch] = useReducer(dictationReducer, idle)
  const [supported] = useState(voiceSupported)
  const stateRef = useRef(state)
  const recorder = useRef<Recorder | null>(null)
  const [levels] = useState(() => new LevelBuffer())
  // Bumped on cancel: whatever an older attempt is still awaiting must not touch the new state.
  const attempt = useRef(0)
  const onTextRef = useRef(onText)
  useLayoutEffect(() => {
    stateRef.current = state
    onTextRef.current = onText
  })

  const fail = (reason: DictationError) => dispatch({ type: 'fail', reason })

  const record = useCallback(
    async (device: Device, mine: number) => {
      const rec = new Recorder(levels)
      try {
        await rec.start()
      } catch (err) {
        rec.cancel()
        if (mine === attempt.current) fail(err instanceof MicDenied ? 'denied' : 'unsupported')
        return
      }
      if (mine !== attempt.current) return rec.cancel()
      recorder.current = rec
      levels.reset()
      dispatch({ type: 'record', now: Date.now() })
      // Warm the model while the user speaks, so it is ready at stop.
      void engine.load(device).catch(() => {})
    },
    [levels],
  )

  const tap = useCallback(() => {
    if (stateRef.current.kind === 'error') return dispatch({ type: 'dismiss' })
    if (stateRef.current.kind !== 'idle') return
    const mine = ++attempt.current
    void (async () => {
      const device = await detectDevice()
      if (mine !== attempt.current) return
      if (await isModelCached(device)) await record(device, mine)
      else dispatch({ type: 'askConsent', bytes: plan(device).bytes })
    })()
  }, [record])

  const agree = useCallback(() => {
    if (stateRef.current.kind !== 'needsModel') return
    const mine = ++attempt.current
    dispatch({ type: 'agree' })
    void (async () => {
      const device = await detectDevice()
      try {
        await engine.load(device, (progress) => mine === attempt.current && dispatch({ type: 'progress', progress }))
      } catch {
        if (mine === attempt.current) fail('model')
        return
      }
      if (mine === attempt.current) await record(device, mine)
    })()
  }, [record])

  const stop = useCallback(() => {
    const rec = recorder.current
    if (stateRef.current.kind !== 'recording' || !rec) return
    recorder.current = null
    dispatch({ type: 'stop' })
    void (async () => {
      try {
        const audio = await rec.stop()
        const verdict = judgeAudio(audio)
        if (verdict !== 'ok') return fail(verdict)
        await engine.load(await detectDevice())
        const text = cleanTranscript(await engine.transcribe(audio))
        if (!text) return fail('noSpeech')
        onTextRef.current(text)
        dispatch({ type: 'finish' })
      } catch {
        fail('model')
      }
    })()
  }, [])

  const cancel = useCallback(() => {
    if (stateRef.current.kind === 'transcribing' || stateRef.current.kind === 'idle') return
    attempt.current++
    recorder.current?.cancel()
    recorder.current = null
    dispatch({ type: 'cancel' })
  }, [])

  const dismiss = useCallback(() => dispatch({ type: 'dismiss' }), [])

  // Two minutes is the cap: stop on its own and transcribe what was said.
  const startedAt = state.kind === 'recording' ? state.startedAt : null
  useEffect(() => {
    if (startedAt === null) return
    const t = window.setTimeout(stop, Math.max(0, startedAt + MAX_SECONDS * 1000 - Date.now()))
    return () => window.clearTimeout(t)
  }, [startedAt, stop])

  useEffect(
    () => () => {
      attempt.current++
      recorder.current?.cancel()
    },
    [],
  )

  return { state, supported, levels, tap, agree, stop, cancel, dismiss }
}
