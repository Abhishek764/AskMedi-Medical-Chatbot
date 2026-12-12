import { act, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import type { Dictation } from '../voice/dictation'
import { LevelBuffer } from '../voice/recorder'

vi.mock('../auth/AuthContext', () => ({
  useAuth: () => ({ user: { email: 'demo@example.com', role: 'public' }, logout: vi.fn() }),
}))
vi.mock('../api/client', () => ({
  api: { listConversations: vi.fn(async () => []) },
}))

// The hook is the boundary: the composer is tested against the states it can be in.
const hook = {
  state: { kind: 'idle' } as Dictation,
  supported: true,
  levels: new LevelBuffer(),
  tap: vi.fn(),
  agree: vi.fn(),
  stop: vi.fn(),
  cancel: vi.fn(),
  dismiss: vi.fn(),
  onText: ((text: string) => void text) as (text: string) => void,
}
vi.mock('../voice/useDictation', () => ({
  useDictation: (onText: (t: string) => void) => {
    hook.onText = onText
    return hook
  },
}))

Element.prototype.scrollIntoView = vi.fn()
const { default: Chat } = await import('../pages/Chat')

const open = () =>
  render(
    <MemoryRouter initialEntries={['/chat']}>
      <Routes>
        <Route path="/chat" element={<Chat />} />
      </Routes>
    </MemoryRouter>,
  )

beforeEach(() => {
  Object.assign(hook, { state: { kind: 'idle' }, supported: true })
  hook.tap.mockClear()
  hook.stop.mockClear()
  hook.cancel.mockClear()
  hook.agree.mockClear()
})

describe('voice typing in the composer', () => {
  it('shows the mic, and hides it when the browser cannot dictate', () => {
    const { unmount } = open()
    fireEvent.click(screen.getByRole('button', { name: 'Dictate your question' }))
    expect(hook.tap).toHaveBeenCalledOnce()
    unmount()
    hook.supported = false
    open()
    expect(screen.queryByRole('button', { name: 'Dictate your question' })).toBeNull()
  })

  it('swaps the text box for the voice bar while recording, with working done and cancel', () => {
    hook.state = { kind: 'recording', startedAt: Date.now() }
    open()
    expect(screen.queryByLabelText('Your question')).toBeNull()
    expect(screen.getByRole('button', { name: 'Send' })).toBeDisabled()
    fireEvent.click(screen.getByRole('button', { name: 'Done, turn my voice into text' }))
    expect(hook.stop).toHaveBeenCalledOnce()
    fireEvent.click(screen.getByRole('button', { name: 'Cancel recording' }))
    expect(hook.cancel).toHaveBeenCalledOnce()
  })

  it('maps Enter to done and Escape to cancel', () => {
    hook.state = { kind: 'recording', startedAt: Date.now() }
    open()
    const bar = screen.getByRole('generic', { name: /Recording\./ })
    fireEvent.keyDown(bar, { key: 'Enter' })
    expect(hook.stop).toHaveBeenCalledOnce()
    fireEvent.keyDown(bar, { key: 'Escape' })
    expect(hook.cancel).toHaveBeenCalledOnce()
  })

  it('asks for consent with the download size before the first use', () => {
    hook.state = { kind: 'needsModel', bytes: 80 * 1024 * 1024 }
    open()
    expect(screen.getByText(/never leaves it/)).toBeInTheDocument()
    expect(screen.getByText(/about 80 MB/)).toBeInTheDocument()
    fireEvent.click(screen.getByRole('button', { name: 'Download' }))
    expect(hook.agree).toHaveBeenCalledOnce()
    fireEvent.click(screen.getByRole('button', { name: 'Not now' }))
    expect(hook.cancel).toHaveBeenCalledOnce()
  })

  it('appends the transcript to the draft, focuses the box and does not send', () => {
    const { rerender } = open()
    const box = screen.getByLabelText('Your question') as HTMLTextAreaElement
    fireEvent.change(box, { target: { value: 'I have' } })
    hook.state = { kind: 'transcribing' }
    act(() => hook.onText('a headache'))
    rerender(
      <MemoryRouter initialEntries={['/chat']}>
        <Routes>
          <Route path="/chat" element={<Chat />} />
        </Routes>
      </MemoryRouter>,
    )
    hook.state = { kind: 'idle' }
    rerender(
      <MemoryRouter initialEntries={['/chat']}>
        <Routes>
          <Route path="/chat" element={<Chat />} />
        </Routes>
      </MemoryRouter>,
    )
    const after = screen.getByLabelText('Your question') as HTMLTextAreaElement
    expect(after.value).toBe('I have a headache')
    expect(after).toHaveFocus()
  })
})
