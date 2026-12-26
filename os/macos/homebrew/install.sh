#!/usr/bin/env bash
# macOS variant: Homebrew (Apple Silicon). Run by ../install.sh.
#   --next-steps   print the manual follow-ups and exit
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # os/macos/homebrew

if [[ "${1:-}" == "--next-steps" ]]; then
    cat <<'EOF'
Next steps (Homebrew):
  1. Open a new terminal (or: exec zsh -l)
  2. gh auth login, then re-run ./setup.sh --common-only (gh auth setup-git)
  3. gcloud auth login && gcloud auth application-default login
  4. uv python install 3.14 3.14t
  5. nvm install --lts
EOF
    exit 0
fi

case "$(uname -m)" in arm64) BREW_PREFIX=/opt/homebrew ;; *) BREW_PREFIX=/usr/local ;; esac
if ! command -v brew >/dev/null 2>&1; then
    echo "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
eval "$("$BREW_PREFIX/bin/brew" shellenv)"
brew update
brew bundle install --file="$DIR/Brewfile"

# Language servers for the Claude Code LSP plugins (pyright-lsp, rust-analyzer-lsp).
"$HOME/.cargo/bin/rustup" component add rust-analyzer
"$HOME/.local/bin/uv" tool install --quiet pyright

if [[ ! -d "$HOME/.nvm" ]]; then
    echo "Installing NVM..."
    curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | PROFILE=/dev/null bash
fi
mkdir -p "$HOME/go"
