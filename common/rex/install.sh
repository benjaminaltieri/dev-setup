#!/usr/bin/env bash
# Install the Rex agent harness from this repo. Safe to run again.
#
#   common/rex/install.sh [--dry-run]
#
# Links (never copies), so edits in the repo take effect at once:
#   common/rex/init.lua              -> ~/.config/rex/init.lua  (codex_rex and agy_rex resume rules; loads keys.lua if present)
#   os/macos/rex/keys.lua            -> ~/.config/rex/keys.lua  (macOS only: byobu-style keys and actions)
#   common/rex/bin/*                 -> ~/.local/bin/           (codex-rex, codex-resume-report, agy-rex, agy-reply,
#                                                               agent-msg, agent-status)
#   common/agents/skills/agent-spawn -> ~/.claude/skills/ and ~/.agents/skills/ (Claude Code; Codex and agy)
# Registers codex-resume-report as a Codex SessionStart hook by its ~/.local/bin link,
# so the hook survives repo restructures. Codex remembers approvals by position, so an
# older entry for the script (a repo path) is rewritten in place, never appended beside;
# a new entry goes after any hook already there, runs `rex skill setup`
# (Rex's own skill and hooks for each agent), and checks the config.
#
# Rex itself (the Mac app and its server) is installed by hand:
# https://www.superlogical.com/rex/docs/installation
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMMON="$(dirname "$DIR")"
REPO="$(dirname "$COMMON")"
OS="${DEV_SETUP_OS:-$(case "$(uname -s)" in Darwin) echo macos ;; *) echo linux ;; esac)}"
DRY=0; [[ "${1:-}" == "--dry-run" ]] && DRY=1
run() { if (( DRY )); then echo "  would: $*"; else "$@"; fi; }

link() {   # link SRC DEST: replace a link, back up a real file once
  local src=$1 dest=$2
  if [[ -L "$dest" && "$(readlink "$dest")" == "$src" ]]; then echo "  ok      $dest"; return; fi
  if [[ -e "$dest" && ! -L "$dest" ]]; then
    run mv "$dest" "$dest.bak-$(date +%Y%m%d%H%M%S)"; (( DRY )) || echo "  backup  $dest"
  fi
  run mkdir -p "$(dirname "$dest")"
  run ln -sfn "$src" "$dest"; (( DRY )) || echo "  linked  $dest -> $src"
}

echo "Rex harness:"
link "$DIR/init.lua" "$HOME/.config/rex/init.lua"
if [[ -f "$REPO/os/$OS/rex/keys.lua" ]]; then
  link "$REPO/os/$OS/rex/keys.lua" "$HOME/.config/rex/keys.lua"
fi
for f in "$DIR"/bin/*; do
  run chmod +x "$f"
  link "$f" "$HOME/.local/bin/$(basename "$f")"
done
for root in "$HOME/.claude/skills" "$HOME/.agents/skills"; do
  link "$COMMON/agents/skills/agent-spawn" "$root/agent-spawn"
done

# Codex SessionStart hook that lets codex-rex learn a new session's thread id.
hooks="$HOME/.codex/hooks.json"
hook_cmd="$HOME/.local/bin/codex-resume-report"   # the stable link made above
# An older entry for this script under another path (e.g. <repo>/rex/bin/..., before the
# layered layout): rewrite it in place, keeping its position and so its slot.
stale='[.hooks.SessionStart[]?.hooks[]?.command | select(endswith("/codex-resume-report") and . != $c)] | length > 0'
if command -v codex >/dev/null 2>&1 || [[ -d "$HOME/.codex" ]]; then
  if ! command -v jq >/dev/null 2>&1; then
    echo "  skip    Codex hook: jq not found"
  elif [[ -f "$hooks" ]] && jq -e --arg c "$hook_cmd" \
      '[.hooks.SessionStart[]?.hooks[]?.command] | index($c)' "$hooks" >/dev/null; then
    echo "  ok      Codex hook in $hooks"
    if jq -e --arg c "$hook_cmd" "$stale" "$hooks" >/dev/null; then
      if (( DRY )); then echo "  would: remove a duplicate older codex-resume-report entry from $hooks"
      else
        cp "$hooks" "$hooks.bak-$(date +%Y%m%d%H%M%S)"; tmp=$(mktemp)
        jq --arg c "$hook_cmd" '.hooks.SessionStart |= map(select(any(.hooks[]?; .command | endswith("/codex-resume-report") and . != $c) | not))' \
          "$hooks" > "$tmp" && mv "$tmp" "$hooks"
        echo "  removed duplicate older codex-resume-report entry from $hooks"
      fi
    fi
  elif [[ -f "$hooks" ]] && jq -e --arg c "$hook_cmd" "$stale" "$hooks" >/dev/null; then
    if (( DRY )); then
      echo "  would: repoint the existing codex-resume-report hook in $hooks to $hook_cmd (same position)"
    else
      cp "$hooks" "$hooks.bak-$(date +%Y%m%d%H%M%S)"; tmp=$(mktemp)
      jq --arg c "$hook_cmd" '(.hooks.SessionStart[]?.hooks[]? | select(.command | endswith("/codex-resume-report"))).command = $c' \
        "$hooks" > "$tmp" && mv "$tmp" "$hooks"
      echo "  updated Codex hook in $hooks (repointed in place)"
      echo "          -> approve it once in Codex (the 'Hooks need review' prompt, or /hooks)"
    fi
  else
    if (( DRY )); then
      echo "  would: add $hook_cmd to SessionStart in $hooks"
    else
      mkdir -p "$(dirname "$hooks")"
      [[ -f "$hooks" ]] && cp "$hooks" "$hooks.bak-$(date +%Y%m%d%H%M%S)" || echo '{}' > "$hooks"
      tmp=$(mktemp)
      jq --arg c "$hook_cmd" '.hooks.SessionStart = ((.hooks.SessionStart // []) +
          [{"hooks":[{"type":"command","command":$c,"timeout":5}]}])' "$hooks" > "$tmp" && mv "$tmp" "$hooks"
      echo "  added   Codex hook in $hooks"
      echo "          -> approve it once in Codex (the 'Hooks need review' prompt, or /hooks)"
    fi
  fi
fi

# Rex's CLI: on PATH on Linux and inside Rex terminals; elsewhere use the Mac app's copy.
REX=$(command -v rex 2>/dev/null || true)
[[ -n "$REX" ]] || REX="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
if [[ -x "$REX" ]]; then
  if (( DRY )); then echo "  would: $REX skill setup"
  else "$REX" skill setup >/dev/null && echo "  ok      rex skill setup (Rex's skill and agent hooks)"; fi
  if (( ! DRY )); then
    if REX_CONFIG="$HOME/.config/rex/init.lua" "$REX" config check >/dev/null; then
      echo "  ok      rex config check"
      "$REX" config reload >/dev/null 2>&1 && echo "  ok      rex config reload" \
        || echo "  note    reload Rex's config yourself (F5 or Reload Config) once Rex is running"
    else
      echo "  ERROR   rex config check failed:"; REX_CONFIG="$HOME/.config/rex/init.lua" "$REX" config check || true
    fi
  fi
else
  echo "  skip    Rex not installed: install the app, then run this again"
fi
echo "  note    the 'codex' and 'agy' aliases to codex-rex and agy-rex live in common/shell/aliases.sh"
