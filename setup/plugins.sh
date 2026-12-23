#! /bin/bash
# Moves the shell and tmux plugins to the versions pinned in this repo.
# Sourced by install.sh after mise, and by `dotfiles doctor`, which only compares.

TPM_PIN=e261deb1b47614eed3400089ce7197dc68acc4eb
CCUSAGE_PIN=20.1.2 # the status line in claude/.claude/settings.json runs it

# Public repos over HTTPS: without the git config, which would use SSH and need a key
plugin_git() { GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 git "$@"; }

# Prints "<folder> <GitHub repo> <commit or tag>" for each pinned plugin. zinit clones itself and
# its plugins when a shell first needs them, so those are only listed once they exist.
plugin_pins() {
  local repo ref dir
  if has_part zshrc; then
    {
      sed -nE "s|.*/\.zinit/bin checkout -q ([0-9a-f]{40}).*|bin zdharma-continuum/zinit \1|p" zshrc/.zshrc
      # ver'<commit>' and the plugin's name can be on different lines
      tr '\n' ' ' < zshrc/.zshrc | grep -oP "ver'[0-9a-f]{40}'\s+(zinit light )?[\w.-]+/[\w.-]+" |
        sed -E "s|ver'([0-9a-f]+)' +(zinit light )?(([^/]+)/(.*))|plugins/\4---\5 \3 \1|"
    } | while read -r dir repo ref; do
      if [ -d "$HOME/.zinit/$dir/.git" ]; then echo "$HOME/.zinit/$dir $repo $ref"; fi
    done
  fi
  if has_part tmux; then
    echo "$HOME/.tmux/plugins/tpm tmux-plugins/tpm $TPM_PIN"
    # tpm is above; a plugin without a tag follows its default branch
    sed -nE 's|^set -g @plugin "([^/]+)/([^"#]+)#?([^"]*)".*|\1 \2 \3|p' tmux/.config/tmux/tmux.conf |
      while read -r repo dir ref; do
        if [ "$dir" != tpm ]; then echo "$HOME/.config/tmux/plugins/$dir $repo/$dir ${ref:-HEAD}"; fi
      done
  fi
}

# plugin_is_pinned <folder> <commit or tag>
plugin_is_pinned() {
  local head
  head=$(git -C "$1" rev-parse --verify -q HEAD 2>/dev/null) || return 1
  [ "$2" = HEAD ] || [ "$head" = "$(git -C "$1" rev-parse --verify -q "$2^{commit}" 2>/dev/null)" ]
}

ccusage_version() { sed -nE 's/^ *"version": "([^"]+)".*/\1/p' "$HOME/.bun/install/global/node_modules/ccusage/package.json" 2>/dev/null; }

# move_plugin <folder> <GitHub repo> <commit or tag>
move_plugin() {
  if [ ! -d "$1/.git" ]; then plugin_git clone -q "https://github.com/$2" "$1" || return 1; fi
  [ "$3" = HEAD ] && return 0
  if ! git -C "$1" rev-parse --verify -q "$3^{commit}" >/dev/null; then
    plugin_git -C "$1" fetch -q --tags "https://github.com/$2" "$3" || return 1
  fi
  plugin_git -C "$1" checkout -q --detach "$3"
}

update_plugins() {
  local dir repo ref
  echo "[*] Moving plugins to their pinned versions..."
  while read -r dir repo ref; do
    plugin_is_pinned "$dir" "$ref" && continue
    echo "$repo -> $ref"
    move_plugin "$dir" "$repo" "$ref" </dev/null || echo "WARNING: couldn't move $dir to $ref" >&2
  done < <(plugin_pins)

  # zinit links the plugins' completions; compinit complains about files that an update removed
  if [ -d "$HOME/.zinit/completions" ]; then find "$HOME/.zinit/completions" -xtype l -delete; fi

  if has_part claude && [ "$(ccusage_version)" != "$CCUSAGE_PIN" ]; then
    "$HOME/.bun/bin/bun" add -g "ccusage@$CCUSAGE_PIN"
  fi
}
