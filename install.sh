#!/bin/bash

set -euo pipefail

# Cloned over SSH: set up a GitHub SSH key first (see README)
DOTFILES_REPO="git@github.com:richardoberkofler/dotfiles.git"
DOTFILES_DIR="$HOME/dotfiles/"

NO_PULL=false
CONFIGURE=false
for arg in "$@"; do
  if [ "$arg" == "--no-pull" ]; then
    NO_PULL=true
  elif [ "$arg" == "--configure" ]; then
    CONFIGURE=true # ask again which parts this machine gets
  fi
done

if [ "$NO_PULL" = true ]; then
  echo "[*] Skipping clone/pull"
elif [ -z "${CI:-}" ]; then
  echo "[*] Cloning dotfiles..."
  if [ ! -d "$DOTFILES_DIR" ]; then
    # `ssh -T` exits 1 even on success, so check GitHub's greeting instead
    github_access() { [[ $("$1" -o BatchMode=yes -T git@github.com 2>&1 </dev/null) == *"successfully authenticated"* ]]; }
    if [ -n "${WSL_DISTRO_NAME:-}" ] && github_access ssh.exe; then
      export GIT_SSH_COMMAND=ssh.exe # the key is in 1Password on Windows
    elif ! github_access ssh; then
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
    exec "$DOTFILES_DIR/install.sh" --no-pull "$@"
  fi
else
  echo "[*] CI detected, skipping clone/pull."
fi

cd "$DOTFILES_DIR"

# Ask first, so the rest runs unattended. Without a terminal, or in CI, nothing is asked.
source setup/select.sh
source setup/vscode.sh
source setup/windows.sh
ASK=false
if [ -t 0 ] && [ -z "${CI:-}" ]; then ASK=true; fi
choose_parts "$ASK" "$CONFIGURE"
if has_part git; then
  # A real directory, so that stow links the files in it and the machine's own git config
  # stays out of the repo
  mkdir -p "$HOME/.config/git"
  if [ "$ASK" = true ]; then setup_git_identity; fi
fi

if has_part windows && [ "$ASK" = true ]; then ask_wsl_folder "$CONFIGURE"; fi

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

# windows_terminal/ isn't stowed: setup/windows.sh merges it into the settings on Windows.
# Always linked: mise lists the tools every machine gets, dotfiles is the `dotfiles` command.
STOW_PACKAGES=(mise dotfiles)
for part in "${PARTS[@]}"; do
  if [ "$part" = windows ]; then continue; fi # not linked: see setup/windows.sh
  if has_part "$part"; then
    STOW_PACKAGES+=("$part")
    continue
  fi
  # Not selected: remove its links, but leave installed programs alone
  stow -D "$part"
  leftovers=$(git ls-files --others --directory -- "$part")
  if [ -n "$leftovers" ]; then
    echo "Apps wrote these files into $DOTFILES_DIR through old links; move or delete them:"
    echo "$leftovers"
  fi
done

# Make sure ~/.claude is a real directory so stow links only settings.json
# instead of symlinking the whole ~/.claude (sessions, cache, ...) into the repo
if has_part claude; then mkdir -p "$HOME/.claude"; fi

# A real directory, so that each part links its own tool list into it
mkdir -p "$HOME/.config/mise/conf.d"

# Real directories, so that only the files in them are linked
mkdir -p "$HOME/.local/bin"
if has_part 1password; then mkdir -p "$HOME/.config/git"; fi
if has_part tmux; then mkdir -p "$HOME/.config/tmux"; fi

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

source setup/mise.sh
source setup/plugins.sh
update_plugins
if has_part claude; then source setup/claude-sandbox.sh; fi
if has_part vscode; then setup_vscode_linux; fi

if has_part windows; then setup_windows_side; fi

# The Claude Code sandbox hides session sockets by fixed path (settings.json
# can't expand variables); with another uid those rules would protect nothing.
if has_part claude && [ "$(id -u)" != "1000" ]; then
  echo "WARNING: uid is $(id -u), but claude/.claude/settings.json hides sockets under /run/user/1000." >&2
  echo "         Change those sandbox.filesystem.denyRead paths to /run/user/$(id -u)." >&2
fi

echo '[*] Done. Restart your terminal.'
