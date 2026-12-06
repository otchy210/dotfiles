alias source-zshrc='source ~/.zshrc'

export PATH="$DOT_ROOT/mac-common/bin:$PATH"

# Enable tab autocomplete
# Register user completions before compinit scans fpath.
typeset -U fpath
fpath=("$HOME/.zsh/completions" $fpath)
autoload -Uz compinit && compinit
