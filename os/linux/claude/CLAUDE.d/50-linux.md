## Linux (Ubuntu)
- Packages come from apt, plus the third-party repos dev-setup `os/linux/install.sh` adds
  (GitHub CLI, Docker, Google Cloud, VS Code, Chrome). Toolchains are user-level: `uv`, rustup,
  nvm, Go in `/usr/local/go`.
- The shell is bash. `~/.bashrc` has one managed `dev-setup` block; change it in the repo, not in place.
- No poetry or pyenv here: Python is `uv` only.
- Codex runs with **no sandbox** by default here (`sandbox_mode = "danger-full-access"` in
  `~/.codex/config.toml`, set by `os/linux/install.sh`): Ubuntu's AppArmor userns restriction
  stops its bubblewrap sandbox, so sandboxed commands fail. Don't pass `-s`/`--sandbox` to
  re-enable it when spawning Codex.
- `agy` runs with **no permission prompts** by default here (`"toolPermission": "always-proceed"`
  in `~/.gemini/antigravity-cli/settings.json`, set by `os/linux/install.sh`), for the same reason:
  its Auto mode needs a sandbox that cannot run, and the fallback asks before every command and
  file write. Still pass `--dangerously-skip-permissions` when spawning it, so the session does
  not depend on that file.
