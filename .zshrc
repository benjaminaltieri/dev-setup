# ~/.zshrc: interactive zsh config (dev-setup). PATH lives in ~/.zprofile.

# Where this repo is cloned. Override by exporting DEV_SETUP_DIR before this runs.
: "${DEV_SETUP_DIR:=$HOME/github/benjaminaltieri/dev-setup}"
export DEV_SETUP_DIR

# Completion system (cld.zsh registers completions with compdef).
# Package-manager completions first; /usr/local's are skipped because a removed
# Homebrew can leave dangling links there that break compinit.
for _d in /opt/local/share/zsh/site-functions /opt/homebrew/share/zsh/site-functions; do
    [[ -d $_d ]] && fpath=($_d $fpath)
done
unset _d
fpath=(${fpath:#/usr/local/share/zsh/site-functions})
autoload -Uz compinit && compinit

# Shared aliases (git, gh, claude launchers, tree helpers)
[[ -f "$DEV_SETUP_DIR/shell_aliases.sh" ]] && source "$DEV_SETUP_DIR/shell_aliases.sh"

# Work profile (gcloud, k8s, terraform aliases): enabled by `setup.sh --work`
[[ -f "$HOME/.config/dev-setup/work" && -f "$DEV_SETUP_DIR/work/shell.zsh" ]] && source "$DEV_SETUP_DIR/work/shell.zsh"

# direnv (per-directory environment variables)
command -v direnv >/dev/null 2>&1 && eval "$(direnv hook zsh)"

# History: keep everything, timestamped, shared across sessions
HISTSIZE=999999999
SAVEHIST=999999999
HISTFILE=~/.zsh_eternal_history
setopt EXTENDED_HISTORY
setopt SHARE_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE
setopt INC_APPEND_HISTORY

# Machine-local additions that should not live in the repo
[[ -f "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"

# Named, resumable Claude Code sessions (clds, cldp), with tab completion.
# Sourced last so compinit has already run.
[[ -f "$DEV_SETUP_DIR/tmux-sessions/shell/cld.zsh" ]] && source "$DEV_SETUP_DIR/tmux-sessions/shell/cld.zsh"
