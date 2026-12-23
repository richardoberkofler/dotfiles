#!/bin/bash
# Run by CI as the installing user after install.sh: checks the machine it produced.
set -euo pipefail
cd "$HOME"
fail() { echo "FAIL: $*" >&2; exit 1; }

echo "[*] git: public identity by default, ~/.config/git/local overrides it"
probe=$(mktemp -d)
git init -q "$probe"
[[ $(git -C "$probe" config user.email) == *@users.noreply.github.com ]] || fail "default git email isn't the public one"
[[ ! -e .config/git/local ]] || fail "$HOME/.config/git/local already exists"
printf '[user]\n\temail = ci@example.invalid\n' > .config/git/local
local_email=$(git -C "$probe" config user.email)
rm .config/git/local
[[ $local_email == ci@example.invalid ]] || fail "$HOME/.config/git/local isn't read (email: $local_email)"
rm -rf "$probe"

# The git config rewrites GitHub URLs to SSH; CI has no key, so use plain HTTPS
export GIT_CONFIG_GLOBAL=/dev/null TERM=xterm-256color
# This script runs in bash, so add the user bin dirs that zshrc/.zshrc puts on PATH
export PATH="$HOME/.local/bin:$PATH:$HOME/.bun/bin"
eval "$(mise env -s bash)"

echo "[*] Default shell is zsh"
[[ $(getent passwd "$(id -un)" | cut -d: -f7) == */zsh ]] || fail "default shell is not zsh"

echo "[*] Configs are stowed from the repo"
for f in .zshrc .zshenv .config/git/config .config/git/ignore .config/git/github .config/atuin/config.toml \
  .config/lazygit/config.yml .config/starship.toml .config/tmux/{tmux.conf,ring-other-sessions.sh} \
  .config/Code/User/settings.json .claude/settings.json .claude/CLAUDE.md \
  .config/mise/config.toml .config/mise/conf.d/{atuin,dotnet,lazygit,sesh,starship}.toml; do
  [[ $(realpath "$f") == "$HOME/dotfiles/"* ]] || fail "$HOME/$f is not linked into $HOME/dotfiles"
done

echo "[*] Tools are on the shell's PATH (also clones zinit and its plugins)"
zsh -i -c '
  for t in git zsh tmux stow fzf eza zoxide rg jq direnv bwrap socat delta batcat fdfind tldr \
           lazygit atuin gh glab starship uv claude bun ccusage mise dotnet sesh; do
    whence -p $t >/dev/null || { echo "missing: $t" >&2; exit 1; }
  done'

echo "[*] mise's tools are at their pinned versions and come first on PATH"
missing=$(mise ls --missing 2>&1)
[[ -z $missing ]] || fail "not installed: $missing"
zsh -i -c '
  for t in atuin dotnet glab lazygit sesh starship; do
    [[ $(whence -p $t) == $HOME/.local/share/mise/* ]] || { echo "$t is $(whence -p $t)" >&2; exit 1; }
  done'

echo "[*] A C# project builds and runs"
app=$(mktemp -d)
dotnet new console -o "$app" >/dev/null
[[ $(dotnet run --project "$app") == "Hello, World!" ]] || fail "dotnet run failed"

echo "[*] Folders that the Claude Code sandbox opens exist"
jq -r '.sandbox.filesystem | (.allowRead + .allowWrite)[]' "$HOME/.claude/settings.json" | while read -r dir; do
  [[ $dir == *\** ]] && continue  # Claude Code looks up wildcards for each command
  [[ -d ${dir/#\~/$HOME} ]] || fail "$dir is missing, so its sandbox entry has no effect"
done
[[ -f $HOME/.nuget/NuGet/NuGet.Config ]] || fail "NuGet.Config is missing"

echo "[*] Shell start doesn't rebuild the completion dump"
dump=$(stat -c %Y.%i "$HOME/.zcompdump")
sleep 1
zsh -i -c exit
[[ $(stat -c %Y.%i "$HOME/.zcompdump") == "$dump" ]] || fail ".zcompdump was rebuilt"

echo "[*] starship accepts its config (an older starship warns on unknown modules)"
warnings=$(starship prompt 2>&1 >/dev/null)
[[ -z $warnings ]] || fail "starship warns: $warnings"

echo "[*] Claude Code status line runs"
"$HOME/.bun/bin/bun" "$HOME/.bun/bin/ccusage" --version

echo "[*] dotfiles doctor finds the configs, tools and plugins in order"
# CI has no SSH or signing key, so only these two sections can be clean
report=$(dotfiles doctor || true)
problems=$(sed -n '/^Configs/,/^Shell/p' <<<"$report" | grep -A1 FAIL || true)
grep -q 'ok .*plugins are at their pinned' <<<"$report" || fail "doctor didn't check the plugins:"$'\n'"$report"
[[ -z $problems ]] || fail "doctor found:"$'\n'"$problems"

echo "[*] zinit and its plugins are at their pinned commits"
for d in "$HOME/.zinit/bin" "$HOME"/.zinit/plugins/*/; do
  [[ -d $d/.git ]] || continue
  head=$(git -C "$d" rev-parse HEAD)
  grep -q "$head" "$HOME/.zshrc" || fail "$d is at $head, which .zshrc doesn't pin"
done

echo "[*] tmux finds its plugins at their pinned tags"
tmux new-session -d -s ci
plugin_dir=$(tmux show-environment -g TMUX_PLUGIN_MANAGER_PATH | cut -d= -f2)
tmux kill-server
grep -oP '@plugin "\K[^"#]+#[^"]+' "$HOME/.config/tmux/tmux.conf" | while IFS='#' read -r repo tag; do
  # A commit can carry several tags (catppuccin: v2.1 and v2.1.3), so check all of them
  tags=$(git -C "$plugin_dir/${repo##*/}" tag --points-at HEAD)
  grep -qxF "$tag" <<<"$tags" || fail "$repo is at tags [${tags//$'\n'/ }], expected $tag"
done

echo "[*] atuin records commands typed in a terminal"
# Needs a real terminal: `zsh -i -c` never runs the preexec and precmd hooks
tmux -L atuin new-session -d zsh -i
recorded() { ATUIN_SESSION=$(atuin uuid) atuin history list --format '{exit} {command}' | grep -qx '0 git --version'; }
for _ in {1..10}; do
  tmux -L atuin send-keys 'git --version' Enter
  sleep 2
  if recorded; then break; fi
done
tmux -L atuin kill-server
recorded || fail "atuin has no finished 'git --version' in its history"

echo "[*] No installer edited tracked files (e.g. appended to .zshrc)"
changes=$(git -C "$HOME/dotfiles" status --porcelain)
[[ -z $changes ]] || fail "installers changed the repo:"$'\n'"$changes"

echo "[*] All checks passed"
