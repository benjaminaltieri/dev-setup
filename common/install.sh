#!/usr/bin/env bash
# Common layer: what every machine gets, whatever its OS. Run by ../setup.sh after
# the OS layer; safe to run on its own and to re-run.
#
#   common/install.sh [--dry-run]
#
# Reads DEV_SETUP_OS (macos|linux; detected if unset) and DEV_SETUP_ROLES
# (space-separated, e.g. "headless") to pick the OS and role pieces it merges in.
#
#   agent CLIs      claude, codex and agy (native installers) when missing
#   git             ~/.gitconfig (common) + ~/.gitconfig.os (os/<os>/gitconfig) + ~/.gitignore_global
#   cld launchers   common/bin/cld linked into ~/.local/bin as cld, cldp, clds, ... and agys, agyp
#                   common/bin/agy-acp linked beside them
#   CLAUDE.md       ~/.claude/CLAUDE.md joined from CLAUDE.d fragments: common, then OS, then roles
#   settings.json   common/claude/settings.json + os/<os>/claude/settings.json (+ the OS variant's) merged INTO the live
#                   file: repo keys win, keys only in the live file stay, lists are unioned
#   commands        common and os/<os> claude/commands/*.md -> ~/.claude/commands/
#   machine-context ~/.claude/skills/machine-context/SKILL.md, created once, then the machine's own
#   plugins         the dev-setup marketplace (this repo) + every plugin enabled in the merged settings
#   Rex harness     common/rex/install.sh
#
# --dry-run prints what would change (with diffs) and changes nothing.
set -euo pipefail
COMMON="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$COMMON")"
OS="${DEV_SETUP_OS:-$(case "$(uname -s)" in Darwin) echo macos ;; *) echo linux ;; esac)}"
ROLES="${DEV_SETUP_ROLES:-}"
# A variant is a sub-layer of the OS (os/<os>/<variant>/), e.g. macos/homebrew or
# macos/macports. The OS layer may ship a detect-variant script that picks one.
VARIANT="${DEV_SETUP_VARIANT:-}"
[[ -z "$VARIANT" && -x "$REPO/os/$OS/detect-variant" ]] && VARIANT="$("$REPO/os/$OS/detect-variant")"
export DEV_SETUP_OS="$OS" DEV_SETUP_ROLES="$ROLES" DEV_SETUP_VARIANT="$VARIANT"
DRY=0; [[ "${1:-}" == "--dry-run" ]] && DRY=1
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
CLAUDE_DIR="$HOME/.claude"
BIN="$HOME/.local/bin"

have() { command -v "$1" >/dev/null 2>&1; }
note() { printf '  %-8s %s\n' "$1" "$2"; }
stamp() { date +%Y%m%d-%H%M%S; }

# put SRC DEST [nobackup]: install a file if it differs; back up a differing file first.
put() {
  local src=$1 dest=$2 nobak=${3:-}
  if [[ -f "$dest" ]] && cmp -s "$src" "$dest"; then note ok "$dest"; return; fi
  if (( DRY )); then
    note would "write $dest"
    if [[ -f "$dest" ]]; then diff -u "$dest" "$src" | sed -n '3,$p' | sed 's/^/           /' | head -60 || true; fi
    return
  fi
  mkdir -p "$(dirname "$dest")"
  if [[ -f "$dest" && -z "$nobak" ]]; then cp -a "$dest" "$dest.bak-$(stamp)"; note backup "$dest.bak-*"; fi
  cp "$src" "$dest"; note wrote "$dest"
}

# link SRC DEST: symlink, replacing a link; a real file is backed up first.
link() {
  local src=$1 dest=$2
  if [[ -L "$dest" && "$(readlink "$dest")" == "$src" ]]; then note ok "$dest"; return; fi
  if (( DRY )); then note would "link $dest -> $src"; return; fi
  mkdir -p "$(dirname "$dest")"
  if [[ -e "$dest" && ! -L "$dest" ]]; then mv "$dest" "$dest.bak-$(stamp)"; note backup "$dest"; fi
  ln -sfn "$src" "$dest"; note linked "$dest -> $src"
}

layers() {  # the layer directories in merge order: common, os, os variant, roles
  echo "$COMMON"
  echo "$REPO/os/$OS"
  [[ -n "$VARIANT" && -d "$REPO/os/$OS/$VARIANT" ]] && echo "$REPO/os/$OS/$VARIANT"
  local r; for r in $ROLES; do echo "$REPO/roles/$r"; done
}

echo "Common layer (os=$OS${VARIANT:+/$VARIANT} roles=${ROLES:-none})$( (( DRY )) && echo ', dry run')"

