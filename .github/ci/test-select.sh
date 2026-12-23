#!/bin/bash
# Run by CI: answers the questions in setup/select.sh and checks what they produce.
# shellcheck disable=SC2088
# (the literal ~ is what a user types, and git expands it)
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
fail() { echo "FAIL: $*" >&2; exit 1; }
unset DOTFILES_PARTS WSL_DISTRO_NAME XDG_CONFIG_HOME GIT_CONFIG_GLOBAL

# new_machine: an empty $HOME with the git package linked
new_machine() {
  HOME=$(mktemp -d)
  export HOME
  mkdir -p "$HOME/.config/git"
  for f in config github ignore; do ln -s "$repo/git/.config/git/$f" "$HOME/.config/git/$f"; done
}
# select_parts <ask> <configure>: answers come from stdin, prints the selected parts
select_parts() {
  bash -c 'set -euo pipefail; source "$1/setup/select.sh"; choose_parts "$2" "$3" >&2
           for p in "${PARTS[@]}"; do if has_part "$p"; then printf "%s " "$p"; fi; done' _ "$repo" "$@" 2>/dev/null
}
identity() { bash -c 'set -euo pipefail; source "$1/setup/select.sh"; setup_git_identity' _ "$repo" >/dev/null 2>&1; }
# profile <remote url or "">: the email and signing key git picks
profile() {
  local dir
  dir=$(mktemp -d)
  git init -q "$dir"
  if [ -n "$1" ]; then git -C "$dir" remote add origin "$1"; fi
  echo "$(git -C "$dir" config user.email) $(git -C "$dir" config user.signingkey)"
}
expect() { [[ $2 == "$3" ]] || fail "$1: expected '$3', got '$2'"; }

echo "[*] Parts"
all="zshrc git tmux starship atuin lazygit vscode claude dotnet "
new_machine
expect "no terminal" "$(select_parts false false </dev/null)" "$all"
[ ! -e "$HOME/.config/dotfiles/parts" ] || fail "defaults were saved without asking"
expect "no to claude" "$(printf '\n\n\n\n\n\n\nn\n\n' | select_parts true false)" "${all/claude /}"
expect "saved answers" "$(select_parts true false </dev/null)" "${all/claude /}"
sed -i '/^tmux=/d' "$HOME/.config/dotfiles/parts"
expect "asks only for a new part" "$(echo n | select_parts true false)" "zshrc git starship atuin lazygit vscode dotnet "
expect "--configure keeps answers as defaults" "$(printf '\n\n\n\n\n\n\ny\n\n' | select_parts true true)" "zshrc git starship atuin lazygit vscode claude dotnet "
expect "DOTFILES_PARTS" "$(DOTFILES_PARTS="zshrc git" select_parts false false </dev/null)" "zshrc git "
if DOTFILES_PARTS="zhsrc" select_parts false false </dev/null; then fail "accepted an unknown part"; fi

echo "[*] Work machine"
public=102246582+richardoberkofler@users.noreply.github.com
new_machine
printf '%s\n' work me@work.example '~/.ssh/work.pub' git.work.example '~/.ssh/personal.pub' | identity
for url in "" git@git.work.example:a/b.git https://git.work.example/a/b.git; do
  expect "work, remote '$url'" "$(profile "$url")" "me@work.example ~/.ssh/work.pub"
done
for url in git@github.com:a/b.git ssh://git@github.com/a/b.git https://github.com/a/b.git; do
  expect "work, remote '$url'" "$(profile "$url")" "$public ~/.ssh/personal.pub"
done
expect "work host over SSH" "$(git ls-remote --get-url https://git.work.example/a/b.git)" git@git.work.example:a/b.git

echo "[*] Existing git identity is kept"
before=$(cat "$HOME/.config/git/local")
printf '%s\n' personal '~/.ssh/other.pub' | identity
expect "rerun" "$(cat "$HOME/.config/git/local")" "$before"

echo "[*] Personal machine"
new_machine
printf '%s\n' personal '~/.ssh/personal.pub' | identity
expect "personal, no remote" "$(profile "")" "$public ~/.ssh/personal.pub"

echo "[*] Commits are signed with the selected key"
new_machine
mkdir -p "$HOME/.ssh"
ssh-keygen -q -t ed25519 -N '' -f "$HOME/.ssh/work"
ssh-keygen -q -t ed25519 -N '' -f "$HOME/.ssh/personal"
printf '%s\n' work me@work.example '~/.ssh/work.pub' '' '~/.ssh/personal.pub' | identity
{ echo "me@work.example $(cat "$HOME/.ssh/work.pub")"; echo "$public $(cat "$HOME/.ssh/personal.pub")"; } > "$HOME/signers"
for url in "" git@github.com:a/b.git; do
  dir=$(mktemp -d)
  git init -q "$dir"
  if [ -n "$url" ]; then git -C "$dir" remote add origin "$url"; fi
  git -C "$dir" commit -q --allow-empty -m test
  expect "signature, remote '$url'" \
    "$(git -C "$dir" -c gpg.ssh.allowedSignersFile="$HOME/signers" log -1 --format='%G? %GS')" \
    "G $(git -C "$dir" config user.email)"
done

echo "[*] WSL: keys from 1Password"
new_machine
mkdir -p "$HOME/bin" "$HOME/users/me/AppData/Local/Microsoft/WindowsApps"
ln -s "$repo/1password/.config/git/1password" "$HOME/.config/git/1password"
ln -s "$repo/1password/.local/bin/op-ssh-signer" "$HOME/bin/op-ssh-signer"
for k in work personal; do ssh-keygen -q -t ed25519 -N '' -C "$k key" -f "$HOME/$k"; done
eval "$(ssh-agent -s)" >/dev/null
trap 'ssh-agent -k >/dev/null' EXIT
ssh-add -q "$HOME/work" "$HOME/personal"
# Stand-ins for the Windows programs; the agent plays 1Password's
printf '#!/bin/sh\nssh-add "$@" | sed "s/$/\\r/"\n' > "$HOME/bin/ssh-add.exe"
printf '#!/bin/sh\necho used >> "$HOME/signer-calls"; exec ssh-keygen "$@"\n' \
  > "$HOME/users/me/AppData/Local/Microsoft/WindowsApps/op-ssh-sign-wsl.exe"
chmod +x "$HOME/bin/ssh-add.exe" "$HOME"/users/me/AppData/Local/Microsoft/WindowsApps/*.exe
export PATH="$HOME/bin:$PATH" WINDOWS_USERS="$HOME/users"
printf '%s\n' work me@work.example 1 '' 3 2 |
  WSL_DISTRO_NAME="test" bash -c 'set -euo pipefail; source "$1/setup/select.sh"; SELECTED[1password]=yes; setup_git_identity' _ "$repo" >/dev/null 2>&1
{ echo "me@work.example $(cat "$HOME/work.pub")"; echo "$public $(cat "$HOME/personal.pub")"; } > "$HOME/signers"
for url in "" git@github.com:a/b.git; do
  dir=$(mktemp -d)
  git init -q "$dir"
  if [ -n "$url" ]; then git -C "$dir" remote add origin "$url"; fi
  git -C "$dir" commit -q --allow-empty -m test
  expect "1Password signature, remote '$url'" \
    "$(git -C "$dir" -c gpg.ssh.allowedSignersFile="$HOME/signers" log -1 --format='%G? %GS')" \
    "G $(git -C "$dir" config user.email)"
done
expect "signed by 1Password, verified by ssh-keygen" "$(wc -l < "$HOME/signer-calls")" 2
expect "git uses" "$(git config core.sshCommand)" ssh.exe
echo "[*] All checks passed"
