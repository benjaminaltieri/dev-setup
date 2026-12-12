import type { Register } from 'claude-code'

// session-color: the session's /color follows its work stage.
// Spec: the transition table in the design notes (README).
//   Code decides: start (yellow), PR open (cyan), merge (purple), harness events (pink).
//   Haiku decides: yellow <-> green, closeout (orange), done (blue, gated), blocked (red).
//   Ben's manual /color always wins; anything backward from cyan is his alone.
// Off unless CC_SESSION_COLOR=on at launch or `/session-color on`. Off means every hook returns at once.
//
// Concurrency: hooks, the end-of-turn evaluation and the PR poll all touch one stored record per
// session. Every write goes through update(): a short read-modify-write under an in-process lock.
// Slow work (gh, Haiku, /color) never runs inside it, and a Haiku stage move is dropped as stale
// if the stage changed while Haiku was judging.

type Stage = 'unvetted' | 'building' | 'pr-ready' | 'merged' | 'closeout' | 'done'
type Pr = { url: string; state: 'OPEN' | 'MERGED' | 'CLOSED' }
// Where a flag came from. `mod-gh` events come from this mod's own PR check and never appear in the
// conversation, so code (not Haiku) re-checks them on refresh.
type Source = 'permission' | 'claude-login' | 'tool-auth' | 'mod-gh' | 'haiku' | 'ben' | 'legacy'
type Flag = { at: string; what: string; source: Source }
type Move = { at: string; from: Stage; to: Stage; by: 'code' | 'haiku' | 'ben'; why: string }
type S = {
  enabled: boolean
  paused: boolean
  debug: boolean
  stage: Stage
  harness: Flag[]
  blocked: Flag | null
  applied: string | null
  prs: Pr[]
  branches: string[]
  suppressed: Stage[]
  last: Move | null
}
type PrCheck = { found: Pr[]; states: Record<string, Pr['state']>; authError: string | null; soft: string[] }
type Decision = {
  stageBefore: Stage
  moves: Stage[]
  d: any
  confident: boolean
  gate: string | null
  ms: number
  usage: unknown
  prompt: string
  refresh: { note: string } | null
}

// guide.md ships with the mod (versioned); logs are per machine, outside any repo.
let GUIDE_PATH = ''
let LOG_DIR = ''
const POLL_MS = 5 * 60 * 1000
const MIN_CONFIDENCE = 0.7

const STAGE_COLOR: Record<Stage, string> = {
  unvetted: 'yellow',
  building: 'green',
  'pr-ready': 'cyan',
  merged: 'purple',
  closeout: 'orange',
  done: 'blue',
}
const COLOR_STAGE: Record<string, Stage> = {
  yellow: 'unvetted',
  green: 'building',
  cyan: 'pr-ready',
  purple: 'merged',
  orange: 'closeout',
  blue: 'done',
}
// What Haiku may propose from each stage (04-transition-audit: Y1, G1, G3, G4, Y3, C3, P2, P3, O2).
const HAIKU_MOVES: Record<Stage, Stage[]> = {
  unvetted: ['building', 'closeout', 'done'],
  building: ['unvetted', 'closeout', 'done'],
  'pr-ready': ['closeout', 'done'],
  merged: ['closeout', 'done'],
  closeout: ['done'],
  done: [],
}
const AUTH_STOP_ERRORS = ['authentication_failed', 'cloud_credential_error', 'oauth_org_not_allowed']
const AUTH_RE =
  /(gcloud auth login|reauthenticat|invalid_grant|token (has )?expired|expired token|HTTP 401|401 Unauthorized|op signin|not signed in|gh auth login|needs authentication|az login)/i
const PR_URL_RE = /https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/pull\/\d+/g
const PR_ACTION_RE = /gh pr (create|ready|merge)|\/pulls\b|create_pull_request|pull_request_create/i
// Transcript rows that are command records or harness notices, not something Ben wrote.
const NOT_BEN_RE = /^\s*<(command-name|command-message|local-command|system-reminder|task-notification)/

