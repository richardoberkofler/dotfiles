#! /bin/bash
# The Windows side of WSL: Windows Terminal, VS Code and .wslconfig. Sourced by install.sh.

WSL_DISK_FILE="$HOME/.config/dotfiles/wsl-folder"

# Prints a folder of the Windows user as a Linux path, e.g. windows_dir LOCALAPPDATA
windows_dir() {
  local cmd value
  cmd=$(command -v cmd.exe || wslpath 'C:\Windows\System32\cmd.exe') || return 1
  # From a Windows folder: cmd.exe complains when started in a Linux one
  value=$(cd "$(dirname "$cmd")" && "$cmd" /d /c "echo %$1%" 2>/dev/null | tr -d '\r\n') || return 1
  [[ $value == ?:\\* ]] || return 1
  wslpath -u "$value"
}

# Asks once where new distros and the swap file go. An empty answer leaves Windows' defaults.
ask_wsl_folder() {
  local folder
  [ -f "$WSL_DISK_FILE" ] && [ "$1" = false ] && return 0
  while true; do
    read -r -p 'Windows folder for new WSL distros and the swap file, e.g. D:\WSL (empty: leave as is): ' folder || return 1
    [[ -z $folder || $folder =~ ^[A-Za-z]:\\[^\"]+$ ]] && break
    echo 'Enter a full Windows path such as D:\WSL.'
  done
  mkdir -p "$(dirname "$WSL_DISK_FILE")"
  printf '%s\n' "${folder%\\}" > "$WSL_DISK_FILE"
}

# write_wslconfig <Windows home>: creates .wslconfig, but never changes an existing one
write_wslconfig() {
  local config="$1/.wslconfig" folder="" escaped content
  if [ -f "$WSL_DISK_FILE" ]; then folder=$(cat "$WSL_DISK_FILE"); fi
  if [ -z "$folder" ]; then return 0; fi
  escaped=${folder//\\/\\\\}
  content="[general]
distributionInstallPath=$escaped

[wsl2]
swapFile=$escaped\\\\swap.vhdx"
  if [ -e "$config" ]; then
    if ! grep -qF "distributionInstallPath=$escaped" "$config"; then
      echo "Kept your existing $config. To use $folder, add:"
      echo "$content"
    fi
    return 0
  fi
  if ! mkdir -p "$(wslpath -u "$folder")"; then
    echo "WARNING: can't create $folder, so .wslconfig wasn't written." >&2
    return 0
  fi
  printf '%s\n' "$content" > "$config"
  echo "Wrote $config. It applies after 'wsl --shutdown' in PowerShell, which stops all distros."
}

# Runs VS Code's CLI on Windows. Not through its `code` script, which would act on WSL instead.
windows_code() { (cd "$VSCODE_BIN" && "$(command -v cmd.exe || wslpath 'C:\Windows\System32\cmd.exe')" /d /c code.cmd "$@"); }

setup_windows_extensions() {
  local program_files
  VSCODE_BIN="$1/Programs/Microsoft VS Code/bin"
  if [ ! -f "$VSCODE_BIN/code.cmd" ]; then
    program_files=$(windows_dir PROGRAMFILES) || return 0
    VSCODE_BIN="$program_files/Microsoft VS Code/bin"
  fi
  # windows.py already says so when VS Code isn't there
  if [ -f "$VSCODE_BIN/code.cmd" ]; then install_vscode_extensions "$(vscode_extensions)" windows_code; fi
}

setup_windows_side() {
  local home local_appdata roaming
  echo "[*] Setting up the Windows side ..."
  if ! home=$(windows_dir USERPROFILE) || ! local_appdata=$(windows_dir LOCALAPPDATA) ||
    ! roaming=$(windows_dir APPDATA); then
    echo "WARNING: can't reach Windows from here (is WSL interop on?). Skipped its settings." >&2
    return 0
  fi
  python3 setup/windows.py . "$local_appdata" "$roaming" "$(vscode_extensions wsl)"
  setup_windows_extensions "$local_appdata"
  write_wslconfig "$home"
}
