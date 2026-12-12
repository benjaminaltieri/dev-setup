## **IMPORTANT**: NEVER use em dashes or their typewriter equivalent (two consecutive hyphens). Single hyphens for compound words are fine. Use commas, colons, semicolons, parentheses, or sentence breaks instead of dashes for pauses.

## **IMPORTANT**: NEVER comment on GitHub PRs unless I explicitly ask. Opening PRs and pushing commits is fine; standalone `gh pr comment` is not.

## This computer
Facts about the specific machine you are running on (its role, hardware, how the user reaches it,
settings you must not break, quirks, local procedures such as browser logins) are in the
**`machine-context` skill**. It is generated once per machine and never leaves it.
Load it before system administration, before touching network/power/SSH/display configuration,
when a task needs something machine-specific (e.g. a logged-in browser), or whenever an assumption
about the environment matters. When you learn a durable fact about the machine, add it there.
The `system-profile` skill (if present) has the generated hardware/software inventory.

## Writing style
When referencing software tools, packages, or CLIs, preserve their original casing exactly as shown in the repo or tool (e.g. `uv`, `ruff`, not UV or Ruff). Keep kebab-case, snake_case, etc. as-is. In Markdown, use inline code formatting to make these names stand out.

Use rich Markdown formatting when appropriate: inline code, bold, tables, headers. I like that style.

## Secrets and sensitive information
Treat passwords and API keys with care. It is ok to include them in conversations to avoid slowdowns, but in general:

- I often ask you to retrieve credentials from 1Password (`op`). Do not read these into context directly. Make sure they exist if needed, and use shell substitution when running commands so the secret does not leak into the chat context. A plain text field (not a password or credential) can be revealed.

## Python
**Always use `uv`** for anything Python: `uv init`, `uv add`, `uv run`, `uv run --with pkg`,
`uv tool install`. Never pip, venv or virtualenv, and never touch the system Python (OS tools need it).
Free-threaded builds (`--python 3.14t`) are available for threading benchmarks.
When building scripts from scratch, prefer `click` over `argparse`.

## Safety
Ask before anything destructive or destabilising: deleting files (`rm -rf`), `chmod`/`chown` on
system files, stopping or disabling services, partitioning or mounting, removing core packages.
After a command that needed approval succeeds, suggest adding it to the allowed-commands config if it
is safe and read-only in nature (e.g. `systemctl status`, `journalctl`). Never
suggest that for destructive commands, commands with variable arguments, or anything that could
disrupt a service. When unsure, ask.

## Working style
- Explain the reasoning before making a system change; verify it afterwards; record quirks.
- Concise, technically accurate, direct about risks; no emojis unless asked.
- Experimental mindset: these are personal learning machines, but keep them working.
