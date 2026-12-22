#! /bin/bash

echo "[*] Running Ubuntu setup..."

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

# bubblewrap + socat: required by the Claude Code sandbox
apt_install git zsh tmux curl unzip build-essential fzf eza zoxide htop \
  ripgrep cloc wl-clipboard jq direnv bubblewrap socat fontconfig \
  git-delta bat fd-find tealdeer

# Packaged since Ubuntu 25.04; older releases (e.g. WSL on 24.04) use the fallbacks below
for pkg in atuin glab; do
  if apt-cache show "$pkg" >/dev/null 2>&1; then
    apt_install "$pkg"
  fi
done

# lazygit from the release binary: apt's version (0.57) predates the
# `diffRenderers` key used in home/dot_config/lazygit/config.yml
if ! command -v lazygit &>/dev/null; then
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

# chezmoi (links the configs) isn't in apt. Pinned; to update, change version and checksums.
chezmoi_version=2.74.2
if ! command -v chezmoi &>/dev/null && [ ! -x "$HOME/.local/bin/chezmoi" ]; then
  case "$(uname -m)" in
    aarch64 | arm64) chezmoi_arch=arm64 chezmoi_sha256=bb1521dd02aff3967d61937213110e79ddd6e181e0856cf51e80dba01fda245f ;;
    *) chezmoi_arch=amd64 chezmoi_sha256=5f2024119a1860f18f2243b892dd43a79f0fefe2ebef9786ee143f4d5fd69ccb ;;
  esac
  chezmoi_tmp=$(mktemp -d)
  curl -fsSLo "$chezmoi_tmp/chezmoi.tar.gz" \
    "https://github.com/twpayne/chezmoi/releases/download/v${chezmoi_version}/chezmoi_${chezmoi_version}_linux_${chezmoi_arch}.tar.gz"
  echo "$chezmoi_sha256  $chezmoi_tmp/chezmoi.tar.gz" | sha256sum -c -
  tar xf "$chezmoi_tmp/chezmoi.tar.gz" -C "$chezmoi_tmp" chezmoi
  install -D -t "$HOME/.local/bin" "$chezmoi_tmp/chezmoi"
  rm -rf "$chezmoi_tmp"
fi

if ! command -v atuin &>/dev/null; then
  # Installs to ~/.atuin/bin; PATH is set in home/dot_zshrc, not by the installer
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
# configured in home/dot_config/starship.toml (e.g. [cpp])
# Into ~/.local/bin (on PATH via home/dot_zshrc), so the installer needs no sudo of its own
if ! command -v starship &>/dev/null && [ ! -x "$HOME/.local/bin/starship" ]; then
  mkdir -p "$HOME/.local/bin"
  curl -sS https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin"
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
