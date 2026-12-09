#!/usr/bin/env bash
# Claude Code context: global instructions + this machine's local machine-context skill.
# Called by ../setup.sh; safe to run on its own. Idempotent.
set -euo pipefail
CDIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
REPO="$(dirname "$CDIR")"
SKILLS="$HOME/.claude/skills"
MC="$SKILLS/machine-context"

# --- ~/.claude/CLAUDE.md: copied from the repo (back up a locally edited one first) ---------
install -d "$HOME/.claude"
if [ -f "$HOME/.claude/CLAUDE.md" ] && ! cmp -s "$CDIR/CLAUDE.md" "$HOME/.claude/CLAUDE.md"; then
    cp -a "$HOME/.claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md.bak-$(date +%Y%m%d-%H%M%S)"
fi
install -m 0644 "$CDIR/CLAUDE.md" "$HOME/.claude/CLAUDE.md"

# --- machine-context skill: created once, then owned by this machine (never overwritten) ----
if [ ! -f "$MC/SKILL.md" ]; then
    install -d "$MC"
    product="$(cat /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null | paste -sd' ' || true)"
    cpu="$(lscpu | sed -n 's/^Model name: *//p' | head -1)"
    ram="$(free -g | awk '/^Mem:/{print $2+1}') GB RAM"
    disk="$(lsblk -dno NAME,SIZE,TYPE | awk '$3=="disk" && $1!~/^zram/{print $2; exit}') disk"
    os="$(. /etc/os-release && echo "$PRETTY_NAME"), kernel $(uname -r)"
    # uv-managed interpreters only (skip /usr/bin); "+freethreaded" builds are shown as e.g. 3.14.10t
    pys="$(uv python list --only-installed 2>/dev/null | awk '$2 !~ "^/usr/" {print $1}' \
        | sed -n -e 's/^cpython-\([0-9.]*\)+freethreaded-.*/\1t/p' -e 's/^cpython-\([0-9.]*\)-.*/\1/p' \
        | sort -uV | paste -sd' ' || true)"
    syspy="$(/usr/bin/python3 --version 2>/dev/null | awk '{print $2}')"
    branch="$(git -C "$REPO" rev-parse --abbrev-ref HEAD)"
    sed -e "s|{{HOSTNAME}}|$(hostname)|g" -e "s|{{DATE}}|$(date +%F)|g" \
        -e "s|{{HARDWARE}}|${product:-unknown}; ${cpu}; ${ram}; ${disk}|" \
        -e "s|{{OS}}|${os}|" -e "s|{{BRANCH}}|${branch}|" \
        -e "s|{{PYTHONS}}|${pys:-none yet}|" -e "s|{{SYSPY}}|${syspy:-n/a}|" \
        "$CDIR/machine-context/SKILL.md.template" > "$MC/SKILL.md"
    echo "Created $MC/SKILL.md - review it and fill in the role."
fi

# --- keep it out of the shared claude-skills repo, if ~/.claude/skills is one --------------
if [ -d "$SKILLS/.git" ] && ! grep -qx 'machine-context/' "$SKILLS/.git/info/exclude" 2>/dev/null; then
    echo 'machine-context/' >> "$SKILLS/.git/info/exclude"
fi
