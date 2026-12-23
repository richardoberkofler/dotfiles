# --- Appearance ---
# Sets LS_COLORS, which the completion list-colors style below uses
eval "$(dircolors -b)"

# --- Editor ---
# --wait: block until the file is closed, so callers (crontab -e, git rebase -i, ...) see the edits.
# Over SSH there's no VS Code window to open, so use a terminal editor, also where it isn't installed.
if [[ -n $SSH_CONNECTION ]] || (( ! $+commands[code] )); then
  export EDITOR=nano
else
  export EDITOR='code --wait'
fi

# --- History Settings ---
HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt appendhistory sharehistory
setopt hist_ignore_space hist_ignore_all_dups hist_save_no_dups hist_ignore_dups hist_find_no_dups

# --- Key Bindings ---
bindkey '^[[H' beginning-of-line
bindkey '^[[F' end-of-line
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word
bindkey '^p' history-search-backward
bindkey '^n' history-search-forward

# --- Zinit Plugin Manager (load early for plugin lazy loading) ---
# zinit and every plugin are pinned to a commit: they run on every shell start,
# so updates should be deliberate. To update one: change its hash, then run `dotfiles update`.
if [[ ! -f ~/.zinit/bin/zinit.zsh ]]; then
  mkdir -p ~/.zinit
  git clone https://github.com/zdharma-continuum/zinit ~/.zinit/bin
  git -C ~/.zinit/bin checkout -q 839aa17dd2d2c45e0af4b377d9a70de29e63b499
fi
source ~/.zinit/bin/zinit.zsh

# --- Plugins (lazy load where possible) ---
zinit wait lucid for \
  ver'4672ad5dd9ad68a7effc1476d65afb7c584ce2b3' zdharma-continuum/fast-syntax-highlighting
zinit ice ver'85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5'
zinit light zsh-users/zsh-autosuggestions
zinit ice ver'8052f273b09baf70d9049f829d93b646e31b3c40'
zinit light zsh-users/zsh-completions

# --- Completion System ---
autoload -Uz compinit && compinit -d ~/.zcompdump

zinit wait lucid for \
  ver'24105b15714bfec37989ed5c5b6e60f572253019' Aloxaf/fzf-tab

# --- Completion Styles & FZF-Tab ---
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' menu no
zstyle ':completion:*' insert-tab pending
zstyle ':completion:*:git-checkout:*' sort false
zstyle ':completion:*:descriptions' format '[%d]'

zstyle ':fzf-tab:*' fzf-flags --color=fg:1,fg+:2 --bind=tab:accept
zstyle ':fzf-tab:*' use-fzf-default-opts yes
zstyle ':fzf-tab:*' switch-group '<' '>'
zstyle ':fzf-tab:*' fzf-command ftb-tmux-popup
zstyle ':fzf-tab:*' popup-min-size 180 12

function _fzf_tab_cd_preview() {
  if command -v eza &>/dev/null; then
    echo 'eza -1 --color=always ${realpath}'
  elif command -v exa &>/dev/null; then
    echo 'exa -1 --color=always ${realpath}'
  else
    echo 'ls --color=always -1 ${realpath}'
  fi
}
zstyle ':fzf-tab:complete:cd:*' fzf-preview "$(_fzf_tab_cd_preview)"

# --- Better History Search (arrow keys) ---
# Credits: https://coderwall.com/p/jpj_6q/zsh-better-history-searching-with-arrow-keys
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey "^[[A" up-line-or-beginning-search # Up
bindkey "^[[B" down-line-or-beginning-search # Down

# --- Aliases ---
alias cls='clear'
alias ll='eza -l -g --icons --git'
alias llt='eza -1 --icons --tree --git-ignore --group-directories-first'
alias cda='zoxide add'
alias cdq='zoxide query'
alias cdr='zoxide remove'
# Debian/Ubuntu ship bat and fd as batcat and fdfind
(( $+commands[batcat] )) && alias bat='batcat'
(( $+commands[fdfind] )) && alias fd='fdfind'
# fzf runs its default command outside zsh, so it needs the real binary name
fd_bin=${commands[fd]:-${commands[fdfind]}}
[[ -n $fd_bin ]] && export FZF_DEFAULT_COMMAND="$fd_bin --type f --hidden --exclude .git"
unset fd_bin
# Windows-side tools, only reachable under WSL
if [[ -n $WSL_DISTRO_NAME ]]; then
  alias ssh='ssh.exe'
  alias ssh-add='ssh-add.exe'
  alias op='op.exe'
  alias open='explorer.exe'
  alias winget='winget.exe'
  alias gitlab-runner='gitlab-runner.exe'
fi

# --- PATH ---
# Set here, not by installers: they would append to this file, a symlink into the dotfiles repo
typeset -U path
path=(
  "$HOME/.local/bin"   # uv, pipx, Claude Code
  "$HOME/.atuin/bin"   # atuin on machines set up before mise
  $path
  "$HOME/.bun/bin"
  "$HOME/.dotnet/tools"
  /usr/local/texlive/*/bin/x86_64-linux(N/On[1])   # newest TeX Live, if installed
)
export PATH

# Puts the tools that mise installed first on PATH. Run once here instead of `mise activate`,
# which would add a hook to every prompt; rerun install.sh and open a new shell after a change.
if [[ -x ~/.local/bin/mise ]]; then
  eval "$(cd ~ && ~/.local/bin/mise env -s zsh)"
fi

# --- Starship Prompt ---
(( $+commands[starship] )) && eval "$(starship init zsh)"

# --- Zoxide ---
# Skipped inside Claude Code: its shell snapshot keeps the `cd` function but drops
# chpwd_functions, which triggers zoxide's "configuration issue" warning on every cd.
if [[ -z $CLAUDECODE ]]; then
  eval "$(zoxide init zsh --cmd cd)"
fi

# --- Atuin (better shell history) ---
if (( $+commands[atuin] )); then
  function _atuin_precmd() {
    eval "$(atuin init zsh)"
    unset -f _atuin_precmd
  }
  precmd_functions+=(_atuin_precmd)
else
  # Ctrl+R with fzf. Not next to atuin: it loads later and would take over the key.
  zinit wait lucid for ver'35df458f7d9478fa88c74af762dcd296cdfd485d' joshskidmore/zsh-fzf-history-search
fi

# --- direnv (per-directory environments, e.g. Python venvs) ---
# A folder's .envrc only runs after `direnv allow`, unlike auto-sourcing
# .venv/bin/activate, which runs code from any cloned repo on cd.
# For a venv: echo 'source .venv/bin/activate' > .envrc && direnv allow
command -v direnv &>/dev/null && eval "$(direnv hook zsh)"
