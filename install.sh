#!/bin/bash

set -euo pipefail

# Customize this with your GitHub URL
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
elif [ "$(uname)" == "Darwin" ]; then
  source setup/macos.sh
fi

source setup/common.sh

echo "[*] Stowing dotfiles ..."

STOW_PACKAGES=(atuin claude git lazygit nix starship tmux zshrc)

# Make sure ~/.claude is a real directory so stow links only settings.json
# instead of symlinking the whole ~/.claude (sessions, cache, ...) into the repo
mkdir -p "$HOME/.claude"

# Installers (atuin, uv, ...) may create regular files that block stow; back them up
for pkg in "${STOW_PACKAGES[@]}"; do
  while IFS= read -r -d '' f; do
    target="$HOME/${f#"$pkg"/}"
    if [ -e "$target" ] && [ ! -L "$target" ] && [ ! -d "$target" ]; then
      echo "Backing up $target -> $target.bak"
      mv "$target" "$target.bak"
    fi
  done < <(find "$pkg" -type f -print0)
done

stow -R "${STOW_PACKAGES[@]}"

echo "[*] Done. Restart your terminal or run: `exec zsh`"
