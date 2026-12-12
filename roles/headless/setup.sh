#!/usr/bin/env bash
# Headless role (Linux): a laptop that lives lid-closed in a closet as an always-on agent
# box, reached over SSH / Rex. Run by ../../setup.sh --role headless after the OS and common
# layers. Idempotent: safe to re-run; services are only reloaded when their config changed,
# so a re-run does not disturb SSH or networking. Undo steps are in README.md.
set -euo pipefail
[[ "${1:-}" == "--dry-run" ]] && { echo "roles/headless/setup.sh: --dry-run is not supported; skipping" >&2; exit 0; }
HDIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
WIFI_DEV="$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="wifi"{print $1; exit}')"

install_conf() { # path under roles/headless/etc -> /etc; succeeds only if the file changed
    if cmp -s "$HDIR/etc/$1" "/etc/$1"; then echo "  ok      /etc/$1"; return 1; fi
    sudo install -D -m 0644 "$HDIR/etc/$1" "/etc/$1"; echo "  wrote   /etc/$1"
}

# --- packages ----------------------------------------------------------------
sudo apt-get install -y openssh-server iw

# --- SSH: key-only, but only once a key is authorized (avoid locking yourself out)
if [ -s "$HOME/.ssh/authorized_keys" ]; then
    if install_conf ssh/sshd_config.d/10-key-only.conf; then
        sudo mkdir -p /run/sshd && sudo sshd -t
        # socket-activated: new connections read the config; reload a running daemon (keeps sessions)
        sudo systemctl try-reload-or-restart ssh.service
    fi
else
    echo "!! ~/.ssh/authorized_keys is empty: skipping key-only SSH (add the Mac's key, re-run)"
fi

# --- user services (rex.service etc.) run from boot with nobody logged in ----
sudo loginctl enable-linger "$USER"

# --- Wi-Fi power saving off ----------------------------------------------------
# zz- prefix: NM reads conf.d by name, and default-wifi-powersave-on.conf beats a 99- file.
install_conf NetworkManager/conf.d/zz-wifi-powersave-off.conf && sudo nmcli general reload conf
[ -n "$WIFI_DEV" ] && sudo iw dev "$WIFI_DEV" set power_save off || true

# --- lid closed = keep running -------------------------------------------------
install_conf systemd/logind.conf.d/10-lid-ignore.conf && sudo systemctl kill -s HUP systemd-logind
gsettings set org.gnome.settings-daemon.plugins.power lid-close-ac-action 'nothing' 2>/dev/null || true

# --- GDM greeter must not idle-suspend on AC (if the desktop is started by hand)
sudo sed -i "s/^# *sleep-inactive-ac-type=.*/sleep-inactive-ac-type='nothing'/" /etc/gdm3/greeter.dconf-defaults

# --- boot to text mode; console blanks after 60 s; large font for 4K panels ---
[ "$(systemctl get-default)" = multi-user.target ] || sudo systemctl set-default multi-user.target
if ! grep -q 'consoleblank=' /etc/default/grub; then
    sudo sed -i -E '/^GRUB_CMDLINE_LINUX_DEFAULT=/s/"$/ consoleblank=60"/' /etc/default/grub
    sudo update-grub
fi
if ! grep -q '^FONTFACE="TerminusBold"' /etc/default/console-setup || ! grep -q '^FONTSIZE="16x32"' /etc/default/console-setup; then
    sudo sed -i -e 's/^FONTFACE=.*/FONTFACE="TerminusBold"/' -e 's/^FONTSIZE=.*/FONTSIZE="16x32"/' \
        /etc/default/console-setup
    sudo setupcon --save-only
fi

# --- GPU: render node access without a console login -----------------------------
# logind only grants /dev/dri access (an ACL) to a local seat session; a headless box usually
# has none, so headless Chrome would fall back to SwiftShader. Takes effect at next login/reboot.
id -nG "$USER" | tr ' ' '\n' | grep -qx render || sudo usermod -aG render "$USER"

# --- headless browser logins for agents ----------------------------------------
install -d -m 700 "$HOME/.browser-profiles" "$HOME/.browser-profiles/agent" "$HOME/.browser-profiles/screenshots"
install -m 0644 "$HDIR/browser/export_state.py" "$HDIR/browser/close_browser.py" \
    "$HDIR/browser/playwright-mcp.json" "$HOME/.browser-profiles/"
install -D -m 0755 "$HDIR/bin/agent-browser-login" "$HDIR/bin/agent-browser-export" -t "$HOME/.local/bin/"
[ -f "$HOME/.browser-profiles/agent-state.json" ] || \
    (umask 077; echo '{"cookies":[],"origins":[]}' > "$HOME/.browser-profiles/agent-state.json")
if command -v claude >/dev/null 2>&1; then
    claude mcp remove playwright -s user >/dev/null 2>&1 || true
    (cd "$HOME" && claude mcp remove playwright -s local >/dev/null 2>&1) || true
    # --config: Chrome renders WebGL on the Intel GPU (ANGLE over Vulkan) instead of SwiftShader on
    # the CPU, so frame rates are real (~60 fps headless cap vs ~13) and animated pages stay cheap.
    claude mcp add playwright -s user -- npx @playwright/mcp@latest --headless --isolated --browser chrome \
        --config "$HOME/.browser-profiles/playwright-mcp.json" \
        --storage-state "$HOME/.browser-profiles/agent-state.json" \
        --output-dir "$HOME/.browser-profiles/screenshots"
fi

# --- machine-context skill: managed headless section (replaced on every run) ---
MC="$HOME/.claude/skills/machine-context/SKILL.md"
[ -f "$MC" ] || { echo "!! $MC missing: run the common layer first (../../setup.sh)"; exit 1; }
python3 - "$MC" "$HDIR/machine-context.md" "$USER" "$(hostname)" <<'PY'
import sys, re
mc, src, user, host = sys.argv[1:]
body = open(src).read().replace("{{USER}}", user).replace("{{HOSTNAME}}", host).strip()
begin, end = "<!-- >>> dev-setup headless >>> -->", "<!-- <<< dev-setup headless <<< -->"
block = f"{begin}\n<!-- Managed by dev-setup roles/headless/setup.sh; edits inside are overwritten. -->\n{body}\n{end}"
s = open(mc).read()
s = re.sub(re.escape(begin) + ".*?" + re.escape(end), lambda m: block, s, flags=re.S) if begin in s \
    else s.rstrip() + "\n\n" + block + "\n"
s = s.replace("- **Role:** workstation (edit if this machine has a special role)", "- **Role:** headless agent box (see Headless operation)")
orig = open(mc).read()
if s != orig:
    # Anything hand-written inside the markers is replaced: keep a copy and say so.
    import time, shutil
    bak = f"{mc}.bak-{time.strftime('%Y%m%d-%H%M%S')}"
    shutil.copy2(mc, bak)
    print(f"  backup  {bak} (the managed headless block changed; move hand edits outside the markers)")
open(mc, "w").write(s)
PY

echo "Headless setup done. Reboot to land in text mode (desktop on demand: sudo systemctl start gdm)."
