# Headless role (`roles/headless/`)
For a laptop that runs lid-closed in a closet as an always-on agent box, reached from the Mac
over SSH (Rex). Run `./setup.sh --role headless` (OS and common layers first, then this role), then reboot.
Re-running is safe: services are only reloaded when their config file changed.

| What | How | Undo |
|------|-----|------|
| SSH server, key-only (installed only once `~/.ssh/authorized_keys` has a key) | `/etc/ssh/sshd_config.d/10-key-only.conf` | delete the file |
| User services (e.g. `rex.service`) run from boot with nobody logged in | `loginctl enable-linger` | `loginctl disable-linger` |
| Wi-Fi power saving off | `/etc/NetworkManager/conf.d/zz-wifi-powersave-off.conf` (zz-: NM reads files by name and `default-wifi-powersave-on.conf` beats a 99- name) | delete the file |
| Closing the lid does nothing | `/etc/systemd/logind.conf.d/10-lid-ignore.conf`, GNOME `lid-close-ac-action 'nothing'` | delete the file, set it back to `'suspend'` |
| The GDM login screen doesn't suspend after 20 min on AC | `/etc/gdm3/greeter.dconf-defaults` `sleep-inactive-ac-type='nothing'` | comment the line out again |
| Boot to text mode (frees ~0.6 GB RAM) | `systemctl set-default multi-user.target` | `... graphical.target` |
| The console screen turns off after 60 s idle | kernel arg `consoleblank=60` in `/etc/default/grub` | remove it, then run `update-grub` |
| GPU access for headless Chrome without a console login | `usermod -aG render $USER` (logind only grants `/dev/dri` ACLs to a local seat session) | `gpasswd -d $USER render` |
| Readable console font on 4K | `/etc/default/console-setup` TerminusBold 16x32 | `FONTFACE="Fixed"`, `FONTSIZE="8x16"` |

The desktop on demand: `sudo systemctl start gdm` (stop it with `sudo systemctl stop gdm`).
Suspend targets are deliberately not masked: `rtcwake` suspend tests still need them.
The Wi-Fi connection has to be saved system-wide with its password (NetworkManager's
default), or it won't come up at boot without a login.

## Browser logins for agents
The Playwright MCP runs `--headless --isolated --config ~/.browser-profiles/playwright-mcp.json` (GPU
rendering: ANGLE over Vulkan on the Intel GPU instead of CPU SwiftShader) with `--storage-state ~/.browser-profiles/agent-state.json`,
so every agent session gets its own fresh headless Chrome that is already logged in.
Normally the agent drives this (see the "Browser logins" section in the machine-context skill) and
just tells you the two Mac-side steps. By hand, to log in to a site (or after a login expires):
1. XPS: `agent-browser-login open <url>` starts headless Chrome in the background if needed (DevTools on
   localhost:9222, profile `~/.browser-profiles/agent`) and prints a link to that tab's live view.
   `status` lists every tab with its link.
2. Mac, in a **local** terminal: `ssh -N -L 9222:localhost:9222 ben@<host>.local`
3. Mac Chrome: open the printed link and log in on the live page. Avoid `chrome://inspect`: its
   "Open" box can't open tabs (it sends GET, and Chrome now requires PUT), and it lists extra tabs.
4. XPS: `agent-browser-export` **while the browser is still running** (session-only cookies die with it),
   then `agent-browser-login stop` (a clean close, so the profile stays logged in).
5. Restart Claude sessions, or `browser_close` the Playwright browser so it reloads the state.
   `agent-browser-login reset` logs everything out (deletes the profile, empties the state).

`agent-state.json` works like a password file (mode 0600, never commit it). Every agent with
browser tools is logged in as whoever logged in here, so prefer a separate account for agents.

## Claude Code
The role adds `claude/CLAUDE.d/60-headless.md` to the generated `~/.claude/CLAUDE.md`, and a managed
"Headless operation" + "Browser logins" block (from `machine-context.md`, replaced on every run) to
the machine's `machine-context` skill. It also registers the headless Playwright MCP above, which is
why the Linux settings overlay keeps the `playwright` plugin off.