let sid = ''
let cwd = ''
let poll: { cancel: () => void } | null = null
const chains: Record<'state' | 'log' | 'color', Promise<unknown>> = {
  state: Promise.resolve(),
  log: Promise.resolve(),
  color: Promise.resolve(),
}

// Runs fn after everything queued on the same chain, so its read-modify-write can't interleave.
function serial<T>(chain: 'state' | 'log' | 'color', fn: () => Promise<T>): Promise<T> {
  const run = chains[chain].then(fn, fn)
  chains[chain] = run.catch(() => undefined)
  return run
}

function fresh(): S {
  return {
    enabled: true,
    paused: false,
    debug: false,
    stage: 'unvetted',
    harness: [],
    blocked: null,
    applied: null,
    prs: [],
    branches: [],
    suppressed: [],
    last: null,
  }
}

// Records written before flags carried a source: the gh errors were the mod's own PR check.
function normalize(s: S): S {
  const tag = (f: any): Flag => ({
    ...f,
    source: f.source ?? (/HooksError|process\.run\(gh\)|^Error: gh auth/.test(String(f.what)) ? 'mod-gh' : 'legacy'),
  })
  s.harness = (s.harness ?? []).map(tag)
  s.blocked = s.blocked ? tag(s.blocked) : null
  return s
}

async function load($: any): Promise<S | undefined> {
  if (!sid) return undefined
  const s = (await $.store.get(`s:${sid}`)) as S | undefined
  return s ? normalize(s) : undefined
}

async function save($: any, s: S) {
  await $.store.set(`s:${sid}`, s)
}

// Every state change goes through here. Keep `fn` fast: no gh, no Haiku, no /color.
async function update($: any, fn: (s: S) => Promise<void> | void): Promise<S | undefined> {
  return serial('state', async () => {
    const s = await load($)
    if (!s) return undefined
    await fn(s)
    await save($, s)
    return s
  })
}

async function stamp($: any): Promise<string> {
  return new Date(await $.clock.now()).toISOString()
}

async function appendLog($: any, name: string, record: object) {
  const at = await stamp($)
  await serial('log', async () => {
    try {
      const path = `${LOG_DIR}/${name}-${at.slice(0, 10)}.jsonl`
      const prior = (await $.fs.exists(path)) ? String(await $.fs.read(path)) : ''
      await $.fs.write(path, prior + JSON.stringify({ at, session: sid, cwd, ...record }) + '\n')
    } catch (err) {
      $.ui.log(`session-color: log write failed: ${String(err)}`)
    }
  })
}

function desiredColor(s: S): string {
  if (s.harness.length > 0) return 'pink'
  if (s.blocked) return 'red'
  return STAGE_COLOR[s.stage]
}

// Rex only (REX_BLOCK set): mirror the color as a marker at the end of the pane label, so the
// stage shows on the tab, in the cmd+p tree and in agent-status, not just in this prompt bar.
// At the end because Rex already puts its own agent icon before the label.
// Ben's own label text is kept; only a trailing marker is added, swapped or removed.
const MARK: Record<string, string> = {
  yellow: '🟡',
  green: '🟢',
  cyan: '💎', // no cyan circle; the gem stone is pale cyan-blue on macOS
  purple: '🟣',
  orange: '🟠',
  blue: '🔵',
  red: '🔴',
  pink: '🔥', // harness problem (permission refused, login expired): no pink emoji either
}
const MARK_TAIL = new RegExp(` (?:${Object.values(MARK).join('|')})$`, 'u')

async function syncRexLabel($: any, color: string | null) {
  try {
    const block = await $.env.get('REX_BLOCK')
    const bin = await $.env.get('REX_BIN_DIR')
    if (!block || !bin) return
    const rex = `${bin}/rex`
    const info = await $.process.run([rex, 'block', 'inspect', block, '--json'], { timeoutMs: 5000 })
    if (info.exitCode !== 0) return
    const label = String(JSON.parse(info.stdout)?.block?.label ?? '')
    const base = label.replace(MARK_TAIL, '') || 'claude'
    const want = color && MARK[color] ? `${base} ${MARK[color]}` : base
    if (want === label) return
    await $.process.run(
      [rex, 'api', 'call', '-s', block, 'session.set_block_label', JSON.stringify({ block_id: block, label: want })],
      { timeoutMs: 5000 },
    )
  } catch (err) {
    $.ui.log(`session-color: Rex label update failed: ${String(err)}`)
  }
}

