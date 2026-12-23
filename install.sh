#!/bin/bash

set -euo pipefail

# Cloned over SSH: set up a GitHub SSH key first (see README)
DOTFILES_REPO="git@github.com:richardoberkofler/dotfiles.git"
DOTFILES_DIR="$HOME/dotfiles/"

NO_PULL=false
for arg in "$@"; do
  if [ "$arg" == "--no-pull" ]; then
    NO_PULL=true
  fi
done

if [ "$NO_PULL" = true ]; then
  echo "[*] Skipping clone/pull"
elif [ -z "${CI:-}" ]; then
  echo "[*] Cloning dotfiles..."
  if [ ! -d "$DOTFILES_DIR" ]; then
    # `ssh -T` exits 1 even on success, so check GitHub's greeting instead
    ssh_greeting=$(ssh -o BatchMode=yes -T git@github.com 2>&1 || true)
    if [[ $ssh_greeting != *"successfully authenticated"* ]]; then
      echo "No SSH access to GitHub. Set up an SSH key first (see README), then rerun." >&2
      exit 1
    fi
    echo "Cloning dotfiles..."
    mkdir -p "$DOTFILES_DIR"
    git clone "$DOTFILES_REPO" "$DOTFILES_DIR"
  elif [ "$NO_PULL" = false ]; then
    echo "Updating dotfiles..."
    git -C "$DOTFILES_DIR" pull
  fi
else
  echo "[*] CI detected, skipping clone/pull."
fi

cd "$DOTFILES_DIR"

# OS-specific setup
if [ -f /etc/arch-release ]; then
  source setup/arch.sh
elif [ -f /etc/debian_version ]; then
  source setup/ubuntu.sh
else
  echo "Unsupported OS: only Arch Linux and Ubuntu (native or WSL) are supported." >&2
  exit 1
fi

source setup/common.sh

echo "[*] Stowing dotfiles ..."

# windows_terminal/ isn't stowed: its settings live on the Windows side
STOW_PACKAGES=(atuin claude git lazygit starship tmux vscode zshrc)

# Make sure ~/.claude is a real directory so stow links only settings.json
# instead of symlinking the whole ~/.claude (sessions, cache, ...) into the repo
mkdir -p "$HOME/.claude"

# Installers (atuin, uv, ...) may create regular files that block stow; back them up
for pkg in "${STOW_PACKAGES[@]}"; do
  while IFS= read -r -d '' f; do
    target="$HOME/${f#"$pkg"/}"
    # Behind a linked folder, the "regular file" is the repo's own: leave it alone
    [[ $(realpath -m "$target") == "$(pwd -P)"/* ]] && continue
    if [ -e "$target" ] && [ ! -L "$target" ] && [ ! -d "$target" ]; then
      echo "Backing up $target -> $target.bak"
      mv "$target" "$target.bak"
    fi
  done < <(find "$pkg" -type f -print0)
done

stow -R "${STOW_PACKAGES[@]}"

# The Claude Code sandbox hides session sockets by fixed path (settings.json
# can't expand variables); with another uid those rules would protect nothing.
if [ "$(id -u)" != "1000" ]; then
  echo "WARNING: uid is $(id -u), but claude/.claude/settings.json hides sockets under /run/user/1000." >&2
  echo "         Change those sandbox.filesystem.denyRead paths to /run/user/$(id -u)." >&2
fi

echo '[*] Done. Restart your terminal or run: exec zsh'
