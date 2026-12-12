## Agent harness: Rex, `cld*` launchers, `agent-spawn`

Sessions run in **Rex** (`$REX_BLOCK` is set), which multiplexes panes, shows each agent's
state, keeps layouts and resumes Claude and Codex after a restart. dev-setup installs the
pieces from `common/`: the `cld*` launchers, `agent-status` / `agent-msg`, `codex-rex`, the
`agent-spawn` skill, and the `session-color` mod.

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

### Handing work to a new session
**Use the `agent-spawn` skill.** Spawning is plain `rex split` plus the conventions the skill
spells out: pinned model and effort, `CC_SESSION_COLOR=on` for workers but not for reviewers,
`codex-rex` for Codex so it can be resumed, a pane label, `agent-status` to watch workers,
`SendMessage` for Claude peers and `agent-msg` for Codex.

- **Prompt files whose names differ only by the ordinal prefix collide.** `01-plan.md` and
  `02-plan.md` both derive the title `plan`, and `cldp` resumes an existing title, so the second
  spawn can reopen the first session. Name files so their stripped titles differ, or pass `-t`.
- **Trust prompts are Ben's to answer**, for Claude folder trust and for Codex directory and hook
  trust alike. A spawn into a directory the agent has not seen before waits on that prompt; say so.
- **Never pass secrets as agent flags or `--env` values.** Rex keeps saved resume commands and pane
  environments in plain text.
- **Report where the new pane landed** (session, tab, label) so Ben can switch to it. Don't move
  his focus unless he asks.
