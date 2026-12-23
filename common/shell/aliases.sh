#!/bin/bash
# Portable shell aliases - works in both bash and zsh
# Source this file from your .bashrc or .zshrc

# Kubernetes aliases
alias ktl=kubectl
alias kctl=kubectl
alias ktx=kubectx

# Google Cloud aliases
alias gcd=gcloud
alias gcfg="gcloud config set"
alias gctx="gcloud config configurations activate"
alias gauth="gcloud auth login"
alias gadc="gcloud auth login --update-adc"

# GitHub CLI aliases
alias ghpr="gh pr create"
alias ghprd="gh pr create --draft"

# Terraform aliases
alias tf="terraform"
alias tfi="terraform init"
alias tfws="terraform workspace select"
alias tfp="terraform plan -lock=false"

# General utilities
alias ls="ls -lah"
alias lt="tree"

# tree_aligned function - pretty tree output with aligned metadata
# Works in both bash and zsh
tree_aligned() {
    tree -L 3 -n -gulpahDU --du "$@" | sed -E 's/^(.*[│├└─ ])(\[.+\]) +(.+)$/\1\3###\2/' | awk -F'###' '{
        if (NF == 2) {
            gsub(/^\[/, "[ ", $2)
            pad_len = 68 - length($1)
            if (pad_len < 2) pad_len = 2
            printf "%s%" pad_len "s%s\n", $1, "", $2
        } else {
            print $0
        }
    }'
}
alias treel='tree_aligned'


# Claude Code aliases (claude itself is on PATH via ~/.local/bin)
alias clod="claude --dangerously-skip-permissions"
alias clodcon="claude --dangerously-skip-permissions --continue"
alias clodres="claude --dangerously-skip-permissions --resume"
alias clodfork="claude --dangerously-skip-permissions --fork-session --resume"
alias clad="claude --enable-auto-mode"
alias cladcon="claude --enable-auto-mode --continue"
alias cladres="claude --enable-auto-mode --resume"
# cld, cldcon, cldres, cldfork, clds, cldp, cldn, cldo, cldf, agys, agyp are executables
# (common/bin/cld, linked into ~/.local/bin), not aliases, so they work from any
# shell and when an agent types them into a Rex pane.

# Codex through codex-rex (dev-setup/common/rex/bin), so a Codex pane in Rex can
# always be resumed after a Rex restart. Outside Rex it is plain codex.
# `command codex` or `\codex` bypasses it.
if command -v codex-rex >/dev/null 2>&1; then
  alias codex="codex-rex"
fi

# The Antigravity CLI through agy-rex, for the same reason. agy-rex passes
# subcommands, -p and anything else that is not a session straight through.
# `command agy` or `\agy` bypasses it.
if command -v agy-rex >/dev/null 2>&1 && command -v agy >/dev/null 2>&1; then
  alias agy="agy-rex"
fi
