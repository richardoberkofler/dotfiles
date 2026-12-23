#! /bin/bash

echo "[*] Running Arch Linux setup..."

# An install.sh from before the parts selection, still running after its own `git pull`
declare -F has_part >/dev/null || has_part() { return 0; }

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

parts_packages=()
if has_part zshrc; then parts_packages+=(zsh fzf eza zoxide direnv); fi
if has_part git; then parts_packages+=(git-delta); fi
if has_part tmux; then parts_packages+=(tmux fzf); fi
if has_part starship; then parts_packages+=(starship); fi
if has_part atuin; then parts_packages+=(atuin); fi
if has_part lazygit; then parts_packages+=(lazygit git-delta); fi
# Required by the Claude Code sandbox
if has_part claude; then parts_packages+=(bubblewrap socat); fi

# -Syu (full upgrade) is deliberate: Arch doesn't support installing on a partially upgraded system.
sudo pacman -Syu --noconfirm --needed git curl unzip base-devel htop stow \
  ripgrep jq playerctl cloc glab github-cli bat fd tealdeer \
  python-pip python-setuptools python-wheel python-build \
  "${parts_packages[@]}"

if ! command -v yay &>/dev/null; then
  echo "Installing yay (AUR helper)..."
  git clone https://aur.archlinux.org/yay.git /tmp/yay
  (cd /tmp/yay && makepkg -si --noconfirm)
fi

# pipx's ~/.local/bin is on PATH via zshrc/.zshrc (no `pipx ensurepath`, which edits it)
yay -S --needed --noconfirm python-pipx

if grep -qEi "(Microsoft|WSL)" /proc/version >/dev/null 2>&1; then
    export DISPLAY=:0
fi