# --- agent CLIs ---------------------------------------------------------------
echo "Agent CLIs:"
if have claude || [[ -x "$BIN/claude" ]]; then note ok claude
elif (( DRY )); then note would "install Claude Code (native installer)"
else curl -fsSL https://claude.ai/install.sh | bash; fi
# Codex standalone installer: releases under ~/.codex/packages/standalone, linked as
# ~/.local/bin/codex; it updates itself. Non-interactive skips "Start Codex now?".
if have codex || [[ -x "$BIN/codex" ]]; then note ok codex
elif (( DRY )); then note would "install Codex CLI (standalone installer)"
else curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=true sh; fi
# Antigravity CLI: the installer asks nothing, puts agy in ~/.local/bin and runs `agy install`,
# which appends that directory to PATH in ~/.bashrc and ~/.profile (harmless beside the managed
# block). agy updates itself. Signing in is by hand: run `agy` once.
if have agy || [[ -x "$BIN/agy" ]]; then note ok agy
elif (( DRY )); then note would "install Antigravity CLI (agy installer)"
else curl -fsSL https://antigravity.google/cli/install.sh | bash; note todo "run 'agy' once to sign in"; fi
export PATH="$BIN:$PATH"

# --- git ------------------------------------------------------------------------
# ~/.gitconfig is replaced on every run (no backup: the only local lines are the gh
# credential helper, which `gh auth setup-git` adds back right after).
echo "Git:"
put "$COMMON/git/gitconfig" "$HOME/.gitconfig" nobackup
put "$REPO/os/$OS/gitconfig" "$HOME/.gitconfig.os"
put "$COMMON/git/gitignore_global" "$HOME/.gitignore_global"
if (( ! DRY )) && have gh; then
  if gh auth status >/dev/null 2>&1; then gh auth setup-git && note ok "gh auth setup-git"
  else note todo "run 'gh auth login', then re-run setup (or 'gh auth setup-git')"; fi
fi

# --- cld launchers --------------------------------------------------------------
echo "cld launchers:"
for n in cld cldcon cldres cldfork clds cldp cldn cldo cldf agys agyp; do link "$COMMON/bin/cld" "$BIN/$n"; done
link "$COMMON/bin/agy-acp" "$BIN/agy-acp"   # one agy turn over ACP (a uv script)

# --- ~/.claude/CLAUDE.md, joined from fragments ---------------------------------
echo "Claude Code:"
frags=()
while IFS= read -r dir; do
  for f in "$dir"/claude/CLAUDE.d/*.md; do [[ -f "$f" ]] && frags+=("$f"); done
done < <(layers)
{
  echo "# Global instructions (all machines, all projects)"
  echo
  echo "Generated by dev-setup (\`$REPO\`) for os \`$OS\`${ROLES:+, roles \`$ROLES\`}, from:"
  for f in "${frags[@]}"; do echo "\`${f#$REPO/}\`"; done | paste -sd' ' - | sed 's/^/  /'
  echo
  echo "Edit those fragments in the repo and re-run \`setup.sh\`; edits made here are overwritten."
  for f in "${frags[@]}"; do echo; cat "$f"; done
} > "$TMP/CLAUDE.md"
put "$TMP/CLAUDE.md" "$CLAUDE_DIR/CLAUDE.md"

# --- settings.json: merge repo settings into the live file ----------------------
if have jq; then
  live="$CLAUDE_DIR/settings.json"; [[ -f "$live" ]] || { mkdir -p "$TMP/e"; echo '{}' > "$TMP/e/s.json"; live="$TMP/e/s.json"; }
  echo '{}' > "$TMP/empty.json"   # stands in for a missing overlay, so positions stay fixed
  overlay="$REPO/os/$OS/claude/settings.json"; [[ -f "$overlay" ]] || overlay="$TMP/empty.json"
  # The OS variant's settings (os/<os>/<variant>/claude/settings.json) apply last, so a
  # variant can switch off a plugin the shared layers enable ("name": false).
  voverlay="$REPO/os/$OS/$VARIANT/claude/settings.json"; [[ -n "$VARIANT" && -f "$voverlay" ]] || voverlay="$TMP/empty.json"
  # m(a;b): objects merge key by key, lists are unioned (a's order first), anything else: b wins.
  jq -s '
    def m($a; $b):
      if ($a|type) == "object" and ($b|type) == "object" then
        reduce ($b|keys_unsorted[]) as $k ($a; .[$k] = (if ($a|has($k)) then m($a[$k]; $b[$k]) else $b[$k] end))
      elif ($a|type) == "array" and ($b|type) == "array" then $a + [$b[] as $x | select($a | index([$x]) | not) | $x]
      else $b end;
    m(m(m(.[0]; .[1]); .[2]); .[3])' "$live" "$COMMON/claude/settings.json" "$overlay" "$voverlay" > "$TMP/settings.json"
  put "$TMP/settings.json" "$CLAUDE_DIR/settings.json"
else
  note skip "settings.json merge: jq not found"
fi

# --- slash commands ---------------------------------------------------------------
while IFS= read -r dir; do
  for f in "$dir"/claude/commands/*.md; do [[ -f "$f" ]] && put "$f" "$CLAUDE_DIR/commands/$(basename "$f")"; done
done < <(layers)

# --- machine-context skill: created once, then owned by this machine ---------------
SKILLS="$CLAUDE_DIR/skills"
MC="$SKILLS/machine-context/SKILL.md"
if [[ -f "$MC" ]]; then note ok "$MC (machine-owned, not regenerated)"
elif (( DRY )); then note would "create $MC from common/claude/machine-context/SKILL.md.template"
else
  if [[ "$OS" == macos ]]; then
    product="$(sysctl -n hw.model 2>/dev/null || echo Mac)"
    cpu="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || true)"
    ram="$(( $(sysctl -n hw.memsize) / 1073741824 )) GB RAM"
    disk="$(df -h / | awk 'NR==2{print $2}') disk"
    os="macOS $(sw_vers -productVersion), $(uname -m)"
  else
    product="$(cat /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null | paste -sd' ' - || true)"
    cpu="$(lscpu | sed -n 's/^Model name: *//p' | head -1)"
    ram="$(free -g | awk '/^Mem:/{print $2+1}') GB RAM"
    disk="$(lsblk -dno NAME,SIZE,TYPE | awk '$3=="disk" && $1!~/^zram/{print $2; exit}') disk"
    os="$(. /etc/os-release && echo "$PRETTY_NAME"), kernel $(uname -r)"
  fi
  # uv-managed interpreters only (not the OS's); "+freethreaded" builds show as e.g. 3.14.10t
  pys="$(uv python list --only-installed 2>/dev/null | awk '$2 !~ "^/usr/" && $2 !~ "^/System/" {print $1}' \
      | sed -n -e 's/^cpython-\([0-9.]*\)+freethreaded-.*/\1t/p' -e 's/^cpython-\([0-9.]*\)-.*/\1/p' \
      | sort -uV | paste -sd' ' - || true)"
  syspy="$(/usr/bin/python3 --version 2>/dev/null | awk '{print $2}')"
  mkdir -p "$(dirname "$MC")"
  sed -e "s|{{HOSTNAME}}|$(hostname -s)|g" -e "s|{{DATE}}|$(date +%F)|g" \
      -e "s|{{HARDWARE}}|${product:-unknown}; ${cpu}; ${ram}; ${disk}|" \
      -e "s|{{OS}}|${os}|" -e "s|{{REPO}}|${REPO/#$HOME/~}|" \
      -e "s|{{OSLAYER}}|${OS}${VARIANT:+ (${VARIANT})}|" -e "s|{{ROLES}}|${ROLES:-none}|" \
      -e "s|{{PYTHONS}}|${pys:-none yet}|" -e "s|{{SYSPY}}|${syspy:-n/a}|" \
      "$COMMON/claude/machine-context/SKILL.md.template" > "$MC"
  note created "$MC: review it and fill in the role"
