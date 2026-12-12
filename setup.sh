#!/usr/bin/env bash
# dev-setup entry point. Picks the OS layer and runs it.
#
#   ./setup.sh [--os macos|linux] [--role headless] [--dry-run]
#
# Layout:
#   common/       everything every machine gets (git, shell aliases, Claude Code, Rex harness)
#   os/<os>/      the OS layer: package manager, rc file, OS-specific config; its install.sh
#                 also installs the common layer
#   roles/<role>/ optional extras for a machine's role (e.g. headless)
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

os=""; roles=(); pass=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --os)      os="$2"; shift 2 ;;
    --role)    roles+=("$2"); shift 2 ;;
    --dry-run) pass+=("$1"); shift ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "setup.sh: unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "$os" ]]; then
  case "$(uname -s)" in
    Darwin) os=macos ;;
    Linux)  os=linux ;;
    *) echo "setup.sh: unsupported OS $(uname -s); pass --os" >&2; exit 2 ;;
  esac
fi
[[ -x "$REPO/os/$os/install.sh" ]] || { echo "setup.sh: no OS layer at os/$os/install.sh" >&2; exit 2; }

echo "dev-setup: os=$os roles=${roles[*]:-none}"
"$REPO/os/$os/install.sh" "${pass[@]}"
for r in "${roles[@]}"; do
  [[ -x "$REPO/roles/$r/setup.sh" ]] || { echo "setup.sh: no role at roles/$r/setup.sh" >&2; exit 2; }
  "$REPO/roles/$r/setup.sh" "${pass[@]}"
done
