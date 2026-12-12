#!/usr/bin/env bash
# macOS OS layer (Apple Silicon or Intel). Run by ../../setup.sh, which then runs the
# common layer (git, Claude Code, Rex harness). zsh is the shell; Python is uv only.

set -e  # Exit on error
[[ "${1:-}" == "--dry-run" ]] && { echo "os/macos/install.sh: --dry-run is not supported; skipping the OS layer" >&2; exit 0; }

OS_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"   # os/macos
REPO="$( cd "$OS_DIR/../.." && pwd )"

echo "=== macOS layer ==="
echo "This script will set up your development environment."
echo ""

# Detect architecture
ARCH=$(uname -m)
if [[ "$ARCH" == "arm64" ]]; then
    BREW_PREFIX="/opt/homebrew"
    echo "Detected Apple Silicon (M4) - using $BREW_PREFIX"
else
    BREW_PREFIX="/usr/local"
    echo "Detected Intel - using $BREW_PREFIX"
fi

# Homebrew setup
if ! command -v brew >/dev/null 2>&1; then
    echo "Installing Homebrew..."
    xcode-select --install 2>/dev/null || true
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    eval "$($BREW_PREFIX/bin/brew shellenv)"
fi

# Update brew and install base bundle
echo "Installing Homebrew packages..."
brew update
brew bundle install --file="$OS_DIR/Brewfile"

# iTerm2 Configuration
echo "Configuring iTerm2..."
ITERM2_PREF_DIR=$OS_DIR
defaults write com.googlecode.iterm2.plist PrefsCustomFolder -string "$ITERM2_PREF_DIR"
defaults write com.googlecode.iterm2.plist LoadPrefsFromCustomFolder -bool true

# Start home folder modifications
pushd ~ > /dev/null

# Setup zsh (macOS default shell since Catalina)
echo "Setting up zsh configuration..."
ZSHRC=~/.zshrc

# Backup existing .zshrc if present
if [[ -f "$ZSHRC" ]]; then
    cp "$ZSHRC" "$ZSHRC.backup.$(date +%Y%m%d_%H%M%S)"
    echo "Backed up existing .zshrc"
fi

# Copy our zsh configuration
cp "$OS_DIR/zshrc" "$ZSHRC"
chmod 700 "$ZSHRC"

# Install Rust
if ! command -v rustc >/dev/null 2>&1; then
    echo "Installing Rust..."
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
fi

# Install UV (Python version management - replaces pyenv)
if ! command -v uv >/dev/null 2>&1; then
    echo "Installing UV..."
    curl -LsSf https://astral.sh/uv/install.sh | sh
fi

# Language servers for the Claude Code LSP plugins (pyright-lsp, rust-analyzer-lsp).
"$HOME/.cargo/bin/rustup" component add rust-analyzer
"$HOME/.local/bin/uv" tool install --quiet pyright

# Install NVM (Node Version Manager)
if [[ ! -d "$HOME/.nvm" ]]; then
    echo "Installing NVM..."
    curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
fi

# Go directory setup
echo "Setting up Go environment..."
mkdir -p ~/go

# Setup dotvim
echo "Setting up vim configuration..."
DOTVIM=~/.vim
if [[ -d $DOTVIM ]]; then
    echo "Updating existing vim configuration..."
    pushd $DOTVIM > /dev/null
    git pull origin master || true
    ./setup.sh
    popd > /dev/null
else
    git clone https://github.com/benjaminaltieri/dotvim $DOTVIM
    pushd $DOTVIM > /dev/null
    ./setup.sh
    popd > /dev/null
fi

# End home folder modifications
popd > /dev/null

echo ""
echo "=== macOS layer done ==="
echo ""
echo "Post-setup steps:"
echo "1. Restart your terminal or run: source ~/.zshrc"
echo "2. Configure gcloud: gcloud auth login && gcloud auth application-default login"
echo "3. Configure gh: gh auth login"
echo "4. Install Python versions with uv: uv python install 3.14 3.14t"
echo "5. Install Node version with NVM: nvm install --lts"
echo ""
