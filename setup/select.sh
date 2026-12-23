#! /bin/bash
# Which parts of the dotfiles this machine gets, and its git identity.
# Sourced by install.sh. The answers stay on the machine, outside the repo.

PARTS=(zshrc git tmux starship atuin lazygit vscode claude dotnet)
# Only WSL has a Windows side
if [ -n "${WSL_DISTRO_NAME:-}" ]; then PARTS+=(1password windows); fi
SELECTION_FILE="$HOME/.config/dotfiles/parts"
declare -A SELECTED=()

part_label() {
  case "$1" in
    zshrc) echo "zsh, as the default shell" ;;
    git) echo "git config, with delta" ;;
    starship) echo "starship prompt, with its Nerd Font" ;;
    atuin) echo "atuin shell history" ;;
    vscode) echo "VS Code settings for Linux" ;;
    claude) echo "Claude Code, with its sandbox and status line" ;;
    1password) echo "SSH keys from 1Password on Windows, for git and signing" ;;
    windows) echo "Windows Terminal and VS Code settings on Windows, and .wslconfig" ;;
    dotnet) echo ".NET SDK, for C#" ;;
    *) echo "$1" ;;
  esac
}

has_part() { [ "${SELECTED[$1]:-}" = yes ]; }

is_part() {
  local part
  for part in "${PARTS[@]}"; do [ "$part" = "$1" ] && return 0; done
  return 1
}

# ask_yes_no <question> <default: yes|no>
ask_yes_no() {
  local answer hint="[Y/n]"
  [ "$2" = no ] && hint="[y/N]"
  while true; do
    read -r -p "$1 $hint " answer || return 2
    case "${answer:-$2}" in
      y | Y | yes) return 0 ;;
      n | N | no) return 1 ;;
    esac
  done
}

load_selection() {
  local part answer
  [ -f "$SELECTION_FILE" ] || return 0
  while IFS='=' read -r part answer; do
    if is_part "$part" && [[ $answer == yes || $answer == no ]]; then SELECTED[$part]=$answer; fi
  done < "$SELECTION_FILE"
}

save_selection() {
  local part
  mkdir -p "$(dirname "$SELECTION_FILE")"
  {
    echo "# Parts of the dotfiles on this machine. Change them here or with: install.sh --configure"
    for part in "${PARTS[@]}"; do echo "$part=${SELECTED[$part]}"; done
  } > "$SELECTION_FILE"
}

# choose_parts <ask: true|false> <configure: true|false>
# DOTFILES_PARTS="zshrc git" selects without asking. Otherwise asks for every part that has no
# saved answer (all of them with --configure). If it can't ask, those parts are
# installed, except for the Windows side: that changes files outside this distro, or needs 1Password there.
choose_parts() {
  local ask=$1 configure=$2 part default status
  load_selection
  if [ -n "${DOTFILES_PARTS:-}" ]; then
    for part in $DOTFILES_PARTS; do
      is_part "$part" || { echo "Unknown part: $part. Known: ${PARTS[*]}" >&2; return 1; }
    done
    for part in "${PARTS[@]}"; do
      SELECTED[$part]=no
      [[ " $DOTFILES_PARTS " == *" $part "* ]] && SELECTED[$part]=yes
    done
    save_selection
    return 0
  fi

  if [ "$ask" = false ]; then
    for part in "${PARTS[@]}"; do
      default=yes
      if [[ $part == windows || $part == 1password ]]; then default=no; fi
      SELECTED[$part]=${SELECTED[$part]:-$default}
    done
    return 0
  fi

  for part in "${PARTS[@]}"; do
    [ -n "${SELECTED[$part]:-}" ] && [ "$configure" = false ] && continue
    default=${SELECTED[$part]:-yes}
    # Under WSL, VS Code reads its settings on Windows
    [ "$part" = vscode ] && [ -z "${SELECTED[$part]:-}" ] && [ -n "${WSL_DISTRO_NAME:-}" ] && default=no
    status=0
    ask_yes_no "Install $(part_label "$part")?" "$default" || status=$?
    case $status in
      0) SELECTED[$part]=yes ;;
      1) SELECTED[$part]=no ;;
      *) echo "No answer, stopping." >&2; return 1 ;;
    esac
  done
  save_selection
}

