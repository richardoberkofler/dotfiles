#!/bin/bash
# Run by CI: setup/windows.sh against a fake Windows profile, with stand-ins for cmd.exe and wslpath.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
fail() { echo "FAIL: $*" >&2; exit 1; }
expect() { [[ $2 == "$3" ]] || fail "$1: expected '$3', got '$2'"; }

root=$(mktemp -d)
export HOME="$root/linux" FAKE_C="$root/c" FAKE_D="$root/d" PATH="$root/bin:$PATH"
mkdir -p "$HOME" "$FAKE_C/Users/me" "$FAKE_D" "$root/bin"
cat > "$root/bin/cmd.exe" <<'S'
#!/bin/bash
case "$*" in
  *%USERPROFILE%*) printf 'C:\\Users\\me\r\n' ;;
  *%LOCALAPPDATA%*) printf 'C:\\Users\\me\\AppData\\Local\r\n' ;;
  *%APPDATA%*) printf 'C:\\Users\\me\\AppData\\Roaming\r\n' ;;
  *%PROGRAMFILES%*) printf 'C:\\Program Files\r\n' ;;
  "/d /c code.cmd --list-extensions") [ -f code.cmd ] && printf 'EditorConfig.EditorConfig\r\nown.extension\r\n' ;;
  "/d /c code.cmd "*) [ -f code.cmd ] && echo "$*" >> "$HOME/code-calls" ;;
esac
S
cat > "$root/bin/wslpath" <<'S'
#!/bin/bash
path=${2//\\//}
case "$path" in
  C:*) echo "$FAKE_C${path#C:}" ;;
  D:*) echo "$FAKE_D${path#D:}" ;;
  *) echo "/nonexistent" ;;
esac
S
chmod +x "$root"/bin/*
win="$FAKE_C/Users/me"
terminal="$win/AppData/Local/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState"
code="$win/AppData/Roaming/Code"
run() { (cd "$repo" && bash -c 'set -euo pipefail; source setup/vscode.sh; source setup/windows.sh; has_part() { [ "$1" != "${WITHOUT:-}" ]; }; "$@"' _ "$@"); }
q() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1],encoding="utf-8")); print(eval(sys.argv[2]))' "$1" "$2"; }

echo "[*] Nothing installed on Windows yet"
out=$(run setup_windows_side)
[[ $out == *"Open Windows Terminal once"* && $out == *"VS Code not found"* ]] || fail "no hints: $out"

echo "[*] Settings are merged"
mkdir -p "$terminal" "$code/User"
cat > "$terminal/settings.json" <<'S'
// a comment
{
  "defaultProfile": "{mine}", "copyOnSelect": true, "onlyHere": "http://x//y",
  "profiles": {"defaults": {"bellStyle": "none", "opacity": 10}, "list": [
    {"guid": "{mine}", "name": "Ubuntu"},
    {"guid": "{c79db05d-2948-4a3a-ac35-67b91885b593}", "name": "PowerShell", "elevate": true}, /* trailing */
  ]},
  "schemes": [{"name": "Own"}],
  "keybindings": [{"id": "Own.key", "keys": "ctrl+alt+x"}, {"id": "Old", "keys": "ctrl+c"}],
}
S
printf '\xef\xbb\xbf{\r\n  "python.defaultInterpreterPath": "C:\\\\py.exe", // mine\r\n  "editor.fontSize": 99,\r\n}\r\n' > "$code/User/settings.json"
cp "$terminal/settings.json" "$root/before.json"
run setup_windows_side
t="$terminal/settings.json"
expect "default profile this machine lacks" "$(q "$t" 'd["defaultProfile"]')" "{mine}"
expect "repo setting" "$(q "$t" 'd["copyOnSelect"], d["profiles"]["defaults"]["opacity"]')" "(False, 95)"
expect "own settings" "$(q "$t" 'd["onlyHere"], d["profiles"]["defaults"]["bellStyle"]')" "('http://x//y', 'none')"
expect "profiles" "$(q "$t" '[(p["name"], p.get("elevate"), p.get("tabColor")) for p in d["profiles"]["list"]]')" \
  "[('Ubuntu', None, None), ('PowerShell', True, '#012456')]"
expect "schemes" "$(q "$t" '[s["name"] for s in d["schemes"]]')" "['Own', 'One Half Dark (BG adjusted)']"
expect "key bindings" "$(q "$t" '[k["id"] for k in d["keybindings"] if k["keys"] in ("ctrl+alt+x", "ctrl+c")]')" \
  "['Own.key', 'User.copy.644BA8F2']"
v="$code/User/settings.json"
expect "VS Code" "$(q "$v" 'd["python.defaultInterpreterPath"], d["editor.fontSize"]')" "('C:\\\\py.exe', 14)"
[[ $(q "$v" '"ms-python.python" in d["remote.defaultExtensionsIfInstalledLocally"]') == True ]] || fail "no extensions for WSL"
cmp "$root/before.json" "$terminal"/settings.json.*.bak || fail "the backup differs from the original"

echo "[*] A rerun changes nothing"
sum=$(cat "$t" "$v" | sha256sum)
run setup_windows_side >/dev/null
expect "rerun" "$(cat "$t" "$v" | sha256sum)" "$sum"
expect "backups" "$(find "$win" -name '*.bak' | wc -l)" 2

echo "[*] VS Code extensions"
[ ! -e "$HOME/code-calls" ] || fail "extensions were installed without VS Code"
for bin in "$FAKE_C/Program Files" "$win/AppData/Local/Programs"; do
  mkdir -p "$bin/Microsoft VS Code/bin"
  touch "$bin/Microsoft VS Code/bin/code.cmd"
  rm -f "$HOME/code-calls"
  WITHOUT=claude run setup_windows_side >/dev/null
  calls=$(cat "$HOME/code-calls")
  [[ $calls == *"--install-extension ms-python.python"* ]] || fail "missing extensions weren't installed: $calls"
  [[ $calls != *editorconfig* ]] || fail "an installed extension was installed again"
  [[ $calls != *anthropic* ]] || fail "the Claude extension was installed without the claude part"
done

echo "[*] Broken settings are left alone"
echo '{ "a": ' > "$t"
run setup_windows_side >/dev/null 2>&1
expect "broken file" "$(cat "$t")" '{ "a": '

echo "[*] .wslconfig"
[ ! -e "$win/.wslconfig" ] || fail ".wslconfig was written without a folder"
printf '%s\n' 'WSL' 'D:\WSL\' | run ask_wsl_folder false >/dev/null
run ask_wsl_folder false </dev/null || fail "asked again"
run setup_windows_side >/dev/null 2>&1
expect ".wslconfig" "$(cat "$win/.wslconfig")" '[general]
distributionInstallPath=D:\\WSL

[wsl2]
swapFile=D:\\WSL\\swap.vhdx'
[ -d "$FAKE_D/WSL" ] || fail "D:\\WSL wasn't created"
echo '[wsl2]' > "$win/.wslconfig"
out=$(run setup_windows_side 2>/dev/null)
expect "existing .wslconfig" "$(cat "$win/.wslconfig")" '[wsl2]'
[[ $out == *'distributionInstallPath=D:\\WSL'* ]] || fail "no hint for the existing .wslconfig"

echo "[*] Without interop it is skipped"
printf '#!/bin/bash\nexit 1\n' > "$root/bin/cmd.exe"
run setup_windows_side 2>&1 | grep -q Skipped || fail "no message without interop"
echo "[*] All checks passed"
