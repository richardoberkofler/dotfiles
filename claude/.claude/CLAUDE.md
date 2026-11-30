# Shell commands

Bash runs in a sandbox: writes are limited to the working directories, network to an allowlist of domains, and credential files are hidden. Sandboxed commands run without approval, including pipes, `$(...)`, heredocs and `python3`. Read-only git, `glab` and `gh` commands are allowlisted. These habits keep approval prompts few and meaningful:

- Run `glab` and `gh` as a single command, with no pipes or `&&`. Only then do they run outside the sandbox, where their auth config is visible. Their `view`, `list` and `diff` subcommands need no approval. Use `-F json` / `--output json` and filter the result in a separate call if needed.
- The same goes for git: as a single command it runs outside the sandbox, with the real config, SSH keys and signing. Chained with pipes, `&&`, a heredoc or `$(...)`, it runs sandboxed, where it can't see the config, sign, reach SSH remotes or stage in a worktree. Piping a read (`git log … | head`) is fine; anything that writes must stand alone. For commits, write the message to a file in `.scratch/` and use `git commit -F <file>`. Reads, `fetch`, `add`, `switch`, `merge`, `stash` and `worktree add`/`remove` run without approval; `commit`, `push` and `rebase` ask.
- git aimed at a path outside the working directories stays sandboxed even as a single command. In particular, `git worktree add ../<dir>` and `git worktree remove` for a sibling folder fail on a read-only `.git/worktrees`. Don't retry or work around it: give the user the exact command to run in a normal terminal (`cd <repo> && git worktree add …`).
- Run git from inside the target directory (`cd` into the worktree). Don't use git's global options (`git -C`, `git -c`, `git --no-pager`): they always need approval, and output is never paged here anyway.
- Run commands that change state or discard work as their own Bash call: `git commit`, `push`, `rebase`, `reset --hard`, `clean`, `restore`, `checkout -- <path>`, `stash drop`, `branch -D`, and `glab`/`gh` create, update, note, close, merge. Never chain them with read-only lookups: the user must be able to approve or reject each one on its own.
- Loops that expand a loop variable (`for i in …; do … $i`) always need approval. For repeated work, write a script and run it instead.
- Put scratch files and scripts in `.scratch/` at the repo root (ignored globally), not in `/tmp`. Writes outside the working directories are blocked, and the user wants to see these files.

# When something is blocked

Denials are deliberate. Force-pushes, `sudo`, git flags that write or read outside the repo (`--output`, `--no-index`, …), and reading credential files are denied. When a command is denied or a tool fails for lack of auth, stop and tell the user what you needed and why. Don't work around it with another command, an interpreter, or a different path to the same file.
