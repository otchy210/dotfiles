export DOT_ROOT="$HOME/dotfiles"

source "$DOT_ROOT/common/aliases.sh"

source "$DOT_ROOT/mac-common/zsh-common.sh"

#source "$DOT_ROOT/mac-common/nvm.sh"
#source "$DOT_ROOT/mac-common/nvm-intel.sh"

source "$DOT_ROOT/mac-common/ffmpeg.sh"

#source "$DOT_ROOT/mac-common/mysql@5.6.sh"

source "$DOT_ROOT/mac-common/release-tcp-port.sh"

# Load local-only secrets if present (ignored by git via */secret.sh).
if [ -f "$DOT_ROOT/mac-personal/secret.sh" ]; then
  source "$DOT_ROOT/mac-personal/secret.sh"
fi

# Added by LM Studio CLI (lms)
export PATH="$PATH:/Users/otchy/.lmstudio/bin"
# End of LM Studio CLI section

# For golang
export PATH="$HOME/go/bin:$PATH"

# Make the bundled Codex CLI available in standalone terminals.
() {
  local codex_cli_dir=/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS
  if ! whence -p codex >/dev/null && [[ -x "$codex_cli_dir/codex" ]]; then
    export PATH="$PATH:$codex_cli_dir"
  fi
}
