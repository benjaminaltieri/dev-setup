#!/usr/bin/env bash
# macOS OS layer. Run by ../../setup.sh, which then runs the common layer (git, Claude
# Code, Rex harness). zsh is the shell; Python is uv only. Idempotent: safe to re-run.
#
# Shared by every Mac: Command Line Tools, zsh dotfiles, uv and rustup (their own
# installers), dotvim, iTerm2 prefs, and the macOS shortcuts the Rex keys need freed.
# Packages come from the variant, os/macos/<variant>/install.sh, picked by
# ./detect-variant (or DEV_SETUP_VARIANT / `setup.sh --variant`):
#   homebrew  Apple Silicon: Brewfile, NVM, LSP servers
#   macports  Intel, or any Mac already on MacPorts: binary-only ports, verified gh/op
#             release binaries, cargo-binstall tools
set -euo pipefail
[[ "${1:-}" == "--dry-run" ]] && { echo "os/macos/install.sh: --dry-run is not supported; skipping the OS layer" >&2; exit 0; }

OS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # os/macos
REPO="$(cd "$OS_DIR/../.." && pwd)"
VARIANT="${DEV_SETUP_VARIANT:-$("$OS_DIR/detect-variant")}"
export DEV_SETUP_VARIANT="$VARIANT"
STAMP="$(date +%Y%m%d_%H%M%S)"
[[ -x "$OS_DIR/$VARIANT/install.sh" ]] || { echo "os/macos: no variant at os/macos/$VARIANT/install.sh" >&2; exit 2; }

say()  { printf '\n==> %s\n' "$*"; }
note() { printf '    %s\n' "$*"; }
# Copy a dotfile into place, backing up an existing different copy.
install_dotfile() {
    local src="$1" dest="$2"
    if [[ -f "$dest" ]] && cmp -s "$src" "$dest"; then note "$dest up to date"; return; fi
    if [[ -e "$dest" ]]; then cp -p "$dest" "$dest.backup.$STAMP"; note "backed up $dest -> $dest.backup.$STAMP"; fi
    cp "$src" "$dest"; note "installed $dest"
}

mkdir -p "$HOME/.local/bin"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
echo "=== macOS layer ($(uname -m), $VARIANT) ==="

# ---------------------------------------------------------------------------
say "Xcode Command Line Tools"
if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install || true
    echo "Finish the Command Line Tools install, then re-run ./setup.sh"
    exit 1
fi
note "$(xcode-select -p)"

# ---------------------------------------------------------------------------
# Language toolchains from their own installers, before the variant (which adds to them).
say "Python (uv)"
if command -v uv >/dev/null 2>&1; then note "uv $(uv --version | awk '{print $2}')"
else curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh; fi

say "Rust (rustup)"
if command -v rustup >/dev/null 2>&1; then note "rustup present"
else curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path; fi

# ---------------------------------------------------------------------------
say "Packages ($VARIANT)"
"$OS_DIR/$VARIANT/install.sh"

# ---------------------------------------------------------------------------
say "Shell (zsh)"
install_dotfile "$OS_DIR/zprofile" "$HOME/.zprofile"
install_dotfile "$OS_DIR/zshrc" "$HOME/.zshrc"
if [[ "$(dscl . -read "/Users/$USER" UserShell | awk '{print $2}')" != "/bin/zsh" ]]; then
    note "switching login shell to zsh (asks for your password)"
    chsh -s /bin/zsh
fi
if [[ "$REPO" != "$HOME/github/benjaminaltieri/dev-setup" ]]; then
    note "repo is at $REPO: add 'export DEV_SETUP_DIR=\"$REPO\"' to ~/.zshenv"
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
say "iTerm2 preferences"
defaults write com.googlecode.iterm2 PrefsCustomFolder -string "$OS_DIR"
defaults write com.googlecode.iterm2 LoadPrefsFromCustomFolder -bool true
note "iTerm2 loads prefs from $OS_DIR on next launch"

# ---------------------------------------------------------------------------
# The Rex keys (os/macos/rex/keys.lua) use ctrl+F2 and ctrl+F8, which macOS reserves
# for keyboard navigation. Turn off the "Move focus to ..." shortcuts that take ctrl+F2,
# F3, F4, F6 and F8 (System Settings > Keyboard > Keyboard Shortcuts > Keyboard).
say "macOS ctrl+F-key shortcuts (freed for Rex)"
hk() { # id, key code
    defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$1" \
        "<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>65535</integer><integer>$2</integer><integer>8650752</integer></array><key>type</key><string>standard</string></dict></dict>"
}
hk 7 120    # ctrl+F2  focus the menu bar
hk 8 99     # ctrl+F3  focus the Dock
hk 9 118    # ctrl+F4  focus the active or next window
hk 11 97    # ctrl+F6  focus the floating window
hk 57 100   # ctrl+F8  focus the status menus
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u 2>/dev/null || true
note "turned off; if a key still doesn't reach Rex, log out and back in"

echo ""
echo "=== macOS layer done ==="
"$OS_DIR/$VARIANT/install.sh" --next-steps 2>/dev/null || true
