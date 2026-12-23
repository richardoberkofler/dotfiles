#! /bin/bash
# Installs the pinned tools listed in the linked mise configs (~/.config/mise).
# Sourced by install.sh after stow, because the links decide which tools this machine gets.

# mise itself is pinned too; a rerun moves it to this version
MISE_PIN=2026.12.15

if [ "$("$HOME/.local/bin/mise" --version 2>/dev/null | cut -d' ' -f1)" != "$MISE_PIN" ]; then
  echo "[*] Installing mise $MISE_PIN..."
  curl -fsSL https://mise.run | MISE_VERSION="v$MISE_PIN" MISE_INSTALL_PATH="$HOME/.local/bin/mise" sh
fi

echo "[*] Installing the tools pinned in ~/.config/mise..."
# From $HOME, so that only the global configs count
(cd "$HOME" && "$HOME/.local/bin/mise" install --yes)
