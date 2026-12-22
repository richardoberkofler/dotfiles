# Manage the dotfiles with chezmoi instead of GNU Stow

Native Windows is now in scope next to Arch, Ubuntu and WSL. Stow doesn't run there, and keeping stow on Linux with a second tool for Windows would mean two layouts for the same configs. chezmoi handles all of them from one source tree (`home/`). This reverses the decision in #37, which named native Windows as the reason to revisit it.

The argument against chezmoi was that it manages copies, so files an app rewrites (Claude Code's and VS Code's `settings.json`) drift. On Linux and WSL we set `mode = "symlink"`, which links plain files into the repo as stow did. Templates are always copies, so configs that apps write to stay plain files on Linux.

On Windows the configs are copies: symlinks need Developer Mode or an extra right, which a managed work laptop may not grant. Drift there is visible with `chezmoi diff`, and `chezmoi apply` asks before it overwrites a local change.

Machine-local values stay in untracked files next to the config (`~/.config/git/local`), not in chezmoi's data, so they work the same whatever applies the configs.