fi
# Keep machine-local skills out of the shared claude-skills repo, if ~/.claude/skills is one.
if [[ -d "$SKILLS/.git" ]] && (( ! DRY )); then
  for p in machine-context/ agent-spawn; do
    grep -qx "$p" "$SKILLS/.git/info/exclude" 2>/dev/null || echo "$p" >> "$SKILLS/.git/info/exclude"
  done
fi

# --- plugins ------------------------------------------------------------------------
# This repo is a plugin marketplace (.claude-plugin/marketplace.json), read in place, so
# edits to a mod take effect with /reload-plugins. Enabling a plugin in settings does not
# install it, so install every plugin the merged settings enable.
echo "Claude Code plugins:"
if have claude && have jq; then
  wanted="$(jq -r '.enabledPlugins // {} | to_entries[] | select(.value == true) | .key' "$TMP/settings.json")"
  installed="$(claude plugin list --json 2>/dev/null | jq -r '.[] | select(.scope == "user") | .id' || true)"
  markets="$(claude plugin marketplace list 2>/dev/null || true)"
  if ! grep -q "anthropics/skills" <<<"$markets"; then
    if (( DRY )); then note would "add marketplace anthropics/skills"; else claude plugin marketplace add anthropics/skills >/dev/null && note added "marketplace anthropics/skills"; fi
  fi
  if ! grep -qF "$REPO" <<<"$markets"; then
    if (( DRY )); then note would "add marketplace dev-setup ($REPO)"; else claude plugin marketplace add "$REPO" >/dev/null && note added "marketplace dev-setup ($REPO)"; fi
  fi
  for p in $wanted; do
    if grep -qx "$p" <<<"$installed"; then note ok "$p"
    elif (( DRY )); then note would "install $p"
    else claude plugin install "$p" --scope user >/dev/null && note installed "$p" || note FAILED "$p: install by hand"; fi
  done
else
  note skip "claude or jq not found"
fi

# --- Rex agent harness ------------------------------------------------------------
"$COMMON/rex/install.sh" $( (( DRY )) && echo --dry-run )
