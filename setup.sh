#!/usr/bin/env bash
# dev-setup entry point: runs the OS layer, then the common layer, then any roles.
#
#   ./setup.sh [--os macos|linux] [--variant V] [--role ROLE]... [--common-only] [--dry-run]
#
#   --os           override OS detection (uname)
#   --variant      override the OS variant (macOS: homebrew or macports; see os/macos/detect-variant)
#   --role         add a role layer, e.g. --role headless (repeatable)
#   --common-only  skip the OS and role layers (re-sync Claude Code, git, Rex harness only)
#   --dry-run      show what the common layer would change; OS and role layers are skipped
#
# Layout:
#   common/        every machine: git, shell aliases, cld launchers, Claude Code config and
#                  plugins, the Rex agent harness (common/install.sh)
#   os/<os>/       the OS layer: packages, shell rc, OS-specific git/Claude bits (install.sh)
#   roles/<role>/  optional extras for a machine's role (setup.sh)
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

os=""; variant="${DEV_SETUP_VARIANT:-}"; roles=""; common_only=0; pass=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --os)          os="${2:?--os needs a value}"; shift 2 ;;
    --variant)     variant="${2:?--variant needs a value}"; shift 2 ;;
    --role)        roles="${roles:+$roles }${2:?--role needs a value}"; shift 2 ;;
    --common-only) common_only=1; shift ;;
    --dry-run)     pass+=("$1"); shift ;;
    -h|--help)     sed -n '2,16p' "$0"; exit 0 ;;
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
for r in $roles; do
  [[ -x "$REPO/roles/$r/setup.sh" ]] || { echo "setup.sh: no role at roles/$r/setup.sh" >&2; exit 2; }
done
[[ -z "$variant" && -x "$REPO/os/$os/detect-variant" ]] && variant="$("$REPO/os/$os/detect-variant")"
export DEV_SETUP_OS="$os" DEV_SETUP_VARIANT="$variant" DEV_SETUP_ROLES="$roles"

echo "dev-setup: os=$os${variant:+/$variant} roles=${roles:-none}${pass[*]:+ (${pass[*]})}"
(( common_only )) || "$REPO/os/$os/install.sh" ${pass[@]+"${pass[@]}"}
"$REPO/common/install.sh" ${pass[@]+"${pass[@]}"}
if (( ! common_only )); then
  for r in $roles; do "$REPO/roles/$r/setup.sh" ${pass[@]+"${pass[@]}"}; done
fi
