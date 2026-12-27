## Agent harness: Rex, `cld*` launchers, `agent-spawn`

Sessions run in **Rex** (`$REX_BLOCK` is set), which multiplexes panes, shows each agent's
state, keeps layouts and resumes Claude, Codex and the Antigravity CLI (`agy`) after a restart.
dev-setup installs the pieces from `common/`: the `cld*` and `agy*` launchers, `agent-status` /
`agent-msg`, `codex-rex`, `agy-rex`, the `agent-spawn` skill, and the `session-color` mod.

### Session launchers (`cld*`)
One executable, `common/bin/cld`, linked into `~/.local/bin` under each name, so they work from
any shell and from a line typed into a pane. None pass a permission flag, so
`permissions.defaultMode` in `~/.claude/settings.json` decides.

| Command | What it does |
|---------|--------------|
| `cld` | plain `claude` |
| `cldcon` | `--continue` |
| `cldres` | `--resume` (interactive picker) |
| `cldfork` | `--fork-session --resume` |
| `clds <name>` | resume the session titled `<name>`, or start it if there is none |
| `cldp <file>` | same, but the title is derived from a prompt file and a new session opens by `@`-tagging that file |
| `cldn` / `cldo` / `cldf` | `cldp` on **sonnet** / **opus** / **fable** |
| `agys <name>` / `agyp <file>` | the same two for **agy** (see below) |

`clds` and `cldp` keep no state. They ask Claude Code whether a session title exists
(`claude -p '' --resume <name>`, a lookup that costs no API turn) and then resume it or create it.
Titles resolve **per project**, keyed on the working directory, so a name only has to be unique
within that repo. In Rex they also label the pane with the title.

`cldp` derives the title from the file name: directory and extension dropped, plus a leading
ordinal of up to three digits followed by `-`, `_` or `.`. So `prompts/01-api-design.md` becomes
`api-design`, while `2026-planning.md` keeps its year. On resume it does **not** re-send the tag,
so reopening never costs a turn. `-n` forces a new session.

**`-P <prefix>` names the workstream**, so sessions are easy to find in a list later:

```bash
cldp -P website 01-fix-login-redirect.md   # -> website-fix-login-redirect
```

A trailing separator on the prefix is trimmed. `-t <title>` sets the title outright, and a prefix
still applies on top. Because the title is what the resume-vs-create probe looks for, adding a
prefix to a workstream that already has sessions starts new ones.

Anything after the file path goes to `claude` verbatim, e.g. effort
(`low`, `medium`, `high`, `xhigh`, `max`):

```bash
cldo prompts/01-api-design.md --effort xhigh   # opus, xhigh effort
cldp 02-test-strategy.md --effort low          # default model, low effort
```

### Antigravity CLI (`agy`)
`agy` is a third agent beside Claude Code and Codex, here for Google's Gemini models
(`agy models`). It reports its state to Rex by itself, so `agent-status` and `agent-msg` work
on it unchanged. What dev-setup adds:

| Command | What it does |
|---------|--------------|
| `agy-rex` | runs `agy` so that Rex can resume the pane, keeping its `--model`, `--effort`, `--mode` and permission flag; the `agy` alias points at it, and subcommands and `-p` pass straight through |
| `agys <name>` / `agyp <file>` | `clds` / `cldp` for agy: same title rules, `-P`, `-t`, `-n`, same pane label; a new session is told to read the file |
| `agy-reply <block\|id>` | prints an agy session's whole last reply as plain text, from its transcript |
| `agy-acp <prompt\|@file>` | one agy turn over ACP with no pane, returned as structured data (`--json`) |

agy cannot name a conversation or resume by title, so `agys` and `agyp` keep titles in
`~/.local/state/agy-rex/titles.tsv` (written by `agy-rex`), per directory.

```bash
agyp -P website 03-review.md --model gemini-4-neon-high --dangerously-skip-permissions
agy -p "question" --model gemini-4-neon-high --dangerously-skip-permissions --output-format json
```

Three rules for every agy run, in a pane or not:

- **Always pass `--dangerously-skip-permissions`.** Without it agy asks before every command and
  file write, and a spawned or print-mode session stops there. Same posture as Codex.
- **Always pin `--model`, from "Which model" below.** `agy models` is the live list; the effort is
  the slug's suffix (`low`, `medium`, `high`, and `xhigh` where the model has it).
- **Never a `claude-*` model**, although `agy models` lists them, unless Ben explicitly asks for
  one in that request. agy is here for the Gemini models; Claude work goes to Claude Code.

### Which model
Pin the model on every spawn. One table for all three agents; the `agent-spawn` skill has the
longer version with the spawn commands.

**The names are a snapshot (2026-12-22) and go stale fast.** The roles outlast the slugs: each
agent has a default, a heavier model for depth and a lighter one for speed and volume. A
coordinator should check what the installed agents actually expose before a spawn that matters,
when a slug is refused, and every so often anyway, then pick the current model for the role and
tell Ben what changed so this table gets updated:

```bash
claude --help | grep -A3 -- '--model'    # Claude's aliases (and /model in a session)
jq -r '.models[] | select(.visibility == "list") | "\(.slug)\t\(.description)"' ~/.codex/models_cache.json   # Codex
agy models                                # agy
```

