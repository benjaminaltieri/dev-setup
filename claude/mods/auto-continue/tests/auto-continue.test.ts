import { expect, mock, test } from 'claude-code/testing'
import type { On } from 'claude-code'

// The engine records a turn-ending API error as the conversation's last
// assistant row; these stand in for the engine's answer to $.session.messages().
const world = (on: On) => {
  const sent: string[] = []
  let lastRow = ''
  on('prompt.submit', (_, e) => {
    sent.push(e.text)
    return { text: e.text }
  })
  on('turn.complete', (_, e) => ({ text: e.answer }))
  on('session.messages', () => ({
    value: [
      { role: 'user' as const, text: 'do the thing', toolUses: [] },
      { role: 'assistant' as const, text: lastRow, toolUses: [] },
    ],
  }))
  return {
    sent,
    error: (text: string) => {
      lastRow = text
    },
  }
}

const turnEnd = (reason: 'error' | 'answer') => ({
  answer: '',
  durationMs: 10,
  isAborted: false,
  turnId: crypto.randomUUID(),
  reason,
})

test('a network error ends the turn: continue is sent after the backoff', async ($, on) => {
  const clock = mock.clock(on)
  const w = world(on)

  w.error('API Error: EPROTO: The TLS handshake failed. Does the server speak TLS on this port?')
  await $.turn.complete(turnEnd('error'))

  await clock.advance(4_000)
  expect(w.sent.length).toBe(0)
  await clock.advance(1_500)
  expect(w.sent.length).toBe(1)
  expect(w.sent[0]?.startsWith('continue')).toBe(true)
})

test('other API errors are left alone', async ($, on) => {
  const clock = mock.clock(on)
  const w = world(on)

  w.error('API Error: Login expired · Please run /login')
  await $.turn.complete(turnEnd('error'))
  await clock.advance(120_000)
  expect(w.sent.length).toBe(0)
})

test('certificate errors are left alone', async ($, on) => {
  const clock = mock.clock(on)
  const w = world(on)

  w.error('API Error: Unable to connect to API: SSL certificate has expired')
  await $.turn.complete(turnEnd('error'))
  await clock.advance(120_000)
  expect(w.sent.length).toBe(0)
})

test('the streak stops at three tries', async ($, on) => {
  const clock = mock.clock(on)
  const w = world(on)

  for (let i = 0; i < 4; i++) {
    w.error('API Error: Connection lost mid-response. The response above may be incomplete.')
    await $.turn.complete(turnEnd('error'))
    await clock.advance(100_000)
  }
  expect(w.sent.length).toBe(3)
})
