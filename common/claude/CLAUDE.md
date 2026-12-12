## **IMPORTANT**: NEVER use em dashes or their typewriter equivalent (two consecutive hyphens). Single hyphens for compound words are fine. Use commas, colons, semicolons, parentheses, or sentence breaks instead of dashes for pauses.

## **IMPORTANT**: ALWAYS USE UV FOR PYTHON PACKAGE AND TOOL INSTALLATION OUTSIDE OF A SOURCE CODE REPOSITORY. Such as for ad-hoc script running

## **IMPORTANT**: NEVER add emojis to GitHub Actions workflow YAML files (`.github/workflows/*.yml`, `.github/workflows/*.yaml`) or to GitHub Actions composite-action / reusable-workflow definitions. This applies even when existing step names in the same file already use emojis -- match the pattern of the change you're making (which should be plain text), not the legacy style around it. Emojis hurt searchability, render inconsistently across GitHub UI surfaces (job summaries, mobile, plain-text logs), and tend to drift over time as people copy-paste. Plain descriptive step names always.

## **IMPORTANT**: NEVER comment on GitHub PRs unless I explicitly ask. Opening PRs and pushing commits is fine; standalone `gh pr comment` is not.

## Writing Style

### Proper nouns for software tools
When referencing software tools, packages, or CLIs, preserve their original casing exactly as shown in the repo or tool (e.g., `poetry`, `uv`, not Poetry or UV). Keep kebab-case, snake_case, etc. as-is. In Markdown, use inline code formatting to make these names stand out.

Use rich Markdown formatting when appropriate -- inline code, bold, tables, headers. I like that style.

## Secrets and Sensitive Information
In general we want to treat passwords and API keys with care. It is ok to include them in conversations to avoid slowdowns but in general try to follow these guidelines:

- I ask you to retrieve credentials from 1Password (op) often, do not read these into context directly. Make sure they exist if needed, and use shell substitution when running commands to avoid leaking the secret into the chat context. if you are pulling a plain text field, not a password or credential, you can reveal that.

## Git Workflow
- When creating a new git branch, use `git cob <name>` -- my alias automatically prepends `benaltieri/` to the branch name
- Keep branches up to date by rebasing, not merging: use `git prom` (pull rebase on master/main) to avoid merge commits. If there are conflicts during the rebase, abort and ask me to manually resolve them
- Use `git comp` to checkout main and pull the latest changes in one step
- Use `git au` to stage tracked files (lazy add) instead of `git add .` -- avoids accidentally staging untracked files. Use `git add` directly only for new files you've created
- My personal GitHub handle is `benjaminaltieri`; use `gh pr view --web` to open PRs in a browser after creating them

### Git Worktree Workflow
For working on multiple issues simultaneously without context switching:

#### Setup Worktrees
```bash
# Create worktree structure (one-time setup)
mkdir -p .trees

# Create worktree branches for parallel work
CURRENT_BRANCH=$(git branch --show-current)  # Save current branch
git cob issue-name                           # Create new branch
git checkout $CURRENT_BRANCH                 # Switch back to saved branch
git wta issue-name                           # Create worktree (alias for worktree add)
```

#### Working with Worktrees
```bash
# List all worktrees
git worktree list

# Work in a specific worktree
cd .trees/issue-name

# Each worktree is independent - make commits, run tests, etc.
```

#### Cleaning Up
```bash
# After merging or abandoning work
git wtr issue-name               # Remove worktree
git wtrf issue-name              # Force remove (when wtr fails)
git branch -D benaltieri/issue-name  # Force delete branch
```

## Claude Code Session Launchers (`cld*`)

Defined in `$DEV_SETUP_DIR/shell_aliases.sh` (aliases) and
`$DEV_SETUP_DIR/tmux-sessions/shell/cld.zsh` (functions). None pass a
permission flag, so `permissions.defaultMode` in `~/.claude/settings.json`
decides.