| Agent | Model | What it is | Use it for |
|-------|-------|------------|------------|
| Claude | `opus`, effort `high` | the default worker | building, coordinating |
| Claude | `fable`, effort `high` or more | the most capable Claude, heaviest on tokens | the most complex work when the token budget is there: extended runs, deep reasoning, the hardest design or debugging |
| Claude | `sonnet` | lighter and faster | a long mechanical pass |
| Codex | `gpt-6.2-sol` | GPT-6.2 Sol: OpenAI's fast go-to coding model, 500K context | the default for Codex: independent review, implementation, a second implementation to compare |
| Codex | `gpt-6.3-astra` | GPT-6.3 Astra: the top model, costliest, 272K context | the hardest review or bug, a complex multi-step project |
| Codex | `gpt-6.1-terra` | GPT-6.1 Terra: efficient, best at visual understanding and computer use | screenshots, mockups, driving a browser or app; narrowly scoped fixes |
| Codex | `gpt-6-luna` | GPT-6 Luna: fast and by far the cheapest | small well-defined edits, extraction, triage, repeated jobs |
| agy | `gemini-4-neon-high` | Gemini 4 Neon: the default reasoning model, 512K context | the default for agy: code review, debugging, multi-file changes; `-xhigh` for the hardest |
| agy | `gemini-4-carbon-high` | Gemini 4 Carbon: strongest for long-horizon work, heaviest and costliest | architecture review, security audit, adversarial verification, long autonomous runs |
| agy | `gemini-helium-high` | Gemini Helium: the fast, efficient executor, newest of the four, 512K context | the default for fast work: well-specified build tasks, mechanical passes, several workers at once |
| agy | `gemini-4-hydrogen-medium` | Gemini 4 Hydrogen: the older fast model, the fallback for Helium | routine edits and quick lookups (`-low`) when Helium is not available |
| agy | `gemini-pro-orchestrator-neon` | Orchestrator: Neon plans and reviews, Helium executes | one agent taking a feature or fix from plan to verified change (`gemini-pro-orchestrator`: Carbon plans) |

- **Claude:** Opus is the default; Fable for the most complex, longest or deepest work, at a
  higher token cost; Sonnet for volume. Effort is `--effort <low|medium|high|xhigh|max>`.
- **Codex:** start with Sol; Astra for complex projects, Luna for small repeatable ones, Terra when
  the work is visual. Effort is `-c model_reasoning_effort=<low|medium|high|xhigh|max|ultra>`
  (`high` is the usual spawn; unpinned it starts at `low`; `ultra` delegates to subagents). Do not
  pin the previous generations still in the picker (`gpt-6.1-sol`, `gpt-6.2-astra`, `gpt-6-astra`,
  `gpt-6-sol`). Quota is the ChatGPT plan's, shared by all models (`/status` in a session).
- **agy:** two tiers, in Google's order: Neon and Carbon reason, Helium and Hydrogen execute.
  Start from Neon, go up to Carbon for depth, down to Helium for speed and volume. The effort is
  the slug's suffix. All of them share one Gemini quota (`agy usage`); Carbon and fan-outs spend
  it fastest. Only what `agy models` lists exists for this account (no Argon), and never a
  `claude-*` model there unless Ben asks.
- The Codex and agy rows are the vendors' own positioning (https://developers.openai.com/codex/models,
  https://antigravity.google/docs/models, read 2026-12-22), not measurements made here. Every
  Codex and agy model listed ran on Ben's accounts that day.

### Handing work to a new session
**Use the `agent-spawn` skill.** Spawning is plain `rex split` plus the conventions the skill
spells out: pinned model and effort, `CC_SESSION_COLOR=on` for workers but not for reviewers,
`codex-rex` for Codex and `agyp` for agy so they can be resumed, a pane label, `agent-status` to
watch workers, `SendMessage` for Claude peers, and `agent-msg` for Codex, agy and any Claude session
`ListAgents` does not show (Remote Control off, or another Claude account). It also covers
running agy with no pane (print mode, `agy-acp`), and workers on another machine.

- **Prompt files whose names differ only by the ordinal prefix collide.** `01-plan.md` and
  `02-plan.md` both derive the title `plan`, and `cldp` resumes an existing title, so the second
  spawn can reopen the first session. Name files so their stripped titles differ, or pass `-t`.
- **Trust prompts are Ben's to answer**, for Claude folder trust, Codex directory and hook trust
  and agy workspace trust alike. A spawn into a directory the agent has not seen before waits on
  that prompt; say so. An agy permission dialog (`blocked (permission)`) means its
  skip-permissions flag was left off: report it, do not answer it.
- **Never pass secrets as agent flags or `--env` values.** Rex keeps saved resume commands and pane
  environments in plain text.
- **Another of Ben's machines** is a Rex host: `rex hosts` lists them, `rex -S <host>`,
  `agent-status -S <host>` and `agent-msg -S <host>` act there. Results come back as a git branch
  the worker pushes. Follow the skill's `references/other-machines.md`, and never fall back to
  this machine without saying so.
- **Report where the new pane landed** (machine if not this one, session, tab, label) so Ben can switch to it. Don't move
  his focus unless he asks.
