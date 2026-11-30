#! /bin/bash

echo "[*] Running Ubuntu setup..."

if [ -n "${CI:-}" ]; then
  sudo sed -i '/^#en_US.UTF-8 UTF-8/s/^#//' /etc/locale.gen
  sudo locale-gen
  echo "CI detected, skipping localectl set-locale."
else
  sudo sed -i '/^#en_US.UTF-8 UTF-8/s/^#//' /etc/locale.gen
  sudo sed -i '/^#de_AT.UTF-8 UTF-8/s/^#//' /etc/locale.gen
  sudo locale-gen
  sudo localectl set-locale LANG=de_AT.UTF-8
fi

sudo apt-get update
sudo apt-get upgrade -y
# bubblewrap + socat: required by the Claude Code sandbox
sudo apt-get install -y git zsh tmux curl unzip build-essential fzf eza zoxide neovim htop \
  ripgrep stow cloc wl-clipboard jq direnv bubblewrap socat fontconfig \
  git-delta bat fd-find tealdeer

# Packaged since Ubuntu 25.04; older releases (e.g. WSL on 24.04) use the fallbacks below
for pkg in atuin glab; do
  if apt-cache show "$pkg" >/dev/null 2>&1; then
    sudo apt-get install -y "$pkg"
  fi
done

# lazygit from the release binary: apt's version (0.57) predates the
# `diffRenderers` key used in lazygit/.config/lazygit/config.yml
if ! command -v lazygit &>/dev/null; then
  case "$(uname -m)" in
    aarch64 | arm64) lazygit_arch=arm64 ;;
    *) lazygit_arch=x86_64 ;;
  esac
  lazygit_version=$(curl -fsSL "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" | grep -Po '"tag_name": *"v\K[^"]*')
  lazygit_tmp=$(mktemp -d)
  curl -fsSLo "$lazygit_tmp/lazygit.tar.gz" \
    "https://github.com/jesseduffield/lazygit/releases/download/v${lazygit_version}/lazygit_${lazygit_version}_Linux_${lazygit_arch}.tar.gz"
  tar xf "$lazygit_tmp/lazygit.tar.gz" -C "$lazygit_tmp" lazygit
  sudo install "$lazygit_tmp/lazygit" -D -t /usr/local/bin/
  rm -rf "$lazygit_tmp"
fi

if ! command -v atuin &>/dev/null; then
  # Installs to ~/.atuin/bin; PATH is set in zshrc/.zshrc, not by the installer
  curl --proto '=https' --tlsv1.2 -LsSf https://github.com/atuinsh/atuin/releases/latest/download/atuin-installer.sh |
    ATUIN_NO_MODIFY_PATH=1 sh
fi

# GitHub CLI from GitHub's apt repository (Ubuntu's package is years behind)
if ! command -v gh &>/dev/null; then
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg |
    sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
  sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" |
    sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update
  sudo apt-get install -y gh
fi

if ! command -v glab &>/dev/null; then
  echo "glab is not packaged for this Ubuntu release; install it from https://gitlab.com/gitlab-org/cli/-/releases"
fi

# Install starship
if ! command -v starship &>/dev/null; then
  curl -sS https://starship.rs/install.sh | sh -s -- -y
fi

# Install JetBrainsMono Nerd Font (needed for starship icons)
if ! fc-list | grep -qi "JetBrainsMono Nerd Font"; then
  mkdir -p "$HOME/.local/share/fonts/JetBrainsMono"
  curl -fsSL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz | \
    tar -xJ -C "$HOME/.local/share/fonts/JetBrainsMono" --wildcards '*.ttf'
  fc-cache -f
fi

# Use the Nerd Font in Ptyxis (default Ubuntu terminal), if present
if gsettings list-schemas 2>/dev/null | grep -qx org.gnome.Ptyxis; then
  gsettings set org.gnome.Ptyxis use-system-font false
  gsettings set org.gnome.Ptyxis font-name 'JetBrainsMono Nerd Font Mono 11'
fi

if grep -qEi "(Microsoft|WSL)" /proc/version >/dev/null 2>&1; then
    export DISPLAY=:0
fi
