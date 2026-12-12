# Linux layer (`os/linux/`)
Targeting Ubuntu 24.04 (Noble). Run through the root `setup.sh`, which detects Linux.

## Usage
```bash
sudo apt install -y git gh && gh auth login
git clone git@github.com:benjaminaltieri/dev-setup.git ~/github.com/benjaminaltieri/dev-setup
cd ~/github.com/benjaminaltieri/dev-setup
./setup.sh                    # workstation
./setup.sh --role headless    # lid-closed agent box (see roles/headless/README.md)
```
Everything is idempotent, so re-run it after changing anything here. Log out and back in afterwards
so the `docker` group membership takes effect.

## What it installs
### apt
* `build-essential`, `cmake`, `pkg-config` - native build tools
* `universal-ctags` - source tagging (replaces `exuberant-ctags`)
* `gh` - GitHub CLI from cli.github.com, pinned above Ubuntu's older package (replaces the old `hub` snap)
* `git`, `vim`, `curl`, `jq`, `tree`
* `gnome-tweaks` - GNOME settings UI

### Third-party apt repos
* Docker Engine with the buildx and compose plugins
* Google Cloud CLI, `kubectl`, GKE auth plugin
* VS Code
* Google Chrome (the .deb adds its own repo)

### User-level toolchains
* [uv](https://docs.astral.sh/uv/) with Python 3.14 and 3.13, regular and free-threaded (`3.14t`, `3.13t`).
  **All Python work goes through uv**: no pip, virtualenv or virtualenvwrapper.
* Rust via rustup
* Node.js LTS via nvm
* Go, installed to `/usr/local/go`

## Home folder changes
* `~/.gitconfig` (common layer) includes `~/.gitconfig.os`, copied from `os/linux/gitconfig`.
* `~/.bashrc` gets one managed block (`# >>> dev-setup >>>` ... `# <<< dev-setup <<<`) that is
  replaced on every run. It sets PATH for the toolchains, enables eternal bash history
  (`~/.bash_eternal_history`), and sources `common/shell/aliases.sh` from this repo.
* Caps Lock is remapped to Escape (`gsettings ... xkb-options "['caps:escape']"`).

## Codex
On Ubuntu 24.04 (`kernel.apparmor_restrict_unprivileged_userns=1`) Codex's bubblewrap sandbox
cannot start, so `install.sh` prepends `sandbox_mode = "danger-full-access"` to
`~/.codex/config.toml` (only if no `sandbox_mode` is set). The proper fix, an AppArmor profile
that lets `bwrap` create user namespaces, is not applied.

## VIM Setup
[dotvim](https://github.com/benjaminaltieri/dotvim) is cloned to `~/.vim`, `~/.vimrc` is
symlinked to `~/.vim/vimrc`, and Vundle plugins are installed headless.

## Git Aliases
* `pn` - push the current branch with the -u option to set up tracking (stands for 'push new')
* `au` - add previously tracked files to index (add -u)
* `bdel` - delete branch locally and remotely (as long as they share the same name)
* `hub-clone owner/repo` - clone into `~/github.com/owner/repo` (via `gh`)

`https://github.com/` URLs are rewritten to SSH (`url.git@github.com:.insteadOf`).

## Shell Aliases
See `common/shell/aliases.sh` (shared with macOS); includes `ktl`/`kctl` for `kubectl`.
