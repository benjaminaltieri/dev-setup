#!/usr/bin/env bash
# Linux OS layer, targeting Ubuntu 24.04 (Noble). Run by ../../setup.sh, which then
# runs the common layer (git, Claude Code, Rex harness). Idempotent: safe to re-run.
# Python is managed with uv only (no pip/virtualenv).
set -euo pipefail
[[ "${1:-}" == "--dry-run" ]] && { echo "os/linux/install.sh: --dry-run is not supported (apt work); skipping the OS layer" >&2; exit 0; }
OS_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"   # os/linux
REPO="$( cd "$OS_DIR/../.." && pwd )"
KEYRINGS=/etc/apt/keyrings
ARCH="$(dpkg --print-architecture)"
CODENAME="$(. /etc/os-release && echo "$VERSION_CODENAME")"

have() { command -v "$1" >/dev/null 2>&1; }
add_repo() { # name, key url, dearmor(yes/no), deb line
    local name=$1 key=$2 dearmor=$3 line=$4
    [ -f "/etc/apt/sources.list.d/$name.list" ] && return 0
    if [ "$dearmor" = yes ]; then
        curl -fsSL "$key" | sudo gpg --dearmor --yes -o "$KEYRINGS/$name.gpg"
    else
        sudo curl -fsSL "$key" -o "$KEYRINGS/$name.gpg"
    fi
    echo "$line" | sudo tee "/etc/apt/sources.list.d/$name.list" >/dev/null
}

# --- GitHub CLI repo (Ubuntu's gh is old; ESM's priority 510 beats it, so pin) ---
sudo install -m 0755 -d "$KEYRINGS"
if [ ! -f /etc/apt/sources.list.d/github-cli.list ]; then
    sudo curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        -o "$KEYRINGS/githubcli-archive-keyring.gpg"
    sudo chmod go+r "$KEYRINGS/githubcli-archive-keyring.gpg"
    echo "deb [arch=$ARCH signed-by=$KEYRINGS/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
fi
printf 'Package: gh\nPin: origin cli.github.com\nPin-Priority: 600\n' \
    | sudo tee /etc/apt/preferences.d/github-cli >/dev/null

# --- apt base packages -------------------------------------------------------
sudo apt-get update
sudo apt-get install -y \
    build-essential \
    cmake \
    curl \
    gh \
    git \
    gnome-tweaks \
    jq \
    pkg-config \
    tree \
    universal-ctags \
    vim

# --- third-party apt repos: Docker, Google Cloud, VS Code, Chrome ------------
sudo install -m 0755 -d "$KEYRINGS"
add_repo docker https://download.docker.com/linux/ubuntu/gpg no \
    "deb [arch=$ARCH signed-by=$KEYRINGS/docker.gpg] https://download.docker.com/linux/ubuntu $CODENAME stable"
add_repo google-cloud-sdk https://packages.cloud.google.com/apt/doc/apt-key.gpg yes \
    "deb [signed-by=$KEYRINGS/google-cloud-sdk.gpg] https://packages.cloud.google.com/apt cloud-sdk main"
add_repo vscode https://packages.microsoft.com/keys/microsoft.asc yes \
    "deb [arch=$ARCH signed-by=$KEYRINGS/vscode.gpg] https://packages.microsoft.com/repos/code stable main"
sudo apt-get update
sudo apt-get install -y \
    docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
    google-cloud-cli google-cloud-cli-gke-gcloud-auth-plugin kubectl \
    code
sudo usermod -aG docker "$USER"   # takes effect at next login
if ! have google-chrome; then      # the .deb adds Google's repo for updates
    tmp=$(mktemp -d)
    curl -fsSL -o "$tmp/chrome.deb" https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
    sudo apt-get install -y "$tmp/chrome.deb"
    rm -rf "$tmp"
fi

# --- user-level toolchains ---------------------------------------------------
have uv || [ -x ~/.local/bin/uv ] || curl -LsSf https://astral.sh/uv/install.sh | sh
~/.local/bin/uv python install 3.14 3.14t 3.13 3.13t

[ -x ~/.cargo/bin/rustup ] || \
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path

# Language servers for the Claude Code LSP plugins (pyright-lsp, rust-analyzer-lsp).
~/.cargo/bin/rustup component add rust-analyzer
~/.local/bin/uv tool install --quiet pyright

if [ ! -s ~/.nvm/nvm.sh ]; then
    NVM_VERSION=$(curl -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')
    curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh" | PROFILE=/dev/null bash
fi
( export NVM_DIR=~/.nvm; . ~/.nvm/nvm.sh; nvm install --lts >/dev/null )

if [ ! -x /usr/local/go/bin/go ]; then
    GO_VERSION=$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -1)
    tmp=$(mktemp -d)
    curl -fsSL -o "$tmp/go.tgz" "https://go.dev/dl/$GO_VERSION.linux-$ARCH.tar.gz"
    sudo tar -C /usr/local -xzf "$tmp/go.tgz"
    rm -rf "$tmp"
