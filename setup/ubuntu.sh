#! /bin/bash

echo "[*] Running Ubuntu setup..."

# An install.sh from before the parts selection, still running after its own `git pull`
declare -F has_part >/dev/null || has_part() { return 0; }

# Never stop for questions (tzdata and friends), also in minimal images and CI
apt_install() {
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

# No `apt-get upgrade` here: rerunning the installer shouldn't upgrade the whole system
sudo apt-get update

apt_install locales
sudo sed -i '/^#en_US.UTF-8 UTF-8/s/^#//' /etc/locale.gen
if [ -n "${CI:-}" ]; then
  sudo locale-gen
  echo "CI detected, skipping localectl set-locale."
else
  sudo sed -i '/^#de_AT.UTF-8 UTF-8/s/^#//' /etc/locale.gen
  sudo locale-gen
  sudo localectl set-locale LANG=de_AT.UTF-8
fi

parts_packages=()
if has_part zshrc; then parts_packages+=(zsh fzf eza zoxide direnv); fi
if has_part git; then parts_packages+=(git-delta); fi
if has_part tmux; then parts_packages+=(tmux fzf wl-clipboard); fi
if has_part starship; then parts_packages+=(fontconfig); fi
if has_part lazygit; then parts_packages+=(git-delta); fi
# .NET needs ICU, and the runtime package's name changes with each Ubuntu release
if has_part dotnet; then parts_packages+=(libicu-dev); fi
if has_part windows; then parts_packages+=(python3); fi
# Required by the Claude Code sandbox
if has_part claude; then parts_packages+=(bubblewrap socat); fi

apt_install git curl unzip build-essential htop ripgrep stow cloc jq bat fd-find tealdeer \
  "${parts_packages[@]}"

# GitHub CLI from GitHub's apt repository (Ubuntu's package is years behind)
if ! command -v gh &>/dev/null; then
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg |
    sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
  sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" |
    sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update
  apt_install gh
fi

# Install JetBrainsMono Nerd Font (needed for starship icons)
if has_part starship && ! fc-list | grep -qi "JetBrainsMono Nerd Font"; then
  mkdir -p "$HOME/.local/share/fonts/JetBrainsMono"
  curl -fsSL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz | \
    tar -xJ -C "$HOME/.local/share/fonts/JetBrainsMono" --wildcards '*.ttf'
  fc-cache -f
fi

# Use the Nerd Font in Ptyxis (default Ubuntu terminal), if present
if has_part starship && gsettings list-schemas 2>/dev/null | grep -qx org.gnome.Ptyxis; then
  gsettings set org.gnome.Ptyxis use-system-font false
  gsettings set org.gnome.Ptyxis font-name 'JetBrainsMono Nerd Font Mono 11'
fi

if grep -qEi "(Microsoft|WSL)" /proc/version >/dev/null 2>&1; then
    export DISPLAY=:0
fi
