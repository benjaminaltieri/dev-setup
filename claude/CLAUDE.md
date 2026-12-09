# Global instructions (all machines, all projects)

Installed to `~/.claude/CLAUDE.md` by dev-setup's `setup.sh`. Edit it in the dev-setup repo, not in place.

## This computer
Facts about the specific machine you are running on (its role, hardware, how the user reaches it,
settings you must not break, quirks, local procedures such as browser logins) are in the
**`machine-context` skill**. It is generated once per machine and never leaves it.
Load it before system administration, before touching network/power/SSH/display configuration,
when a task needs something machine-specific (e.g. a logged-in browser), or whenever an assumption
about the environment matters. When you learn a durable fact about the machine, add it there.
The `system-profile` skill (if present) has the generated hardware/software inventory.

## Git
### Merge strategy
Always prefer rebase over creating merge commits for clean history, and in general squash and merge
when merging locally (although I usually merge via GitHub). Prompt me for input when handling
non-trivial merge conflicts due to rebase. Squashing a branch in order to cleanly rebase is
acceptable if confirmed by me. For large implementations with large functional changes encapsulated
in a single branch (develop or large feature branch) you can rebase without squashing.

## Python
**Always use `uv`** for anything Python: `uv init`, `uv add`, `uv run`, `uv run --with pkg`,
`uv tool install`. Never pip, venv or virtualenv, and never touch the system Python (OS tools need it).
Free-threaded builds (`--python 3.14t`) are available for threading benchmarks.

## Safety
Ask before anything destructive or destabilising: deleting files (`rm -rf`), `chmod`/`chown` on
system files, stopping or disabling services, partitioning or mounting, removing core packages.
After a command that needed approval succeeds, suggest adding it to the allowed-commands config if it
is safe and read-only in nature (e.g. `sudo apt update`, `systemctl status`, `journalctl`). Never
suggest that for destructive commands, commands with variable arguments, or anything that could
disrupt a service. When unsure, ask.

## Working style
- Explain the reasoning before making a system change; verify it afterwards; record quirks.
- Concise, technically accurate, direct about risks; no emojis unless asked.
- Experimental mindset: these are personal learning machines, but keep them working.
