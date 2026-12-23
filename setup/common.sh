#! /bin/bash

echo "[*] Installing common CLI tools..."

# Installers below must not edit ~/.zshrc (a symlink into this repo): PATH is
# set in zshrc/.zshrc instead.
if ! command -v uv >/dev/null 2>&1; then
    curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
fi

# Claude Code (installs to ~/.local/bin)
if has_part claude && ! command -v claude >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/claude" ]; then
    curl -fsSL https://claude.ai/install.sh | bash
fi

# Bun (used for the ccusage Claude Code status line). SHELL=/bin/sh stops the
# installer from appending to ~/.zshrc; PATH is set in zshrc/.zshrc instead.
if has_part claude && ! command -v bun >/dev/null 2>&1 && [ ! -x "$HOME/.bun/bin/bun" ]; then
    curl -fsSL https://bun.sh/install | SHELL=/bin/sh bash
fi

# ccusage: the status line in claude/.claude/settings.json runs ~/.bun/bin/ccusage.
# Pinned like the shell plugins; to update, change the version and rerun.
if has_part claude && [ ! -x "$HOME/.bun/bin/ccusage" ]; then
    "$HOME/.bun/bin/bun" add -g ccusage@20.1.2
fi

# tealdeer (tldr) needs its page cache downloaded once
if command -v tldr >/dev/null 2>&1; then
    tldr --update
fi

# tmux plugin manager; tmux.conf runs it from here. Install the plugins with prefix + I.
# Pinned to a commit, like the zsh plugins in zshrc/.zshrc
if has_part tmux && [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
    git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
    git -C "$HOME/.tmux/plugins/tpm" checkout -q e261deb1b47614eed3400089ce7197dc68acc4eb
fi

if has_part zshrc; then
    echo "[*] Setting ZSH as default shell..."

    # $USER isn't always set (containers, CI); id -un always works
    CURRENT_SHELL=$(getent passwd "$(id -un)" | cut -d: -f7)
    ZSH_PATH=$(command -v zsh)

    # chsh via sudo: plain chsh asks for the password itself, which fails without a terminal
    if [ "$(basename "$CURRENT_SHELL")" = "zsh" ]; then
        # NOTE: this file is sourced by install.sh, so never `exit` here
        echo "zsh is already the default shell. No changes made."
    elif [ -n "$ZSH_PATH" ] && grep -Fxq "$ZSH_PATH" /etc/shells; then
        sudo chsh -s "$ZSH_PATH" "$(id -un)"
    else
        echo "Valid zsh path not found in /etc/shells. Falling back to default known path..."
        if grep -Fxq "/usr/bin/zsh" /etc/shells; then
            sudo chsh -s /usr/bin/zsh "$(id -un)"
        elif grep -Fxq "/bin/zsh" /etc/shells; then
            sudo chsh -s /bin/zsh "$(id -un)"
        else
            echo "No valid zsh path found in /etc/shells. Skipping chsh."
        fi
    fi
fi
