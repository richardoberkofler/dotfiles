#!/bin/bash
# Run by CI as the installing user, after install.sh with DOTFILES_PARTS="zshrc git": checks that
# only those configs are linked. With --fresh, also that the other parts' tools were never installed.
set -euo pipefail
cd "$HOME"
fail() { echo "FAIL: $*" >&2; exit 1; }

# zsh clones zinit on its first start. The git config rewrites GitHub URLs to SSH; CI has no key.
export GIT_CONFIG_GLOBAL=/dev/null

for f in .zshrc .config/git/config; do
  [[ $(realpath "$f") == "$HOME/dotfiles/"* ]] || fail "$HOME/$f is not linked"
done
for f in .claude/settings.json .claude/CLAUDE.md .config/tmux/tmux.conf .config/atuin/config.toml \
  .config/lazygit/config.yml .config/starship.toml .config/Code/User/settings.json \
  .config/mise/conf.d/{atuin,dotnet,lazygit,sesh,starship}.toml; do
  [[ ! -e $f && ! -L $f ]] || fail "$HOME/$f is still there"
done
errors=$(TERM=xterm-256color zsh -i -c exit 2>&1 >/dev/null | grep -i 'not found' || true)
[[ -z $errors ]] || fail "zsh complains: $errors"
if [[ ${1:-} == --fresh ]]; then
  for t in claude bun bwrap socat tmux sesh lazygit atuin starship dotnet; do
    if PATH="$HOME/.local/bin:$HOME/.bun/bin:$HOME/.local/share/mise/shims:$PATH" command -v "$t"; then fail "$t was installed"; fi
  done
fi
echo "[*] All checks passed"
