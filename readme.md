# Ben's Linux Development Environment
Targeting Ubuntu 24.04 (Noble). Earlier revisions of this branch targeted 18.04/20.04.

## Usage
```bash
sudo apt install -y git gh && gh auth login
git clone git@github.com:benjaminaltieri/dev-setup.git ~/github.com/benjaminaltieri/dev-setup
cd ~/github.com/benjaminaltieri/dev-setup && git checkout linux
./setup.sh
```
`setup.sh` is idempotent, so re-run it after changing anything here. Log out and back in afterwards
so the `docker` group membership takes effect.

## What it installs
### apt
* `build-essential`, `cmake`, `pkg-config` - native build tools
* `byobu` - terminal mux front end for tmux/screen
* `universal-ctags` - source tagging (replaces `exuberant-ctags`)
* `gh` - GitHub CLI from cli.github.com, pinned above Ubuntu's older package (replaces the old `hub` snap)
* `git`, `vim`, `curl`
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
* `~/.gitconfig` is copied from this repo, then `gh auth setup-git` re-adds the credential helper.
* `~/.bashrc` gets one managed block (`# >>> dev-setup >>>` ... `# <<< dev-setup <<<`) that is
  replaced on every run. It sets PATH for the toolchains, enables eternal bash history
  (`~/.bash_eternal_history`), and sources `shell_aliases.sh` from this repo.
* Caps Lock is remapped to Escape (`gsettings ... xkb-options "['caps:escape']"`).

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
See `shell_aliases.sh` (shared with the macOS branches); includes `ktl`/`kctl` for `kubectl`.
