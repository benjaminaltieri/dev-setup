#!/usr/bin/env bash
# dev-setup: macOS development environment.
#
#   Apple Silicon -> Homebrew  (Brewfile, plus work/Brewfile with --work)
#   Intel         -> MacPorts  (macports.txt; Homebrew moved Intel macOS to Tier 3 in 2026)
#
# Language toolchains come from their own installers on both: uv (Python),
# rustup + cargo-binstall (Rust). Claude Code uses its native installer.
#
# Usage: ./setup.sh [--work]
#   --work   also install work packages and enable work/shell.zsh
#
# Idempotent: re-running updates/verifies; changed dotfiles are backed up first.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCH="$(uname -m)"
STAMP="$(date +%Y%m%d_%H%M%S)"
WORK=0

for arg in "$@"; do
    case "$arg" in
        --work) WORK=1 ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done

say()  { printf '\n==> %s\n' "$*"; }
note() { printf '    %s\n' "$*"; }

# Copy a dotfile into place, backing up an existing different copy.
install_dotfile() {
    local src="$1" dest="$2"
    if [[ -f "$dest" ]] && cmp -s "$src" "$dest"; then
        note "$dest up to date"
        return
    fi
    if [[ -e "$dest" ]]; then
        cp -p "$dest" "$dest.backup.$STAMP"
        note "backed up $dest -> $dest.backup.$STAMP"
    fi
    cp "$src" "$dest"
    note "installed $dest"
}

mkdir -p "$HOME/.local/bin" "$HOME/.local/share" "$HOME/.config/dev-setup"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

echo "=== dev-setup ($ARCH$([[ $WORK == 1 ]] && echo ', work profile')) ==="

# ---------------------------------------------------------------------------
say "Xcode Command Line Tools"
if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install || true
    echo "Finish the Command Line Tools install, then re-run ./setup.sh"
    exit 1
fi
note "$(xcode-select -p)"

# ---------------------------------------------------------------------------
# Intel: verified official release binaries for tools MacPorts lacks prebuilt.
install_gh_release() {
    local tag ver dir tmp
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
        dir="$HOME/.local/share/gh/$ver"
        mkdir -p "$(dirname "$dir")"
        ditto "$tmp/x/gh_${ver}_macOS_amd64" "$dir"
        rm -rf "$tmp"
        note "gh $ver installed (sha256 verified)"
    fi
    ln -sfn "$HOME/.local/share/gh/$ver/bin/gh" "$HOME/.local/bin/gh"
}

install_op_release() {
    local ver tmp
    ver="$(curl -fsSL https://app-updates.agilebits.com/check/1/0/CLI2/en/2.0.0/N | /usr/bin/jq -r .version)"
    if [[ -x "$HOME/.local/bin/op" ]] && [[ "$("$HOME/.local/bin/op" --version)" == "$ver" ]]; then
        note "op $ver already installed"
        return
    fi
    tmp="$(mktemp -d)"
    curl -fsSL -o "$tmp/op.zip" "https://cache.agilebits.com/dist/1P/op2/pkg/v$ver/op_darwin_amd64_v$ver.zip"
    ditto -x -k "$tmp/op.zip" "$tmp/x"
    codesign --verify --strict "$tmp/x/op"
    codesign -dv "$tmp/x/op" 2>&1 | grep -q 'TeamIdentifier=2BUA8C4S2C' || { echo "op: unexpected signer" >&2; exit 1; }
    cp "$tmp/x/op" "$HOME/.local/bin/op"
    rm -rf "$tmp"
    note "op $ver installed (AgileBits signature verified)"
}

install_macports() {
    local line name build_ok
    while IFS= read -r line; do
        build_ok=0
        [[ "$line" == *build-ok* ]] && build_ok=1
        line="${line%%#*}"
        line="$(echo "$line" | xargs)"
        [[ -z "$line" ]] && continue
        name="${line%% *}"
        if port -q installed "$name" 2>/dev/null | grep -q active; then
            note "$name already installed"
            continue
        fi
        if [[ $build_ok == 1 ]]; then
            note "$line (may compile)"
            # shellcheck disable=SC2086
            sudo port -N install $line
        else
            # shellcheck disable=SC2086
            sudo port -N -b install $line
        fi
    done < "$SCRIPT_DIR/macports.txt"
}

# ---------------------------------------------------------------------------
say "Packages"
if [[ "$ARCH" == "arm64" ]]; then
    if ! command -v brew >/dev/null 2>&1; then
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        eval "$(/opt/homebrew/bin/brew shellenv)"
    fi
    brew update
    brew bundle install --file="$SCRIPT_DIR/Brewfile"
    if [[ $WORK == 1 ]]; then
        if [[ -f "$SCRIPT_DIR/work/Brewfile" ]]; then
            brew bundle install --file="$SCRIPT_DIR/work/Brewfile"
        else
            note "--work: no work/Brewfile in this checkout; skipped"
        fi
    fi
else
    if [[ ! -x /opt/local/bin/port ]]; then
        echo "MacPorts is not installed. Install the .pkg for your macOS version from"
        echo "https://www.macports.org/install.php (verify with: pkgutil --check-signature <pkg>),"
        echo "then re-run ./setup.sh"
        exit 1
    fi
    export PATH="/opt/local/bin:/opt/local/sbin:$PATH"
    sudo port selfupdate
    install_macports
    # MacPorts names universal-ctags `uctags`; vim plugins call `ctags`.
    ln -sfn /opt/local/bin/uctags "$HOME/.local/bin/ctags"
    install_gh_release
    install_op_release
    [[ $WORK == 1 ]] && note "work/Brewfile is Apple Silicon only; skipped on Intel"
    note "iTerm2: download from https://iterm2.com if missing (no MacPorts port)"