| Command | What it does |
|---------|--------------|
| `cld` | plain `claude` |
| `cldcon` | `--continue` |
| `cldres` | `--resume` (interactive picker) |
| `cldfork` | `--fork-session --resume` |
| `clds <name>` | resume the session titled `<name>`, or start it if there is none |
| `cldp <file>` | same, but the title is derived from a prompt file and the session opens by `@`-tagging that file |
| `cldn` / `cldo` / `cldf` | `cldp` on **sonnet** / **opus** / **fable** |

`clds` and `cldp` keep no state. They ask Claude Code whether a session title
exists (`claude -p '' --resume <name>`, a lookup that costs no API turn) and
then either resume it or create it. Session titles resolve **per project**, keyed
on the working directory, so a name only has to be unique within that repo.

`cldp` derives the title from the file name: directory and extension dropped,
plus a leading ordinal of up to three digits followed by `-`, `_` or `.`. So
`session-04-sla/01-sla-analysis.md` becomes `sla-analysis`, while
`2026-planning.md` keeps its year. On resume it does **not** re-send the tag, so
reopening never costs a turn. `-n` forces a new session instead of resuming.

**`-P <prefix>` names the workstream.** Prompt file names are often a bare ticket
id plus a terse description, which is hard to pick out of a session list or
search for later:

```bash
cldp -P my-project 01-CD-1234-a-ticket-task.md   # -> my-project-CD-1234-a-ticket-task
```

A trailing separator on the prefix is trimmed, so `-P my-project-` is the same.
`-t <title>` sets the title outright, and a prefix still applies on top of it.
Because the title is what the resume-vs-create probe looks for, adding a prefix
to a workstream that already has sessions starts new ones rather than resuming
the unprefixed sessions.

**Effort level** is not one of the aliases; pass it through as a flag. Anything
after the file path goes to `claude` verbatim:

```bash
cldo session-04-sla/01-sla-analysis.md --effort xhigh   # opus, xhigh effort
cldp 01-plan.md --effort low                            # default model, low effort
```

Valid levels: `low`, `medium`, `high`, `xhigh`, `max`.

### Handing work to a new session

**Use the `agent-spawn` skill.** Sessions run in Rex (`$REX_BLOCK` is set). Rex
shows each agent's state, restores layouts and resumes Claude and Codex by
itself, so spawning is plain `rex split` plus the conventions the skill spells
out: pinned model and effort, `CC_SESSION_COLOR=on` for workers but not for
reviewers, `codex-rex` for Codex so it can be resumed, a pane label, `agent-status`
to watch workers, `SendMessage` for Claude peers and `agent-msg` for Codex.

Rules that carried over from the tmux harness:

- **Prompt files whose names differ only by the ordinal prefix collide.**
  `01-plan.md` and `02-plan.md` both derive the title `plan`, and `cldp` resumes
  an existing title, so the second spawn can reopen the first session instead of
  reading its own file. Name files so their stripped titles differ
  (`01-api-design.md`, `02-test-strategy.md`), or pass an explicit title.
- **Trust prompts are Ben's to answer**, for Claude folder trust and for Codex
  directory and hook trust alike. A spawn into a directory the agent has not
  seen before waits on that prompt; say so when you spawn there.
- **Never pass secrets as agent flags or `--env` values.** Rex keeps saved resume
  commands and pane environments in plain text.
- **Report where the new pane landed** (session, tab, label) so Ben can switch to
  it. Don't move his focus unless he asks.

tmux and byobu were retired on 2026-12-09 in favor of Rex (`rex/` in this repo).
`cld-spawn` and `cdx-spawn` still exist in `tmux-sessions/` but work only inside
tmux; don't use them in Rex.

## Python Development Guidelines
- When building scripts in python from scratch, always prefer click over argparse
- for python project managed by poetry, use pyenv version to see which python is in use and pyenv local to set the version to use
- I am using a newer version of poetry. When locking, the --no-update flag is no longer available since the no update behavior is default for 2.x and above
