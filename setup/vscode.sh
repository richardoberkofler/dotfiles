#! /bin/bash
# Installs the VS Code extensions in setup/vscode-extensions.txt. Sourced by install.sh.

# vscode_extensions [mark]: the extensions for this machine, or only those marked `wsl` or `windows`
vscode_extensions() {
  local id mark
  while read -r id mark; do
    [[ -z $id || $id == \#* ]] && continue
    [[ $id == anthropic.* ]] && ! has_part claude && continue
    [[ -n ${1:-} && $mark != "$1" ]] && continue
    echo "$id"
  done < setup/vscode-extensions.txt
}

# install_vscode_extensions <extensions> <command that runs VS Code's CLI...>
install_vscode_extensions() {
  local wanted=$1 installed id args=()
  shift
  if ! installed=$("$@" --list-extensions 2>/dev/null </dev/null | tr -d '\r'); then
    echo "WARNING: can't list VS Code's extensions, so none were installed." >&2
    return 0
  fi
  for id in $wanted; do
    grep -qixF "$id" <<<"$installed" || args+=(--install-extension "$id")
  done
  if [ ${#args[@]} -eq 0 ]; then echo "[*] VS Code has all its extensions."; return 0; fi
  echo "[*] Installing $((${#args[@]} / 2)) VS Code extensions..."
  "$@" "${args[@]}" </dev/null || echo "WARNING: some VS Code extensions weren't installed." >&2
}

# VS Code on native Linux. Under WSL it runs on Windows: see setup/windows.sh.
setup_vscode_linux() {
  if [ -n "${WSL_DISTRO_NAME:-}" ]; then return 0; fi
  if ! command -v code >/dev/null; then
    echo "VS Code isn't installed, so its extensions were skipped. Install it, then run: dotfiles update"
    return 0
  fi
  install_vscode_extensions "$(vscode_extensions | grep -vxF "$(vscode_extensions windows)")" code
}