fi

# ---------------------------------------------------------------------------
say "Shell (zsh) and dotfiles"
install_dotfile "$SCRIPT_DIR/.zprofile" "$HOME/.zprofile"
install_dotfile "$SCRIPT_DIR/.zshrc" "$HOME/.zshrc"
install_dotfile "$SCRIPT_DIR/.gitconfig" "$HOME/.gitconfig"
install_dotfile "$SCRIPT_DIR/.gitignore_global" "$HOME/.gitignore_global"
# The .gitconfig aliases `git wtr` / `git wtrf` call `git wtvenv`, so it must be on PATH.
ln -sfn "$SCRIPT_DIR/bin/git-wtvenv" "$HOME/.local/bin/git-wtvenv"
note "linked git-wtvenv into ~/.local/bin"
if [[ "$(dscl . -read "/Users/$USER" UserShell | awk '{print $2}')" != "/bin/zsh" ]]; then
    note "switching login shell to zsh (asks for your password)"
    chsh -s /bin/zsh
fi
if [[ "$SCRIPT_DIR" != "$HOME/github/benjaminaltieri/dev-setup" ]]; then
    note "repo is at $SCRIPT_DIR: add 'export DEV_SETUP_DIR=\"$SCRIPT_DIR\"' to ~/.zshenv"
fi
if [[ $WORK == 1 ]]; then
    touch "$HOME/.config/dev-setup/work"
    note "work profile enabled (work/shell.zsh)"
fi

# ---------------------------------------------------------------------------
say "iTerm2 preferences"
defaults write com.googlecode.iterm2 PrefsCustomFolder -string "$SCRIPT_DIR"
defaults write com.googlecode.iterm2 LoadPrefsFromCustomFolder -bool true
note "iTerm2 loads prefs from $SCRIPT_DIR on next launch"

# ---------------------------------------------------------------------------
say "Python (uv)"
if ! command -v uv >/dev/null 2>&1; then
    curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
else
    uv self update || true
fi
uv python install 3.13 --default

# ---------------------------------------------------------------------------
say "Rust (rustup + cargo-binstall)"
if ! command -v rustup >/dev/null 2>&1; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
else
    rustup self update || true
    rustup update stable
fi
rustup component add rust-docs clippy rustfmt rust-analyzer rust-src llvm-tools
if ! command -v cargo-binstall >/dev/null 2>&1; then
    curl -L --proto '=https' --tlsv1.2 -sSf \
        https://raw.githubusercontent.com/cargo-bins/cargo-binstall/main/install-from-binstall-release.sh | bash
fi
grep -vE '^\s*(#|$)' "$SCRIPT_DIR/cargo-tools.txt" \
    | xargs cargo binstall -y --disable-strategies compile

# ---------------------------------------------------------------------------
say "Claude Code (native installer)"
if ! command -v claude >/dev/null 2>&1; then
    curl -fsSL https://claude.ai/install.sh | bash
else
    note "claude $(claude --version 2>/dev/null | head -1) (self-updating)"
fi

# ---------------------------------------------------------------------------
say "vim (dotvim)"
if [[ -d "$HOME/.vim/.git" ]]; then
    git -C "$HOME/.vim" pull --ff-only || note "dotvim: pull skipped (local changes?)"
else
    git clone https://github.com/benjaminaltieri/dotvim "$HOME/.vim"
fi
(cd "$HOME/.vim" && ./setup.sh)

# ---------------------------------------------------------------------------
say "Claude Code configuration"
mkdir -p "$HOME/.claude"
install_dotfile "$SCRIPT_DIR/claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
# Personal slash commands (claude/commands/*.md -> ~/.claude/commands/)
mkdir -p "$HOME/.claude/commands"
for _f in "$SCRIPT_DIR"/claude/commands/*.md; do
    install_dotfile "$_f" "$HOME/.claude/commands/$(basename "$_f")"
done
unset _f
if [[ -f "$HOME/.claude/settings.json" ]] && [[ "$(/usr/bin/jq 'del(.theme) | length' "$HOME/.claude/settings.json")" != "0" ]]; then
    note "~/.claude/settings.json has its own settings; merge from $SCRIPT_DIR/claude/settings.json by hand"
else
    install_dotfile "$SCRIPT_DIR/claude/settings.json" "$HOME/.claude/settings.json"
fi

if [[ -x "$SCRIPT_DIR/tmux-sessions/install.sh" ]]; then
    say "tmux session tooling"
    "$SCRIPT_DIR/tmux-sessions/install.sh"
fi

if command -v claude >/dev/null 2>&1 && [[ -f "$SCRIPT_DIR/.claude-plugin/marketplace.json" ]]; then
    say "Claude Code mods (dev-setup marketplace)"
    claude plugin marketplace add "$SCRIPT_DIR" >/dev/null 2>&1 || note "marketplace already added"
    claude plugin install session-color@dev-setup --scope user || note "session-color: see claude/mods/session-color/README.md"
fi

# Rex agent harness: keys, Codex resume wrapper and hook, agent-spawn skill,
# agent-msg / agent-status. Rex itself is installed by hand (see rex/install.sh).
if [[ -x "$SCRIPT_DIR/rex/install.sh" ]]; then
    say "Rex agent harness"
    "$SCRIPT_DIR/rex/install.sh"
fi

# ---------------------------------------------------------------------------
cat <<EOF

=== Setup complete ===
Next steps:
  1. Open a new terminal (or: exec zsh -l)
  2. gh auth login --git-protocol ssh --web
  3. 1Password app > Settings > Developer > Integrate with 1Password CLI
EOF
if [[ $WORK == 1 ]]; then
    echo "  4. gcloud auth login && gcloud auth application-default login"
fi
