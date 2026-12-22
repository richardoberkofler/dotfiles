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
# This script runs in bash, so add the user bin dirs that home/dot_zshrc puts on PATH
export PATH="$HOME/.local/bin:$HOME/.atuin/bin:$PATH:$HOME/.bun/bin"

echo "[*] Default shell is zsh"
[[ $(getent passwd "$(id -un)" | cut -d: -f7) == */zsh ]] || fail "default shell is not zsh"

echo "[*] Configs are linked from the repo"
for f in .zshrc .config/git/config .config/git/ignore .config/git/github .config/atuin/config.toml \
  .config/lazygit/config.yml .config/starship.toml .config/tmux/tmux.conf \
  .config/Code/User/settings.json .claude/settings.json .claude/CLAUDE.md; do
  [[ $(realpath "$f") == "$HOME/dotfiles/"* ]] || fail "$HOME/$f is not linked into $HOME/dotfiles"
done

chezmoi verify || fail "chezmoi verify: \$HOME doesn't match the repo"

echo "[*] Old stow links are migrated (CI planted a folded ~/.config/lazygit before the install)"
[[ -d .config/lazygit && ! -L .config/lazygit ]] || fail "$HOME/.config/lazygit is still a link"
[[ -f .config/lazygit/state.yml ]] || fail "lazygit's own state.yml was lost in the migration"
[[ ! -e dotfiles/lazygit ]] || fail "the old lazygit package folder is still there"

echo "[*] A regular file in a link's place is backed up (CI planted ~/.config/starship.toml)"
grep -qx '# planted by CI' .config/starship.toml.bak || fail "starship.toml wasn't backed up"

echo "[*] Tools are on the shell's PATH (also clones zinit and its plugins)"
zsh -i -c '
  for t in git zsh tmux chezmoi fzf eza zoxide rg jq direnv bwrap socat delta batcat fdfind tldr \
           lazygit atuin gh glab starship uv claude bun ccusage; do
    whence -p $t >/dev/null || { echo "missing: $t" >&2; exit 1; }
  done'

echo "[*] starship accepts its config (an older starship warns on unknown modules)"
warnings=$(starship prompt 2>&1 >/dev/null)
[[ -z $warnings ]] || fail "starship warns: $warnings"

echo "[*] Claude Code status line runs"
"$HOME/.bun/bin/bun" "$HOME/.bun/bin/ccusage" --version

echo "[*] zinit and its plugins are at their pinned commits"
for d in "$HOME/.zinit/bin" "$HOME"/.zinit/plugins/*/; do
  [[ -d $d/.git ]] || continue
  head=$(git -C "$d" rev-parse HEAD)
  grep -q "$head" "$HOME/.zshrc" || fail "$d is at $head, which .zshrc doesn't pin"
done

echo "[*] tmux plugins install at their pinned tags"
tmux new-session -d -s ci
"$HOME/.tmux/plugins/tpm/bin/install_plugins"
plugin_dir=$(tmux show-environment -g TMUX_PLUGIN_MANAGER_PATH | cut -d= -f2)
tmux kill-server
grep -oP '@plugin "\K[^"#]+#[^"]+' "$HOME/.config/tmux/tmux.conf" | while IFS='#' read -r repo tag; do
  # A commit can carry several tags (catppuccin: v2.1 and v2.1.3), so check all of them
  tags=$(git -C "$plugin_dir/${repo##*/}" tag --points-at HEAD)
  grep -qxF "$tag" <<<"$tags" || fail "$repo is at tags [${tags//$'\n'/ }], expected $tag"
done

echo "[*] No installer edited tracked files (e.g. appended to .zshrc)"
changes=$(git -C "$HOME/dotfiles" status --porcelain)
[[ -z $changes ]] || fail "installers changed the repo:"$'\n'"$changes"

echo "[*] All checks passed"