// Call only from timers: a /color run from a hook the turn waits on is rejected.
async function applyColor($: any) {
  await serial('color', async () => {
    const s = await load($)
    if (!s?.enabled || s.paused) return
    const color = desiredColor(s)
    if (color === s.applied) return
    try {
      await $.command.run({ command: 'color', args: color })
      await update($, x => {
        x.applied = color
      })
      await syncRexLabel($, color)
    } catch (err) {
      $.ui.log(`session-color: /color ${color} failed: ${String(err)}`)
    }
  })
}

async function move($: any, s: S, to: Stage, by: Move['by'], why: string) {
  if (s.stage === to) return
  const m: Move = { at: await stamp($), from: s.stage, to, by, why }
  s.last = m
  s.stage = to
  void appendLog($, 'decisions', { kind: 'move', ...m })
  if (s.debug) $.ui.toast(`session-color: ${m.from} -> ${to} (${by}): ${why}`)
}

async function setFlag($: any, s: S, flag: 'harness' | 'blocked', what: string, source: Source) {
  if (flag === 'blocked' && s.blocked) return
  // One open event per source for the mod's own gh check, so a failing poll doesn't pile them up.
  if (flag === 'harness' && source === 'mod-gh' && s.harness.some(h => h.source === 'mod-gh')) return
  const f: Flag = { at: await stamp($), what: what.slice(0, 240), source }
  if (flag === 'harness') s.harness.push(f)
  else s.blocked = f
  void appendLog($, 'decisions', { kind: 'flag-set', flag, ...f })
  if (s.debug) $.ui.toast(`session-color: ${flag === 'harness' ? 'pink' : 'red'} set (${source}): ${f.what}`)
}

function clearFlag($: any, s: S, flag: 'harness' | 'blocked', keep: (f: Flag) => boolean, why: string) {
  const before = flag === 'harness' ? s.harness.length : s.blocked ? 1 : 0
  if (flag === 'harness') s.harness = s.harness.filter(keep)
  else if (s.blocked && !keep(s.blocked)) s.blocked = null
  const after = flag === 'harness' ? s.harness.length : s.blocked ? 1 : 0
  if (after < before) void appendLog($, 'decisions', { kind: 'flag-clear', flag, cleared: before - after, why })
}

// One gh call. Only an authentication failure is a harness problem; timeouts, network errors and
// odd output are "soft": logged and retried on the next check, never pink.
async function ghRun($: any, argv: string[]): Promise<{ data?: any; auth?: string; soft?: string }> {
  let r: any
  try {
    r = await $.process.run(['gh', ...argv], { cwd: cwd || undefined, timeoutMs: 20000 })
  } catch (err) {
    return { soft: `gh ${argv.slice(0, 2).join(' ')}: ${String(err).slice(0, 160)}` }
  }
  if (r.exitCode !== 0) {
    return AUTH_RE.test(r.stderr) ? { auth: r.stderr.slice(0, 200) } : { soft: r.stderr.slice(0, 160) }
  }
  try {
    return { data: JSON.parse(r.stdout) }
  } catch {
    return { soft: 'gh output was not JSON' }
  }
}

async function ghAuthOk($: any): Promise<boolean | null> {
  try {
    const r = await $.process.run(['gh', 'auth', 'status'], { cwd: cwd || undefined, timeoutMs: 15000 })
    return r.exitCode === 0
  } catch {
    return null // could not tell (timeout): leave the flag for Ben
  }
}

