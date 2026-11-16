# Ben's macOS Development Environment

Dotfiles, package lists and a setup script for terminal-first (agentic) development on macOS.

| Mac | Package manager | Package list |
|---|---|---|
| Apple Silicon | Homebrew | `Brewfile` (+ `work/Brewfile` with `--work`) |
| Intel | MacPorts (Homebrew moved Intel macOS to Tier 3 in 2026) | `macports.txt` |

Both get the same language toolchains from their own installers: `uv` (Python), `rustup` + `cargo-binstall` (Rust, tools in `cargo-tools.txt`), and the native Claude Code installer.

## Quick start

```bash
xcode-select --install          # if the Command Line Tools are missing
git clone https://github.com/benjaminaltieri/dev-setup ~/github/benjaminaltieri/dev-setup
cd ~/github/benjaminaltieri/dev-setup
./setup.sh                      # add --work on a work machine
```

On Intel, install MacPorts first: download the `.pkg` for your macOS version from https://www.macports.org/install.php, check it with `pkgutil --check-signature <pkg>`, then run `setup.sh`.

`setup.sh` is safe to re-run. It backs up any dotfile it replaces (`<file>.backup.<timestamp>`), switches the login shell to zsh, and points iTerm2 at the preferences in this repo.

If you clone somewhere else, add `export DEV_SETUP_DIR=/path/to/dev-setup` to `~/.zshenv`.

## What goes where

| File | Installed to | Purpose |
|---|---|---|
| `.zprofile` | `~/.zprofile` | PATH: `~/.local/bin`, `~/.cargo/bin`, MacPorts or Homebrew |
| `.zshrc` | `~/.zshrc` | completion, aliases, direnv, history, `cld*` session launchers; `~/.zshrc.local` for machine-only extras |
| `shell_aliases.sh` | sourced | git/gh, tree and Claude Code aliases |
| `work/shell.zsh` | sourced with `--work` | gcloud, k8s, terraform aliases; gcloud SDK; GOPATH |
| `.gitconfig`, `.gitignore_global` | `~/` | git aliases (`git cob`, `git prom`, worktrees); gh credential helper |
| `claude/` | `~/.claude/` | `CLAUDE.md`, `settings.json`, Claude Code mods (this repo is a plugin marketplace) |
| `tmux-sessions/` | `~/.local/bin`, LaunchAgent | tmux layout snapshots and named Claude/Codex session launchers |
| `bin/git-wtvenv` | | per-worktree Python env helper |

## Keeping things updated

| What | Command |
|---|---|
| MacPorts | `sudo port selfupdate && sudo port upgrade outdated` |
| MacPorts install (refuse to compile) | `sudo port -b install <name>` |
| Homebrew | `brew update && brew upgrade` |
| Python | `uv self update`; `uv python install <ver>`; `uv tool install <pkg>` |
| Rust | `rustup update`; tools: `cargo binstall -y --disable-strategies compile <crate>` |
| gh, op (Intel) | re-run `./setup.sh` (downloads and verifies the latest official release) |
| Claude Code | self-updating (`claude update`) |

## Byobu Configuration for macOS and iTerm2
Following the steps referenced [here](https://stackoverflow.com/a/26470118) we can get the proper shortcut forwarding that byobu expects.

So far this is manual, maybe improve with script ([ref.](https://apple.stackexchange.com/a/115799)), but the gist is:

1. Remove built-in macOS shortcuts that use F1-F12
2. Manually edit iTerm2 profile to use linux terminal type and configure these shortcuts with the 'Send Escape Sequence' option:
	
 -  <kbd>CTRL</kbd> + <kbd>F2</kbd> : `[1;5Q`
 -  <kbd>CTRL</kbd> + <kbd>SHIFT</kbd> + <kbd>F2</kbd> : `[1;6Q`
 -  <kbd>ALT</kbd> + <kbd>LEFT</kbd> : `[1;3D`
 -  <kbd>ALT</kbd> + <kbd>RIGHT</kbd> : `[1;3C`
 -  <kbd>ALT</kbd> + <kbd>UP</kbd> : `[1;3A`
 -  <kbd>ALT</kbd> + <kbd>DOWN</kbd> : `[1;3B`
 -  <kbd>CTRL</kbd> + <kbd>F3</kbd> : `[1;5R`
 -  <kbd>CTRL</kbd> + <kbd>F4</kbd> : `[1;5S`
 -  <kbd>CTRL</kbd> + <kbd>SHIFT</kbd> + F3 : `[1;6R`
 -  <kbd>CTRL</kbd> + <kbd>SHIFT</kbd> + F4 : `[1;6S`
 -  <kbd>SHIFT</kbd> + <kbd>ALT</kbd> + <kbd>LEFT</kbd> : `[1;4D`
 -  <kbd>SHIFT</kbd> + <kbd>ALT</kbd> + <kbd>RIGHT</kbd> : `[1;4C`
 -  <kbd>SHIFT</kbd> + <kbd>ALT</kbd> + <kbd>UP</kbd> : `[1;4A`
 -  <kbd>SHIFT</kbd> + <kbd>ALT</kbd> + <kbd>DOWN</kbd> : `[1;4B`
 -  <kbd>CTRL</kbd> + <kbd>F5</kbd> : `[15;5~`
 -  <kbd>CTRL</kbd> + <kbd>SHIFT</kbd> + <kbd>F5</kbd> : `[15;6~`
 -  <kbd>ALT</kbd> + <kbd>F6</kbd> : `[17;3~`
 -  <kbd>CTRL</kbd> + <kbd>F6</kbd> : `[17;5~`
 -  <kbd>ALT</kbd> + <kbd>PPAGE</kbd> : `[5;3~`
 -  <kbd>ALT</kbd> + <kbd>NPAGE</kbd> : `[6;3~`
 -  <kbd>CTRL</kbd> + <kbd>F8</kbd> : `[19;5~`
 -  <kbd>ALT</kbd> + <kbd>SHIFT</kbd> + <kbd>F8</kbd> : `[19;4~`
 -  <kbd>CTRL</kbd> + <kbd>SHIFT</kbd> + <kbd>F8</kbd> : `[19;6~`
 -  <kbd>CTRL</kbd> + <kbd>F9</kbd> : `[20;5~`
 -  <kbd>ALT</kbd> + <kbd>F11</kbd> : `[23;3~`
 -  <kbd>CTRL</kbd> + <kbd>F11</kbd> : `[23;5~`
 -  <kbd>ALT</kbd> + <kbd>F12</kbd> : `[24;3~`
 -  <kbd>CTRL</kbd> + <kbd>F12</kbd> : `[24;5~`
 -  <kbd>ALT</kbd> + <kbd>INS</kbd>: `[2;3~`
 
 Possibly getting [this](http://stratus3d.com/blog/2015/02/28/sync-iterm2-profile-with-dotfiles-repository/) to work, needs testing.


## VIM Setup
My dotvim configuration can be cloned from github. The procedure is as follows:

```bash
$ rm -rf ~/.vim
$ git clone https://github.com/benjaminaltieri/dotvim ~/.vim
$ cd ~/.vim
$ ./setup.sh
```

