# ~/.zprofile: login-shell PATH (dev-setup).
# /etc/zprofile runs path_helper first; everything below is prepended, so the
# final order is: ~/.local/bin, ~/.cargo/bin, package manager, system paths.
# Plain POSIX-ish syntax so bash login shells can source it too.

# MacPorts (Intel Macs)
if [ -d /opt/local/bin ]; then
    export PATH="/opt/local/bin:/opt/local/sbin:$PATH"
    export MANPATH="/opt/local/share/man:${MANPATH:-}"
fi

# Homebrew (Apple Silicon Macs)
if [ -x /opt/homebrew/bin/brew ]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
fi

# Rust (rustup)
export PATH="$HOME/.cargo/bin:$PATH"

# User-level installs: claude, codex, uv, gh/op release binaries, ctags shim
export PATH="$HOME/.local/bin:$PATH"
