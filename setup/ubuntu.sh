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
# Required by the Claude Code sandbox
if has_part claude; then parts_packages+=(bubblewrap socat); fi

apt_install git curl unzip build-essential htop ripgrep stow cloc jq bat fd-find tealdeer \
  "${parts_packages[@]}"

# Packaged since Ubuntu 25.04; older releases (e.g. WSL on 24.04) use the fallbacks below
for pkg in atuin glab; do
  if [ "$pkg" = atuin ] && ! has_part atuin; then continue; fi
  if apt-cache show "$pkg" >/dev/null 2>&1; then
    apt_install "$pkg"
  fi
done

# lazygit from the release binary: apt's version (0.57) predates the
# `diffRenderers` key used in lazygit/.config/lazygit/config.yml
if has_part lazygit && ! command -v lazygit &>/dev/null; then
  case "$(uname -m)" in
    aarch64 | arm64) lazygit_arch=arm64 ;;
    *) lazygit_arch=x86_64 ;;
  esac
  # The /latest redirect names the version; unlike api.github.com it has no rate limit
  lazygit_url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/jesseduffield/lazygit/releases/latest)
  lazygit_version=${lazygit_url##*/v}
  lazygit_tmp=$(mktemp -d)
  curl -fsSLo "$lazygit_tmp/lazygit.tar.gz" \
    "https://github.com/jesseduffield/lazygit/releases/download/v${lazygit_version}/lazygit_${lazygit_version}_Linux_${lazygit_arch}.tar.gz"
  tar xf "$lazygit_tmp/lazygit.tar.gz" -C "$lazygit_tmp" lazygit
  sudo install "$lazygit_tmp/lazygit" -D -t /usr/local/bin/
  rm -rf "$lazygit_tmp"
fi

if has_part atuin && ! command -v atuin &>/dev/null; then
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
  apt_install gh
fi

if ! command -v glab &>/dev/null; then
  echo "glab is not packaged for this Ubuntu release; install it from https://gitlab.com/gitlab-org/cli/-/releases"
fi

# starship from its installer: apt's version (1.22) doesn't know all modules
# configured in starship/.config/starship.toml (e.g. [cpp])
# Into ~/.local/bin (on PATH via zshrc/.zshrc), so the installer needs no sudo of its own
if has_part starship && ! command -v starship &>/dev/null && [ ! -x "$HOME/.local/bin/starship" ]; then
  mkdir -p "$HOME/.local/bin"
  curl -sS https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin"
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
