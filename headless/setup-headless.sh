#!/usr/bin/env bash
# Headless add-on for the linux branch: run after ../setup.sh on a laptop that will live
# lid-closed in a closet as an always-on agent box (reached over SSH / Rex).
# Idempotent: safe to re-run. Undo steps are in the readme ("Headless box").
set -euo pipefail
HDIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
WIFI_DEV="$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="wifi"{print $1; exit}')"

install_conf() { # repo-relative path under headless/etc -> /etc
    sudo install -D -m 0644 "$HDIR/etc/$1" "/etc/$1"
}

# --- packages ----------------------------------------------------------------
sudo apt-get install -y openssh-server iw

# --- SSH: key-only, but only once a key is authorized (avoid locking yourself out)
if [ -s "$HOME/.ssh/authorized_keys" ]; then
    install_conf ssh/sshd_config.d/10-key-only.conf
    sudo mkdir -p /run/sshd && sudo sshd -t
    # socket-activated: new connections read the config; reload a running daemon (keeps sessions)
    sudo systemctl try-reload-or-restart ssh.service
else
    echo "!! ~/.ssh/authorized_keys is empty: skipping key-only SSH (add the Mac's key, re-run)"
fi

# --- user services (rex.service etc.) run from boot with nobody logged in ----
sudo loginctl enable-linger "$USER"

# --- Wi-Fi power saving off ----------------------------------------------------
# zz- prefix: NM reads conf.d by name, and default-wifi-powersave-on.conf beats a 99- file.
install_conf NetworkManager/conf.d/zz-wifi-powersave-off.conf
sudo nmcli general reload conf
[ -n "$WIFI_DEV" ] && sudo iw dev "$WIFI_DEV" set power_save off || true

# --- lid closed = keep running -------------------------------------------------
install_conf systemd/logind.conf.d/10-lid-ignore.conf
sudo systemctl kill -s HUP systemd-logind
gsettings set org.gnome.settings-daemon.plugins.power lid-close-ac-action 'nothing' 2>/dev/null || true

# --- GDM greeter must not idle-suspend on AC (if the desktop is started by hand)
sudo sed -i "s/^# *sleep-inactive-ac-type=.*/sleep-inactive-ac-type='nothing'/" /etc/gdm3/greeter.dconf-defaults

# --- boot to text mode; console blanks after 60 s; large font for 4K panels ---
sudo systemctl set-default multi-user.target
if ! grep -q 'consoleblank=' /etc/default/grub; then
    sudo sed -i -E '/^GRUB_CMDLINE_LINUX_DEFAULT=/s/"$/ consoleblank=60"/' /etc/default/grub
    sudo update-grub
fi
sudo sed -i -e 's/^FONTFACE=.*/FONTFACE="TerminusBold"/' -e 's/^FONTSIZE=.*/FONTSIZE="16x32"/' \
    /etc/default/console-setup
sudo setupcon --save-only

# --- headless browser logins for agents ----------------------------------------
install -d -m 700 "$HOME/.browser-profiles" "$HOME/.browser-profiles/agent" "$HOME/.browser-profiles/screenshots"
install -m 0644 "$HDIR/browser/export_state.py" "$HDIR/browser/close_browser.py" "$HOME/.browser-profiles/"
install -D -m 0755 "$HDIR/bin/agent-browser-login" "$HDIR/bin/agent-browser-export" -t "$HOME/.local/bin/"
[ -f "$HOME/.browser-profiles/agent-state.json" ] || \
    (umask 077; echo '{"cookies":[],"origins":[]}' > "$HOME/.browser-profiles/agent-state.json")
if command -v claude >/dev/null 2>&1; then
    claude mcp remove playwright -s user >/dev/null 2>&1 || true
    (cd "$HOME" && claude mcp remove playwright -s local >/dev/null 2>&1) || true
    claude mcp add playwright -s user -- npx @playwright/mcp@latest --headless --isolated --browser chrome \
        --storage-state "$HOME/.browser-profiles/agent-state.json" \
        --output-dir "$HOME/.browser-profiles/screenshots"
fi

# --- machine-context skill: managed headless section (replaced on every run) ---
MC="$HOME/.claude/skills/machine-context/SKILL.md"
[ -f "$MC" ] || "$HDIR/../claude/setup-claude.sh"
python3 - "$MC" "$HDIR/machine-context-headless.md" "$USER" "$(hostname)" <<'PY'
import sys, re
mc, src, user, host = sys.argv[1:]
body = open(src).read().replace("{{USER}}", user).replace("{{HOSTNAME}}", host).strip()
begin, end = "<!-- >>> dev-setup headless >>> -->", "<!-- <<< dev-setup headless <<< -->"
block = f"{begin}\n<!-- Managed by dev-setup headless/setup-headless.sh; edits inside are overwritten. -->\n{body}\n{end}"
s = open(mc).read()
s = re.sub(re.escape(begin) + ".*?" + re.escape(end), lambda m: block, s, flags=re.S) if begin in s \
    else s.rstrip() + "\n\n" + block + "\n"
s = s.replace("- **Role:** workstation (edit if this machine has a special role)", "- **Role:** headless agent box (see Headless operation)")
open(mc, "w").write(s)
PY

echo "Headless setup done. Reboot to land in text mode (desktop on demand: sudo systemctl start gdm)."
