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
