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

## Headless box (optional add-on: `headless/`)
For a laptop that runs lid-closed in a closet as an always-on agent box, reached from the Mac
over SSH (Rex). Run `./setup.sh` first, then `./headless/setup-headless.sh`, then reboot.

| What | How | Undo |
|------|-----|------|
| SSH server, key-only (installed only once `~/.ssh/authorized_keys` has a key) | `/etc/ssh/sshd_config.d/10-key-only.conf` | delete the file |
| User services (e.g. `rex.service`) run from boot with nobody logged in | `loginctl enable-linger` | `loginctl disable-linger` |
| Wi-Fi power saving off | `/etc/NetworkManager/conf.d/zz-wifi-powersave-off.conf` (zz-: NM reads files by name and `default-wifi-powersave-on.conf` beats a 99- name) | delete the file |
| Closing the lid does nothing | `/etc/systemd/logind.conf.d/10-lid-ignore.conf`, GNOME `lid-close-ac-action 'nothing'` | delete the file, set it back to `'suspend'` |
| The GDM login screen doesn't suspend after 20 min on AC | `/etc/gdm3/greeter.dconf-defaults` `sleep-inactive-ac-type='nothing'` | comment the line out again |
| Boot to text mode (frees ~0.6 GB RAM) | `systemctl set-default multi-user.target` | `... graphical.target` |
| The console screen turns off after 60 s idle | kernel arg `consoleblank=60` in `/etc/default/grub` | remove it, then run `update-grub` |
| Readable console font on 4K | `/etc/default/console-setup` TerminusBold 16x32 | `FONTFACE="Fixed"`, `FONTSIZE="8x16"` |

The desktop on demand: `sudo systemctl start gdm` (stop it with `sudo systemctl stop gdm`).
Suspend targets are deliberately not masked: `rtcwake` suspend tests still need them.
The Wi-Fi connection has to be saved system-wide with its password (NetworkManager's
default), or it won't come up at boot without a login.

### Browser logins for agents
The Playwright MCP runs `--headless --isolated` with `--storage-state ~/.browser-profiles/agent-state.json`,
so every agent session gets its own fresh headless Chrome that is already logged in.
To log in to a site (or after a login expires):
1. XPS: `agent-browser-login open <url>` (starts headless Chrome in the background if needed, DevTools on
   localhost:9222, profile `~/.browser-profiles/agent`; `status` lists tabs)
2. Mac, in a **local** terminal: `ssh -N -L 9222:localhost:9222 ben@<host>.local`
3. Mac Chrome: `chrome://inspect` -> Configure -> `localhost:9222`, then **inspect** the tab (**inspect fallback**
   if the Mac's Chrome is older) and log in. The page's own "Open" box can't open tabs: it sends GET
   and Chrome now requires PUT, so open more sites with `agent-browser-login open <url>`.
4. XPS: `agent-browser-export` **while the browser is still open** (session-only cookies die with it),
   then `agent-browser-login stop` (a clean close, so the profile stays logged in).
5. Restart Claude sessions.

`agent-state.json` works like a password file (mode 0600, never commit it). Every agent with
browser tools is logged in as whoever logged in here, so prefer a separate account for agents.