// T4/T5b: look up PRs for pushed branches and the state of open tracked PRs. Runs outside the lock.
async function checkPrs($: any, prs: Pr[], branches: string[]): Promise<PrCheck> {
  const out: PrCheck = { found: [], states: {}, authError: null, soft: [] }
  for (const b of branches) {
    const r = await ghRun($, ['pr', 'list', '--head', b, '--state', 'all', '--json', 'url,state'])
    if (r.auth) return { ...out, authError: r.auth }
    if (r.soft) out.soft.push(r.soft)
    for (const p of r.data ?? []) out.found.push({ url: p.url, state: p.state })
  }
  for (const p of prs) {
    if (p.state !== 'OPEN') continue
    const r = await ghRun($, ['pr', 'view', p.url, '--json', 'state'])
    if (r.auth) return { ...out, authError: r.auth }
    if (r.soft) out.soft.push(r.soft)
    if (r.data?.state) out.states[p.url] = r.data.state
  }
  return out
}

// Merges a PR check into the fresh record. Returns true when a new PR appeared.
function mergePrs(s: S, c: PrCheck): boolean {
  let isNew = false
  for (const f of c.found) {
    const p = s.prs.find(x => x.url === f.url)
    if (p) p.state = f.state
    else {
      s.prs.push(f)
      isNew = true
    }
  }
  for (const [url, state] of Object.entries(c.states)) {
    const p = s.prs.find(x => x.url === url)
    if (p) p.state = state
  }
  return isNew
}

// C0, P4, C2: the moves code decides from PR facts. Returns true when it moved.
async function codeMoves($: any, s: S): Promise<boolean> {
  const hasOpen = s.prs.some(p => p.state === 'OPEN')
  if (hasOpen && (s.stage === 'unvetted' || s.stage === 'building' || s.stage === 'merged')) {
    await move($, s, 'pr-ready', 'code', 'tracked PR open')
    return true
  }
  if (s.stage === 'pr-ready' && s.prs.length > 0 && !hasOpen && s.prs.some(p => p.state === 'MERGED')) {
    await move($, s, 'merged', 'code', 'every tracked PR merged')
    return true
  }
  return false
}

// Checks GitHub, then folds the result and any code move into the record. Returns whether code moved.
async function syncPrs($: any, snap: S, extra?: (s: S) => void): Promise<{ s: S | undefined; codeMoved: boolean }> {
  const c = await checkPrs($, snap.prs, snap.branches)
  let codeMoved = false
  const s = await update($, async s => {
    const isNew = mergePrs(s, c)
    if (c.authError) await setFlag($, s, 'harness', `gh needs a login: ${c.authError}`, 'mod-gh')
    extra?.(s)
    codeMoved = await codeMoves($, s)
    if (codeMoved || isNew) s.suppressed = []
  })
  if (c.soft.length) void appendLog($, 'decisions', { kind: 'gh-soft-error', errors: c.soft })
  return { s, codeMoved }
}

function startPoll($: any, s: S) {
  if (poll || !s.prs.some(p => p.state === 'OPEN')) return
  poll = $.clock.every(POLL_MS, () => void pollTick($))
}

async function pollTick($: any) {
  const snap = await load($)
  if (!snap?.enabled || snap.paused || !snap.prs.some(p => p.state === 'OPEN')) {
    poll?.cancel()
    poll = null
    return
  }
  await syncPrs($, snap)
  await applyColor($)
}

// D1, D2, D4 (D3 is Haiku's evidence). Runs outside the lock.
async function doneGate($: any, s: S): Promise<string | null> {
  if (s.prs.some(p => p.state === 'OPEN')) return 'a tracked PR is still open'
  try {
    const agents = await $.agent.list()
    if (agents.some((a: any) => ['pending', 'running', 'waiting'].includes(a.status))) return 'background agents still running'
  } catch {}
  for (const b of s.branches) {
    const wt = await $.process.run(['git', 'worktree', 'list', '--porcelain'], { cwd, timeoutMs: 10000 })
    if (wt.stdout.includes(`branch refs/heads/${b}\n`)) return `worktree still checked out for ${b}`
    const br = await $.process.run(['git', 'branch', '--list', b], { cwd, timeoutMs: 10000 })
    if (br.stdout.trim()) return `local branch ${b} still exists`
  }
  return null
}

async function readGuide($: any): Promise<string> {
  try {
    return String(await $.fs.read(GUIDE_PATH))
  } catch {
    return 'Decide whether the session stage should change. Default to stay. Reply with JSON only: {"next","confidence","evidence","blocked","blocked_what","harness","harness_what","flag_evidence"}.'
  }
}