# ask_value <question> <variable>: repeats until it gets an answer
ask_value() {
  local answer=""
  while [ -z "$answer" ]; do read -r -p "$1: " answer || return 1; done
  printf -v "$2" '%s' "$answer"
}

# ask_key <question> <variable>: a signing key, as a path or, from 1Password, as the public key
ask_key() {
  local i answer key_type key_data name
  if [ ${#OP_KEYS[@]} -eq 0 ]; then ask_value "$1 (path to the .pub file)" "$2"; return; fi
  echo "Keys in 1Password:"
  for i in "${!OP_KEYS[@]}"; do
    read -r key_type key_data name <<< "${OP_KEYS[i]}"
    echo "  $((i + 1))) $name ($key_type)"
  done
  while true; do
    read -r -p "$1 (number): " answer || return 1
    [[ $answer =~ ^[1-9][0-9]?$ ]] && [ "$answer" -le ${#OP_KEYS[@]} ] && break
  done
  read -r key_type key_data name <<< "${OP_KEYS[answer - 1]}"
  printf -v "$2" 'key::%s %s' "$key_type" "$key_data"
}

# Writes ~/.config/git/local (and github.local on a work machine) if there is none yet.
# Never touches existing files.
setup_git_identity() {
  local dir="$HOME/.config/git" kind="" email work_key personal_key host tmp url
  if [ -e "$dir/local" ] || [ -e "$dir/github.local" ]; then
    echo "[*] Keeping the existing git identity in $dir"
    return 0
  fi
  while [[ $kind != work && $kind != personal && $kind != skip ]]; do
    read -r -p "Git identity: is this a work or personal machine? (work/personal/skip) " kind || return 1
  done
  if [ "$kind" = skip ]; then
    echo "Skipped. Signed commits need a signing key in $dir/local, see the README."
    return 0
  fi

  OP_KEYS=()
  if has_part 1password; then
    mapfile -t OP_KEYS < <(ssh-add.exe -L 2>/dev/null </dev/null | tr -d '\r' | grep -E '^(ssh|ecdsa|sk)-')
    if [ ${#OP_KEYS[@]} -eq 0 ]; then
      echo "Found no keys in 1Password. On Windows, unlock it and turn on its SSH agent (Settings > Developer), then rerun." >&2
      return 1
    fi
  elif compgen -G "$HOME/.ssh/*.pub" >/dev/null; then
    echo "Public keys in ~/.ssh:"
    printf '  %s\n' "$HOME"/.ssh/*.pub
  fi
  if [ "$kind" = work ]; then
    ask_value "Work email" email
    ask_key "Work signing key" work_key
    read -r -p "Work Git host to reach over SSH, e.g. gitlab.example.com (empty for none): " host || return 1
  fi
  ask_key "Personal signing key" personal_key

  # Written to a temporary folder first, so an interrupted run leaves no half a config
  mkdir -p "$dir"
  tmp=$(mktemp -d)
  if [ "$kind" = personal ]; then
    git config --file "$tmp/local" user.signingkey "$personal_key"
  else
    git config --file "$tmp/local" user.email "$email"
    git config --file "$tmp/local" user.signingkey "$work_key"
    if [ -n "$host" ]; then
      git config --file "$tmp/local" "url.git@$host:.insteadOf" "https://$host/"
    fi
    # Repos with a GitHub remote keep the personal identity
    for url in 'git@github.com:*/**' 'ssh://git@github.com/**' 'https://github.com/**'; do
      git config --file "$tmp/local" "includeIf.hasconfig:remote.*.url:$url.path" github.local
    done
    git config --file "$tmp/github.local" include.path github
    git config --file "$tmp/github.local" user.signingkey "$personal_key"
    mv "$tmp/github.local" "$dir/github.local"
  fi
  mv "$tmp/local" "$dir/local"
  rmdir "$tmp"
  echo "[*] Wrote the $kind git identity to $dir/local"
}
