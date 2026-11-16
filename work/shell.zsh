# Work profile: sourced by ~/.zshrc when ~/.config/dev-setup/work exists.
# Enable with `./setup.sh --work`; disable with `rm ~/.config/dev-setup/work`.

# Kubernetes
alias ktl=kubectl
alias ktx=kubectx

# Google Cloud
alias gcd=gcloud
alias gcfg="gcloud config set"
alias gctx="gcloud config configurations activate"
alias gauth="gcloud auth login"
alias gadc="gcloud auth login --update-adc"

# Terraform
alias tf="terraform"
alias tfi="terraform init"
alias tfws="terraform workspace select"
alias tfp="terraform plan -lock=false"

# Google Cloud SDK shell integration (Homebrew cask install)
for _gc in /opt/homebrew/share/google-cloud-sdk /opt/homebrew/Caskroom/gcloud-cli/latest/google-cloud-sdk /opt/homebrew/Caskroom/google-cloud-sdk/latest/google-cloud-sdk; do
    if [[ -f "$_gc/path.zsh.inc" ]]; then
        source "$_gc/path.zsh.inc"
        [[ -f "$_gc/completion.zsh.inc" ]] && source "$_gc/completion.zsh.inc"
        break
    fi
done
unset _gc

# Go workspace (golang comes from the work Brewfile)
if command -v go >/dev/null 2>&1; then
    export GOPATH="$HOME/go"
    export PATH="$GOPATH/bin:$PATH"
fi
