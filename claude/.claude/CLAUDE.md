# Shell commands

Bash runs in a sandbox (except in `~/dotfiles`, which turns it off locally): writes are limited to the working directories, network to an allowlist of domains, and secrets are hidden. Sandboxed commands run without approval, including pipes, `$(...)`, heredocs and `python3`. These habits keep approval prompts few and meaningful:

- Run `glab` and `gh` as a single command, with no pipes or `&&`. Only then do they run outside the sandbox, where their auth config is visible. Use their `-F json` / `--output json` flags and filter the result in a separate call if needed.
- Run commands that change state outside the working tree (`git commit`/`push`, `glab`/`gh` create, update, note, close, merge) as their own Bash call. Never chain them with read-only lookups: the user must be able to approve or reject them on their own.
- Loops that expand a loop variable (`for i in …; do … $i`) always need approval. For repeated work, write a script and run it instead.
- Put scratch files and scripts in `.scratch/` at the repo root (add it to `.git/info/exclude`), not in `/tmp`. Writes outside the working directories are blocked, and the user wants to see these files.
- Run git from inside the target directory (`cd` into the worktree) rather than `git -C <path>`, so allowlist rules match.
