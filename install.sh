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
    # The pull may have changed this script: continue with the new version
    exec "$DOTFILES_DIR/install.sh" --no-pull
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

export PATH="$HOME/.local/bin:$PATH"
repo=$(pwd -P)

# Machines set up before the move to chezmoi have GNU Stow links into the old package folders.
# Remove them. Where stow linked a whole folder, apps wrote their own files into the repo:
# move those to the real folder in $HOME.
old_packages='atuin|claude|git|lazygit|starship|tmux|vscode|zshrc'
while IFS= read -r -d '' link; do
  target=$(readlink -m "$link")
  [[ $target =~ ^"$repo"/($old_packages)/ ]] || continue
  echo "Removing old stow link $link"
  rm "$link"
  if [ -d "$target" ]; then
    mkdir -p "$link"
    # An old checkout's own configs are gone by now; everything left here is untracked
    find "$target" -mindepth 1 -maxdepth 1 -exec mv -n -t "$link" {} +
    find "$target" -maxdepth 0 -empty -delete
  fi
done < <(
  find "$HOME" -maxdepth 1 -type l -print0
  for d in "$HOME/.config" "$HOME/.claude"; do
    if [ -e "$d" ] || [ -L "$d" ]; then find "$d" -maxdepth 4 -type l -print0; fi
  done
)
# What's left of the old package folders is empty directories
for d in atuin claude git lazygit starship tmux vscode zshrc; do
  if [ -d "$repo/$d" ]; then find "$repo/$d" -type d -empty -delete; fi
done

echo "[*] Linking configs with chezmoi ..."
chezmoi init --source "$repo"

# Installers (atuin, uv, ...) may create regular files where a link belongs; back them up
while IFS= read -r target; do
  if [ -f "$target" ] && [ ! -L "$target" ]; then
    echo "Backing up $target -> $target.bak"
    mv "$target" "$target.bak"
  fi
done < <(chezmoi managed --include=files,symlinks --path-style=absolute)

# --force: don't ask about links that changed; regular files were backed up above
chezmoi apply --force

# The Claude Code sandbox hides session sockets by fixed path (settings.json
# can't expand variables); with another uid those rules would protect nothing.
if [ "$(id -u)" != "1000" ]; then
  echo "WARNING: uid is $(id -u), but home/dot_claude/settings.json hides sockets under /run/user/1000." >&2
  echo "         Change those sandbox.filesystem.denyRead paths to /run/user/$(id -u)." >&2
fi

echo '[*] Done. Restart your terminal or run: exec zsh'