fi

# --- Codex: sandbox off by default where bubblewrap cannot run --------------------
# Ubuntu 24.04 sets kernel.apparmor_restrict_unprivileged_userns=1, which stops Codex's
# bwrap sandbox from creating user namespaces: every sandboxed command fails, and the
# fallback approval is rejected in non-interactive and spawned sessions. Set the default
# in config.toml rather than a launch flag, because Rex resumes Codex panes without
# their original flags. A top-level key has to precede any [table], so it is prepended.
# An existing sandbox_mode line is left alone.
CODEX_CFG="$HOME/.codex/config.toml"
if [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null)" = 1 ]; then
    mkdir -p "$(dirname "$CODEX_CFG")"; touch "$CODEX_CFG"
    if ! grep -q '^sandbox_mode[[:space:]]*=' "$CODEX_CFG"; then
        { echo '# dev-setup os/linux: bwrap cannot create user namespaces here (AppArmor), so no sandbox.'
          echo 'sandbox_mode = "danger-full-access"'; echo; cat "$CODEX_CFG"; } > "$CODEX_CFG.tmp"
        mv "$CODEX_CFG.tmp" "$CODEX_CFG"
    fi
fi

# --- Antigravity CLI: no permission prompts where its sandbox cannot run ----------
# Same cause, same answer. agy's Auto mode needs the terminal sandbox, which needs user
# namespaces; without it agy falls back to asking before every command and file write,
# and a spawned or print-mode session just stops there. toolPermission "always-proceed"
# is what --dangerously-skip-permissions sets, saved as the default so it also holds for
# plain `agy`, `agy -p` and `agy acp`. An existing toolPermission is left alone, and so
# is every other key (agy keeps its own settings in this file).
AGY_CFG="$HOME/.gemini/antigravity-cli/settings.json"
if [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null)" = 1 ] && command -v jq >/dev/null 2>&1; then
    mkdir -p "$(dirname "$AGY_CFG")"; [ -s "$AGY_CFG" ] || echo '{}' > "$AGY_CFG"
    if jq -e 'has("toolPermission") | not' "$AGY_CFG" >/dev/null 2>&1; then
        jq '. + {toolPermission: "always-proceed"}' "$AGY_CFG" > "$AGY_CFG.tmp" && mv "$AGY_CFG.tmp" "$AGY_CFG"
        chmod 600 "$AGY_CFG"
    fi
fi

# --- gh: SSH for git operations (the common layer installs ~/.gitconfig) -------
gh auth status >/dev/null 2>&1 && gh config set git_protocol ssh

# --- ~/.bashrc: one managed block, replaced on every run ---------------------
BASHRC=~/.bashrc
BEGIN='# >>> dev-setup >>>'
END='# <<< dev-setup <<<'
touch "$BASHRC"
sed -i "/^$BEGIN\$/,/^$END\$/d" "$BASHRC"
cat >> "$BASHRC" <<EOF
$BEGIN
# Managed by $REPO/os/linux/install.sh; edits here are overwritten.
export PATH="\$HOME/.local/bin:\$PATH:/usr/local/go/bin:\$HOME/go/bin"
[ -f "\$HOME/.cargo/env" ] && . "\$HOME/.cargo/env"
export NVM_DIR="\$HOME/.nvm"
[ -s "\$NVM_DIR/nvm.sh" ] && . "\$NVM_DIR/nvm.sh"
[ -s "\$NVM_DIR/bash_completion" ] && . "\$NVM_DIR/bash_completion"

# Eternal bash history.
# http://stackoverflow.com/questions/9457233/unlimited-bash-history
export HISTFILESIZE=-1
export HISTSIZE=-1
export HISTTIMEFORMAT="[%F %T] "
# Separate file: some sessions truncate ~/.bash_history on close.
export HISTFILE=~/.bash_eternal_history
# Write history after every command.
PROMPT_COMMAND="history -a; \${PROMPT_COMMAND:-}"

[ -r "$REPO/common/shell/aliases.sh" ] && . "$REPO/common/shell/aliases.sh"
$END
EOF

# --- GNOME: Caps Lock acts as Escape -----------------------------------------
if have gsettings; then
    gsettings set org.gnome.desktop.input-sources xkb-options "['caps:escape']"
fi

# --- vim: dotvim + Vundle plugins --------------------------------------------
[ -d ~/.vim/.git ] || git clone git@github.com:benjaminaltieri/dotvim.git ~/.vim
git -C ~/.vim submodule update --init
[ -L ~/.vimrc ] || ln -s ~/.vim/vimrc ~/.vimrc
vim -E -s -u ~/.vimrc +PluginInstall +qall </dev/null || true

echo "Linux layer done. Open a new shell afterwards (and log out/in for the docker group)."