// Asks Haiku from a snapshot. Runs outside the lock; applyDecision() folds the answer in afterwards.
// `refresh` is Ben's explicit request (/session-color refresh): only then may Haiku clear pink.
async function judge($: any, s: S, refresh: { note: string } | null): Promise<Decision | null> {
  const moves = HAIKU_MOVES[s.stage].filter(m => !s.suppressed.includes(m))
  const msgs = await $.session.messages()
  const lastBen = [...msgs].reverse().find((m: any) => m.role === 'user' && m.text.trim() && !NOT_BEN_RE.test(m.text))
  const recent = msgs.slice(-8).map((m: any) => {
    const tools = (m.toolUses ?? [])
      .map((t: any) => `${t.name}${t.isError ? ' (error)' : ''}: ${JSON.stringify(t.input ?? {}).slice(0, 100)}`)
      .join('; ')
    return `${m.role.toUpperCase()}: ${m.text.slice(0, 700)}${tools ? `\n  tools: ${tools}` : ''}`
  })
  // The mod's own gh-check events never appear in the conversation, so Haiku is not asked about them.
  const visibleHarness = s.harness.filter(h => h.source !== 'mod-gh')
  const facts = {
    stage: s.stage,
    allowed_moves: ['stay', ...moves],
    blocked: s.blocked,
    harness_events: visibleHarness.slice(-3),
    tracked_prs: s.prs,
    last_move: s.last,
  }
  const flagsToJudge = [visibleHarness.length ? 'harness' : '', s.blocked ? 'blocked' : ''].filter(Boolean)
  const prompt = `${await readGuide($)}

## This session now
${JSON.stringify(facts, null, 1)}

## Ben's latest message
${lastBen ? lastBen.text.slice(0, 1500) : '(none)'}

## Recent conversation (oldest first)
${recent.join('\n')}
${
  refresh
    ? `
## Refresh requested by Ben
Ben asked for a re-check, usually after unblocking the session. Flags to judge: ${flagsToJudge.join(', ') || 'none'}.
For each flag listed, answer "clear" if the conversation (or Ben's note) shows it is resolved now, otherwise "unchanged", and put the line that shows it in flag_evidence. Also judge the stage as usual.
Ben's note: ${refresh.note || '(none)'}
`
    : ''
}
Reply with the JSON object only.`

  const t0 = await $.clock.now()
  const r = await $.model.complete({ model: 'haiku', prompt, maxTokens: 250, effort: 'low', timeoutMs: 30000 })
  const ms = (await $.clock.now()) - t0
  if (!r.isAnswered) {
    void appendLog($, 'decisions', { kind: 'haiku-error', reason: r.reason, ms })
    return null
  }
  let d: any
  try {
    d = JSON.parse(r.text.replace(/```json|```/g, '').trim())
  } catch {
    void appendLog($, 'decisions', { kind: 'haiku-unparsed', text: r.text, ms })
    return null
  }
  const confident = Number(d.confidence) >= MIN_CONFIDENCE && typeof d.evidence === 'string' && d.evidence.trim() !== ''
  const wantsMove = confident && moves.includes(d.next)
  const gate = wantsMove && d.next === 'done' ? await doneGate($, s) : null
  return { stageBefore: s.stage, moves, d, confident, gate, ms, usage: r.usage, prompt, refresh }
}

// Folds a Haiku answer into the fresh record (inside update). Returns a short summary for notices.
async function applyDecision($: any, s: S, dec: Decision): Promise<string> {
  const d = dec.d
  let applied = 'stay'
  if (dec.confident && dec.moves.includes(d.next) && !dec.gate) {
    if (s.stage === dec.stageBefore) {
      await move($, s, d.next, 'haiku', d.evidence)
      applied = d.next
    } else {
      applied = 'stale' // the stage changed while Haiku was judging; its move no longer applies
    }
  }
  const flagWhy = d.flag_evidence || d.evidence
  if (dec.confident && d.blocked === 'set') await setFlag($, s, 'blocked', d.blocked_what || d.evidence, 'haiku')
  if (dec.confident && d.blocked === 'clear') clearFlag($, s, 'blocked', () => false, `haiku: ${flagWhy}`)
  if (dec.confident && d.harness === 'set') await setFlag($, s, 'harness', d.harness_what || d.evidence, 'haiku')
  if (dec.refresh && dec.confident && d.harness === 'clear') {
    clearFlag($, s, 'harness', h => h.source === 'mod-gh', `haiku refresh: ${flagWhy}`) // F5: Ben asked
  }
  void appendLog($, 'decisions', {
    kind: dec.refresh ? 'haiku-refresh' : 'haiku',
    note: dec.refresh?.note,
    ms: dec.ms,
    usage: dec.usage,
    stage_before: dec.stageBefore,
    allowed: ['stay', ...dec.moves],
    answer: d,
    applied,
    gate: dec.gate,
    prompt_chars: dec.prompt.length,
    prompt: dec.prompt, // full input, so the tuning session can replay this case against a revised guide.md
  })
  return applied
}

// T1/T2: after each main-thread turn, from a timer.
async function evaluate($: any, reason: string) {
  const snap = await load($)
  if (!snap?.enabled || snap.paused) return
  const { s, codeMoved } = await syncPrs($, snap)
  if (s && reason === 'answer' && !codeMoved && s.stage !== 'done') {
    const dec = await judge($, s, null)
    if (dec) await update($, x => applyDecision($, x, dec).then(() => undefined))
  }
  await applyColor($)
  const fin = await load($)
  if (fin) startPoll($, fin)
}

function flagLine(name: string, before: Flag[], after: Flag[], why: string): string {
  if (!before.length) return ''
  const kept = after.at(-1)
  if (!kept) return `${name} cleared (${why})`
  return `${name} kept: "${kept.what.slice(0, 80)}" not shown resolved`
}

// /session-color refresh [note]: Ben-triggered re-evaluation, typically after unblocking.
async function refreshNow($: any, note: string) {
  const snap = await load($)
  if (!snap?.enabled || snap.paused) return
  const before = desiredColor(snap)
  // The mod's own gh-check events are re-checked by code: if gh works now, they're resolved.
  const ghOk = snap.harness.some(h => h.source === 'mod-gh') ? await ghAuthOk($) : null
  const { s } = await syncPrs($, snap, x => {
    if (ghOk) clearFlag($, x, 'harness', h => h.source !== 'mod-gh', 'gh check works again')
  })
  if (!s) return
  const dec = await judge($, s, { note })
  let applied = 'stay'
  const fin =
    (dec &&
      (await update($, async x => {
        applied = await applyDecision($, x, dec)
      }))) ||
    s
  await applyColor($)

  const why = ghOk ? 'gh check works again' : dec?.d?.flag_evidence || dec?.d?.evidence || 'resolved'
  const stageLine =
    fin.stage !== snap.stage
      ? `stage ${snap.stage} -> ${fin.stage}: "${dec?.d?.evidence ?? ''}"`
      : `stage ${fin.stage} unchanged${applied === 'stale' ? ' (changed while judging; re-run refresh)' : ''}${dec?.gate ? ` (done blocked: ${dec.gate})` : ''}`
  const lines = [
    flagLine('pink', snap.harness, fin.harness, why),
    flagLine('red', snap.blocked ? [snap.blocked] : [], fin.blocked ? [fin.blocked] : [], why),
    stageLine,
  ].filter(Boolean)
  const after = desiredColor(fin)
  const head = before === after ? `still ${after}` : `${before} -> ${after}`
  $.ui.toast(`session-color refresh: ${head}. ${lines.join('. ')}`, { timeoutMs: 10000 })
  void appendLog($, 'decisions', { kind: 'refresh-result', note, before, after, lines })
}

function statusText(s: S | undefined): string {
  if (!s) return 'session-color: not enabled for this session (`/session-color on` to start)'
  const flags = [
    ...s.harness.map(h => `pink (${h.source}): ${h.what.slice(0, 80)}`),
    s.blocked ? `red (${s.blocked.source}): ${s.blocked.what.slice(0, 80)}` : '',
  ]
    .filter(Boolean)
    .join('; ')
  return [
    `session-color: ${s.enabled ? (s.paused ? 'paused' : 'on') : 'off'}${s.debug ? ' (debug)' : ''}`,
    `stage: ${s.stage} (${STAGE_COLOR[s.stage]}), showing: ${s.applied ?? 'unknown'}`,
    flags ? `flags: ${flags}` : 'flags: none',
    `PRs: ${s.prs.map(p => `${p.url} ${p.state}`).join(', ') || 'none'}`,
    s.last ? `last move: ${s.last.from} -> ${s.last.to} by ${s.last.by} (${s.last.why})` : 'last move: none',
  ].join('\n')
}

// Creates the record if needed (S1, S3). Returns it.
async function ensureEnabled($: any): Promise<S> {
  return serial('state', async () => {
    const s = (await load($)) ?? fresh()
    s.enabled = true
    s.paused = false
    await save($, s)
    return s
  })
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    // Headless runs (`claude -p`, including the cldp title probe) never get colors.
    if (!e.isInteractive) return next(e)
    sid = await $.session.id()
    cwd = e.cwd
    GUIDE_PATH = `${$.plugin.root}/guide.md`
    LOG_DIR =
      (await $.env.get('SESSION_COLOR_DATA_DIR')) || `${await $.env.get('HOME')}/.claude/plugins/data/session-color`
    await $.process.run(['mkdir', '-p', LOG_DIR], { timeoutMs: 5000 })
    await $.command.register({
      name: 'session-color',
      description: 'Stage-driven session color: status, on, off, refresh [note], ack, debug on|off, feedback <text>',
      argumentHint: '[on|off|refresh [note]|ack|debug on|off|feedback <text>]',
    })
    let s = await load($)
    if (!s) {
      const flag = await $.env.get('CC_SESSION_COLOR')
      if (flag === 'on' || flag === '1') {
        s = await ensureEnabled($)
        void appendLog($, 'decisions', { kind: 'start', stage: s.stage })
      }
    }
    if (s?.enabled && !s.paused) {
      const started = s
      $.clock.after(0, () => void applyColor($))
      startPoll($, started)
    }
    return next(e)
  })

  // Manual /color (M1 to M4). The mod's own runs come from timers, which skip this hook.
  on('command.run', { command: 'color' }, async ($, e, next) => {
    const result = await next(e)
    const origin: any = e.origin
    if (!sid || (origin?.kind === 'plugin' && origin?.name === 'session-color')) return result
    const color = e.args.trim().toLowerCase()
    await update($, async s => {
      if (!s.enabled) return
      const before = { stage: s.stage, showing: s.applied }
      if (color === 'default') {
        s.paused = true // M2
        s.applied = null
      } else if (color === 'pink') {
        await setFlag($, s, 'harness', 'set by Ben', 'ben')
        s.applied = 'pink'
      } else if (color === 'red') {
        await setFlag($, s, 'blocked', 'set by Ben', 'ben')
        s.applied = 'red'
      } else if (COLOR_STAGE[color]) {
        const to = COLOR_STAGE[color]
        // M3: Ben reversed the mod's last automatic move.
        if (s.last && s.last.by !== 'ben' && s.last.to === s.stage && to === s.last.from) s.suppressed.push(s.last.to)
        clearFlag($, s, 'harness', () => false, `Ben set /color ${color}`) // F5
        clearFlag($, s, 'blocked', () => false, `Ben set /color ${color}`) // F7
        s.paused = false
        await move($, s, to, 'ben', `/color ${color}`)
        s.applied = color
      } else {
        s.applied = null // a bare /color picks a random color
      }
      if (before.showing !== color) void appendLog($, 'feedback', { kind: 'override', color, before, after: s.stage }) // M4
    })
    const now = await load($)
    if (now?.enabled) $.clock.after(0, () => void syncRexLabel($, now.paused ? null : now.applied))
    return result
  }).catch(($, e, next) => next(e))

  on('command.run', { command: 'session-color' }, async ($, e) => {
    const [sub = 'status', ...rest] = e.args.trim().split(/\s+/)
    if (sub === 'status' || sub === '') return { text: statusText(await load($)) }
    if (sub === 'on') {
      const s = await ensureEnabled($) // S3
      $.clock.after(0, () => void applyColor($))
      return { text: `session-color: on (stage ${s.stage})` }
    }
    if (!(await load($))) return { text: statusText(undefined) }
    if (sub === 'refresh') {
      const note = rest.join(' ')
      $.clock.after(0, () => void refreshNow($, note))
      return { text: 'session-color: re-evaluating (a notice shows the result)' }
    }
    if (sub === 'feedback') {
      const text = rest.join(' ')
      if (!text) return { text: 'usage: /session-color feedback <what was wrong>' }
      void appendLog($, 'feedback', { kind: 'feedback', text, state: await load($) })
      return { text: 'session-color: feedback logged' }
    }
    if (sub !== 'off' && sub !== 'ack' && sub !== 'debug') {
      return { text: 'usage: /session-color [on|off|refresh [note]|ack|debug on|off|feedback <text>]' }
    }
    const s = await update($, x => {
      if (sub === 'off') x.enabled = false
      if (sub === 'ack') clearFlag($, x, 'harness', () => false, 'Ben ran ack')
      if (sub === 'debug') x.debug = rest[0] !== 'off'
    })
    if (sub === 'off') {
      poll?.cancel()
      poll = null
      $.clock.after(0, () => void syncRexLabel($, null))
    }
    if (sub === 'ack') $.clock.after(0, () => void applyColor($))
    return { text: statusText(s) }
  })

  // T5a/T5b: PRs and pushed branches; F3: auth failures. Facts are computed first, then one quick update.
  on('tool.call', async ($, e, next) => {
    const ran: any = await next(e)
    if (!sid) return ran
    const isBash = e.tool === 'Bash'
    const isPrAction = PR_ACTION_RE.test(JSON.stringify(e).slice(0, 4000))
    const isPush = isBash && /\bgit\b[^|;&]*\bpush\b/.test(String((e as any).command))
    if (!isPrAction && !isPush && !ran?.isError) return ran
    const text = typeof ran?.text === 'string' ? ran.text : JSON.stringify(ran?.result ?? '')
    const urls = isPrAction && !ran?.isError ? (text.match(PR_URL_RE) ?? []) : []
    const branches =
      isPush && !ran?.isError
        ? [...text.matchAll(/->\s+([\w./-]+)/g)].map(m => m[1]).filter(b => b !== 'main' && b !== 'master')
        : []
    const authHit = ran?.isError ? text.match(AUTH_RE)?.[0] : undefined
    if (!urls.length && !branches.length && !authHit) return ran
    await update($, async s => {
      if (!s.enabled) return
      for (const url of urls) if (!s.prs.some(p => p.url === url)) s.prs.push({ url, state: 'OPEN' })
      for (const b of branches) if (!s.branches.includes(b)) s.branches.push(b)
      if (authHit) await setFlag($, s, 'harness', `${e.tool}: ${authHit}`, 'tool-auth')
    })
    return ran
  }).catch(($, e, next) => next(e))

  // F1
  on('classic.PermissionDenied', async ($, e, next) => {
    if (sid) {
      const what = `${(e as any).tool_name} denied: ${String((e as any).reason).slice(0, 160)}`
      await update($, async s => {
        if (s.enabled) await setFlag($, s, 'harness', what, 'permission')
      })
    }
    return next(e)
  }).catch(($, e, next) => next(e))

  // F2
  on('classic.StopFailure', async ($, e, next) => {
    const err = String((e as any).error)
    if (sid && AUTH_STOP_ERRORS.includes(err)) {
      await update($, async s => {
        if (s.enabled) await setFlag($, s, 'harness', `Claude Code: ${err}`, 'claude-login')
      })
    }
    return next(e)
  }).catch(($, e, next) => next(e))

  // T1: evaluate after each main-thread turn, off the turn's path.
  on('turn.complete', async ($, e, next) => {
    const result = await next(e)
    if (e.agentId !== undefined || !sid) return result
    const reason = String((e as any).reason)
    $.clock.after(0, () => void evaluate($, reason))
    return result
  })
}
