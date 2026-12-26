#!/usr/bin/env bash
# macOS variant: MacPorts (Intel Macs; Homebrew moved Intel macOS to Tier 3 in 2026).
# Run by ../install.sh after uv and rustup are in place.
#   --next-steps   print the manual follow-ups and exit
#
# sudo: with SUDO_ASKPASS set (an agent shell has no TTY), sudo -A asks through that helper.
#
# Binary-only by default: ports install with `port -b` (prebuilt archives) unless the
# line in macports.txt is marked build-ok; cargo tools install prebuilt with
# cargo-binstall (never compiled). gh and op come from verified official release
# binaries in ~/.local, since MacPorts has no prebuilt archives for them.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # os/macos/macports
note() { printf '    %s\n' "$*"; }

if [[ "${1:-}" == "--next-steps" ]]; then
    cat <<'EOF'
Next steps (MacPorts):
  1. Open a new terminal (or: exec zsh -l)
  2. gh auth login --git-protocol ssh --web, then re-run ./setup.sh --common-only (gh auth setup-git)
  3. 1Password app > Settings > Developer > Integrate with 1Password CLI
  4. iTerm2 (if wanted): download from https://iterm2.com (no MacPorts port)
EOF
    exit 0
fi

if [[ ! -x /opt/local/bin/port ]]; then
    echo "MacPorts is not installed. Install the .pkg for your macOS version from"
    echo "https://www.macports.org/install.php (verify with: pkgutil --check-signature <pkg>),"
    echo "then re-run ./setup.sh"
    exit 1
fi
export PATH="/opt/local/bin:/opt/local/sbin:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# --- ports -------------------------------------------------------------------
sudo ${SUDO_ASKPASS:+-A} port selfupdate
while IFS= read -r line; do
    build_ok=0; [[ "$line" == *build-ok* ]] && build_ok=1
    line="${line%%#*}"; line="$(echo "$line" | xargs)"
    [[ -z "$line" ]] && continue
    name="${line%% *}"
    if port -q installed "$name" 2>/dev/null | grep -q active; then note "$name already installed"; continue; fi
    if (( build_ok )); then
        note "$line (may compile)"
        # shellcheck disable=SC2086
        sudo ${SUDO_ASKPASS:+-A} port -N install $line
    else
        # shellcheck disable=SC2086
        sudo ${SUDO_ASKPASS:+-A} port -N -b install $line
    fi
done < "$DIR/macports.txt"
# MacPorts names universal-ctags `uctags`; vim plugins call `ctags`.
ln -sfn /opt/local/bin/uctags "$HOME/.local/bin/ctags"

# --- gh: official release, sha256-verified -------------------------------------
tag="$(curl -fsSL https://api.github.com/repos/cli/cli/releases/latest | /usr/bin/jq -r .tag_name)"
ver="${tag#v}"
if [[ -x "$HOME/.local/share/gh/$ver/bin/gh" ]]; then
    note "gh $ver already installed"
else
    tmp="$(mktemp -d)"
    curl -fsSL -o "$tmp/gh.zip" "https://github.com/cli/cli/releases/download/$tag/gh_${ver}_macOS_amd64.zip"
    curl -fsSL -o "$tmp/sums.txt" "https://github.com/cli/cli/releases/download/$tag/gh_${ver}_checksums.txt"
    (cd "$tmp" && grep "gh_${ver}_macOS_amd64.zip" sums.txt | sed "s#gh_${ver}_macOS_amd64.zip#gh.zip#" | shasum -a 256 -c -)
    ditto -x -k "$tmp/gh.zip" "$tmp/x"
    mkdir -p "$HOME/.local/share/gh"
    ditto "$tmp/x/gh_${ver}_macOS_amd64" "$HOME/.local/share/gh/$ver"
    rm -rf "$tmp"
    note "gh $ver installed (sha256 verified)"
fi
ln -sfn "$HOME/.local/share/gh/$ver/bin/gh" "$HOME/.local/bin/gh"

# --- op: official release, AgileBits code signature verified ---------------------
ver="$(curl -fsSL https://app-updates.agilebits.com/check/1/0/CLI2/en/2.0.0/N | /usr/bin/jq -r .version)"
if [[ -x "$HOME/.local/bin/op" ]] && [[ "$("$HOME/.local/bin/op" --version)" == "$ver" ]]; then
    note "op $ver already installed"
else
    tmp="$(mktemp -d)"
    curl -fsSL -o "$tmp/op.zip" "https://cache.agilebits.com/dist/1P/op2/pkg/v$ver/op_darwin_amd64_v$ver.zip"
    ditto -x -k "$tmp/op.zip" "$tmp/x"
    codesign --verify --strict "$tmp/x/op"
    codesign -dv "$tmp/x/op" 2>&1 | grep -q 'TeamIdentifier=2BUA8C4S2C' || { echo "op: unexpected signer" >&2; exit 1; }
    cp "$tmp/x/op" "$HOME/.local/bin/op"
    rm -rf "$tmp"
    note "op $ver installed (AgileBits signature verified)"
fi

# --- Python and Rust toolchain extras ------------------------------------------
uv self update || true
uv python install 3.13 --default
rustup self update || true
rustup update stable
rustup component add rust-docs clippy rustfmt rust-analyzer rust-src llvm-tools
if ! command -v cargo-binstall >/dev/null 2>&1; then
    curl -L --proto '=https' --tlsv1.2 -sSf \
        https://raw.githubusercontent.com/cargo-bins/cargo-binstall/main/install-from-binstall-release.sh | bash
fi
grep -vE '^\s*(#|$)' "$DIR/cargo-tools.txt" | xargs cargo binstall -y --disable-strategies compile
