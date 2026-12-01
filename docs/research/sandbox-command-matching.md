# How Claude Code matches `excludedCommands` and re-allows sandbox reads

Research for [#8](https://github.com/richardoberkofler/dotfiles/issues/8) (map [#7](https://github.com/richardoberkofler/dotfiles/issues/7)).
Path-based fallback (an excluded command aimed at a path outside the working directories staying sandboxed) belongs to [#2](https://github.com/richardoberkofler/dotfiles/issues/2) and isn't repeated here.

- **Claude Code version**: 2.1.333 on Linux (bubblewrap), the `latest` channel. `claude` isn't on the sandbox's `PATH`; the version comes from `CLAUDE_CODE_EXECPATH` (`~/.local/share/claude/versions/2.1.333`). The top CHANGELOG entry on the day of research is also 2.1.333.
- **Docs**: read 2026-12-01 from code.claude.com (`sandboxing`, `settings-reference`, `permissions`, `hooks`).
- **sandbox-runtime**: `anthropic-experimental/sandbox-runtime`, `main`, package version 0.0.83. Claude Code bundles its own build, so the source shows the mechanism but may not match the bundled version.
- **Config under test**: this repo's `claude/.claude/settings.json`: `excludedCommands: ["glab *", "gh *", "git *"]`, `allowUnsandboxedCommands: false`, `autoAllowBashIfSandboxed: true`, `blockReadsOutsideWorkingDirectories: true`.

Labels: **[D]** documented, **[C]** CHANGELOG, **[S]** sandbox-runtime source, **[O]** observed in this session.

## 1. How the form of a command affects `excludedCommands` matching

### The rules

- **[D]** Entries use `Bash(...)` permission-rule syntax. `gh *` matches `gh` with or without arguments; a pattern without a wildcard is an exact match. Claude Code matches the *text* of the call, so `/usr/bin/gh` or a script that calls `gh` doesn't match. ([sandboxing: excludedCommands](https://code.claude.com/docs/en/sandboxing#run-commands-outside-the-sandbox-with-excludedcommands), [settings-reference: excludedCommands](https://code.claude.com/docs/en/settings-reference#sandbox-excludedcommands))
- **[D]** **Every command in the call has to match an entry.** The separators are the same as for permission rules: `&&`, `||`, `;`, `|`, `|&`, `&` and newlines ([permissions: compound commands](https://code.claude.com/docs/en/permissions#compound-commands)). **[C]** Enforced since 2.1.277; before that, one matching part could exempt the whole call.
- **[D]** Even when every part matches, these shapes keep the whole call sandboxed, "among others" ([settings-reference](https://code.claude.com/docs/en/settings-reference#sandbox-excludedcommands)):
  - a command starting with `sudo`, `eval` or `xargs`
  - a `cd`, `pushd` or `popd` anywhere in the call (adding a `cd` entry doesn't help)
  - a command substitution, a subshell, or a control-flow block (`if`, `for`)
  - a redirection, such as `> file` or a `<<EOF` heredoc, unless it only duplicates a file descriptor as `2>&1` does
  - a command name that comes from a variable
  - `git clone`/`init`/`worktree add`/`worktree move`/`bundle create` with an absolute, `~` or `..` path (see #2)
- **[D]** An excluded command still goes through the normal permission flow: allow rules and read-only commands run without a prompt, everything else asks.
- **[D]** None of this is configurable. The only levers are the entries themselves and, for project settings, the admin-required locks. The permissions page says the same of the wrapper list: "built in and is not configurable".

### Observed matrix

**[O]** The probe was a `gh` read (`gh issue view 8 …` or `gh issue list …`). Outside the sandbox it prints the result. Inside, `~/.config/gh` is hidden, so it fails with `gh auth login` / exit 4. Each row was a single Bash call.

| Command form | Ran | Notes |
| :- | :- | :- |
| `gh issue view 8 …` | outside | baseline |
| `gh … 2>&1` | outside | fd duplication is allowed |
| `gh … 2>/dev/null` | **sandboxed** | a redirect to a file, even `/dev/null` |
| `gh … > .scratch/x.txt` | **sandboxed** | report item 2 |
| `gh … \| head -n 1` | **sandboxed** | `head` isn't excluded |
| `gh …; echo done` | **sandboxed** | `echo` isn't excluded |
| `gh … && gh …` | outside | every part matches `gh *` |
| `gh …; gh …` | outside | same |
| `gh …` newline `gh …` (two lines) | outside | newline is a separator; both parts match |
| `gh … --jq '.title` newline `'` | outside | newline inside a quoted argument is fine |
| `gh … --search 'line one` newline `# heading'` | outside | `#` lines in a quoted argument are fine (**[C]** fixed in 2.1.281) |
| `gh … --search "double` newline `quoted"` | outside | |
| `gh … --search "uses $HOME"` | outside | variable expansion in an argument is fine |
| `gh … --search 'literal $HOME'` | outside | |
| ``gh … --search 'a `code` b'`` | **sandboxed** | backticks, **even inside single quotes** |
| `gh … --search 'literal $HOME and $(x)'` | **sandboxed** | `$(`, **even inside single quotes** |
| `gh issue view $(echo 8) …` | **sandboxed** | command substitution |
| `gh … <<EOF … EOF` | **sandboxed** | heredoc |
| `FOO=1 gh …` | **sandboxed** | unknown env prefix |
| `GH_PAGER=cat gh …` | **sandboxed** | unknown env prefix |
| `LANG=C gh …` | outside | known-safe env prefix |
| `cd <current dir> && gh …` | outside | a `cd` to the directory you're already in is dropped (not documented) |
| `cd .scratch && gh …` / `cd <abs subdir> && gh …` | **sandboxed** | any real `cd` |
| `git ls-remote origin HEAD` | outside | SSH works |
| `git ls-remote origin HEAD \| head -n 1` | **sandboxed** | `Host key verification failed` |

### What this means for the report on #7

- **Item 1 (multi-line `glab issue create --description`)**: multi-line text alone doesn't keep a call sandboxed. The likely trigger is Markdown in the description: inline code in backticks (or `$(`), which keeps the call sandboxed even inside single quotes. A heredoc or `"$(cat file)"` would do the same. Writing the body to a file and passing it with a file flag avoids every one of these (`gh … --body-file`; for `glab`, check which file or stdin flags the subcommand offers).
- **Item 2 (`glab … > file; python3 …`)**: sandboxed twice over, by the redirect and by the `python3` part.
- **Item 4 (`cd … && git fetch && …`)**: the `cd` alone keeps it sandboxed.
- **Env prefixes**: **[D]** for allow rules, Claude Code strips "certain known-safe environment variables" and doesn't publish the list ([permissions: wrappers](https://code.claude.com/docs/en/permissions#wrappers)). **[C]** 2.1.72 fixed "`sandbox.excludedCommands` failing with env var prefixes". **[O]** The sandbox decision follows the same split: `LANG=C` passes, while `FOO=1` and `GH_PAGER=cat` stay sandboxed. Don't rely on a prefix; export the variable in settings `env` or leave it out.

## 2. Re-allowing reads under `blockReadsOutsideWorkingDirectories`

### How the block is built

- **[D]** With sandboxing on, the block denies sandboxed commands read access to `$HOME`, `/Users`, `/home`, `/root`, `/Volumes`, `/mnt`, `/media`, `/run/media` and `/srv`. It then re-opens the working directories, worktrees Claude Code created this session, the session temp directory, the parts of `~/.claude` that commands need, and the global git config files. **While the block is on, `allowRead` and `allowWrite` entries from *repository* settings don't count.** ([settings-reference: sandboxed commands under the block](https://code.claude.com/docs/en/settings-reference#sandboxed-commands-under-the-block))
- **[O]** The session's resolved sandbox config shows that shape: those roots, `$HOME` included, sit in the read `denyOnly` list, and the re-opened paths (worktree, `.git`, `~/.gitconfig`, `~/.config/git/attributes`, `~/.claude/{skills,plugins,rules,agents,commands,…}`, the temp dir) in `allowWithinDeny`.
- **[O]** Inside the sandbox, `~/.local` and `~/.cache` look like they don't exist (`No such file or directory`), not "permission denied". **[S]** On Linux a denied directory gets an empty tmpfs mounted over it. `PATH` still lists `~/.local/bin`, so `uv` is simply "not found" (report item 5).

### `sandbox.filesystem.allowRead` re-opens paths read-only

- **[D]** `allowRead` "re-open[s] reading for specific paths inside a region that `denyRead` blocks". The narrower path wins, and an exact or wildcard `denyRead` stays blocked inside a broader `allowRead`. Paths use sandbox prefixes (`~/`, `/`, `./`), and a trailing `/**` works on Linux. ([settings-reference: allowRead](https://code.claude.com/docs/en/settings-reference#sandbox-filesystem-allowread), [path prefixes](https://code.claude.com/docs/en/settings-reference#sandbox-path-prefixes)) **[C]** Added in 2.1.77.
- **[D]** Entries from user settings count under the block; repository entries don't (see above). So `~/.claude/settings.json` (this repo's stowed file) is the right place.
- **[S]** On Linux each `allowRead` path is bind-mounted back **read-only** (`--ro-bind`) over the tmpfs (`linux-sandbox-utils.ts`). A path that resolves through a symlink to somewhere outside the denied region it re-opens isn't restored. That matters if `~/.local/bin` or `~/.local/share/uv` is itself a symlink, for example a stowed directory.
- **[D]** `allowRead` is sandbox-only. Claude's file tools (`Read`, `Grep`, `Glob`) still refuse those paths: "No allow rule lets Claude's file tools through either block." ([let one directory through](https://code.claude.com/docs/en/settings-reference#let-one-directory-through-the-read-or-write-block))
- **Not verified by observation**: I couldn't add an `allowRead` entry and watch it take effect, because the settings file is write-protected in this session. The claim that a user-settings `allowRead` under `$HOME` re-opens a path inside the block rests on the docs above and the source.

For `uv` this probably means `allowRead: ["~/.local/bin", "~/.local/share/uv"]`. The interpreter links that `uv python install` puts in `~/.local/bin`, and a project's `.venv/bin/python`, point into `~/.local/share/uv/python/…`, and the target has to be readable too. That's an inference from how `uv` lays out files, not from Claude Code docs.

### `additionalDirectories` as an alternative grants much more

- **[D]** Directories from `additionalDirectories` in user or managed settings (or `--add-dir`, `/add-dir`) count as working directories for the block ([settings-reference: additionalDirectories / the block](https://code.claude.com/docs/en/settings-reference#permissions-blockreadsoutsideworkingdirectories)). Entries in repository settings don't.
- **[D]** A working directory also gives:
  - **sandboxed write access** ([filesystem isolation](https://code.claude.com/docs/en/sandboxing#filesystem-isolation): "read and write access to … `permissions.additionalDirectories`")
  - Claude's `Read`/`Grep`/`Glob` without prompts
  - `Edit`/`Write` per the permission mode ([permissions: working directories](https://code.claude.com/docs/en/permissions#working-directories)). Under this config's `acceptEdits` mode, Claude can edit there without asking, and `blockWritesOutsideWorkingDirectories` no longer protects it.
- **[D]** In settings files it grants file access only. No `.claude/` config is loaded from such a directory; that exception is reserved for `--add-dir`/`/add-dir` ([additional directories grant file access, not configuration](https://code.claude.com/docs/en/permissions#additional-directories-grant-file-access-not-configuration)).
- So adding `~/.local/bin` or `~/.local/share/uv` as an additional directory would let sandboxed code and Claude's file tools rewrite the `uv` binary and the managed Pythons. That is not read-only, and it's a poor fit for the map's "never let project code escape" constraint.

## 3. Writes outside the working directory (caches)

- **[D]** `sandbox.filesystem.allowWrite` adds writable paths for sandboxed commands and all their children, for example `"allowWrite": ["~/.cache/uv"]`. The docs recommend it over `excludedCommands` "when a tool needs write access to a specific location" ([sandboxing: configure](https://code.claude.com/docs/en/sandboxing#configure-sandboxing), [settings-reference: allowWrite](https://code.claude.com/docs/en/settings-reference#sandbox-filesystem-allowwrite)).
- **[D]** On Linux an `allowWrite` entry for a path that doesn't exist yet has no effect, so the directory has to exist first. Under the read block only user or managed entries count. An `allowWrite` can't lift a [protected path](https://code.claude.com/docs/en/sandboxing#protected-paths). **[C]** 2.1.326: sandboxed commands "no longer write to some sensitive home folders by default; some can be allowed with `sandbox.filesystem.allowWrite` in user or managed settings" (the docs don't list which folders).
- **[S]** On Linux, write paths inside a denied read region are bind-mounted back read-write after the tmpfs. So an `allowWrite` entry also makes the path readable under the block; no separate `allowRead` is needed.
- **Redirecting via env vars** (`UV_CACHE_DIR`, `XDG_CACHE_HOME`) also works. It needs no sandbox change, but **[D]** settings `env` applies to sandboxed and unsandboxed commands alike, and a per-project path can't go in the global settings. The sandbox's `$TMPDIR` is writable by default, but **[D]** sandboxed and unsandboxed commands resolve `$TMPDIR` to different directories ([temporary directories](https://code.claude.com/docs/en/sandboxing#temporary-directories)). So `allowWrite` on the real cache is the simpler option. A cache in the working directory or `$TMPDIR` also sits on a different filesystem from `~/.cache`. `uv` then copies files instead of hard-linking them (a `uv` behaviour, not checked here).
- **Not verified by observation**, for the same reason as `allowRead`.

## 4. Hooks: can a PreToolUse hook see and reject the full command?

Yes.

- **[D]** A `PreToolUse` hook on `Bash` gets `tool_input.command`: the full command string Claude sent, including newlines, pipes and redirects. It also gets `description`, `timeout` and `run_in_background` ([hooks: PreToolUse input](https://code.claude.com/docs/en/hooks#pretooluse-input)).
- **[D]** To reject the call, either:
  - exit 2 with a message on stderr. Claude gets it as the tool error, prefixed like `PreToolUse:Bash hook error: [<hook command>]: <message>` ([hooks: exit code 2](https://code.claude.com/docs/en/hooks#exit-code-2)).
  - return `hookSpecificOutput.permissionDecision: "deny"` with `permissionDecisionReason`, which "for `deny`, [is] shown to Claude" ([hooks: PreToolUse decision control](https://code.claude.com/docs/en/hooks#pretooluse-decision-control)).
- **[D]** Other options: `"ask"` (the reason is shown to the user), `additionalContext` (text added for Claude next to the result), and `updatedInput` (rewrite the command). Deny rules still apply whatever the hook returns.
- **[D]** The `if` filter on a hook strips leading `VAR=value` assignments and checks each subcommand. It is "best-effort", so the hook script should parse `tool_input.command` itself ([hooks: how `if` patterns match](https://code.claude.com/docs/en/hooks#how-if-patterns-match-bash-commands)).
- **[D]** Hook commands themselves run **unsandboxed** (stated in the `DirectoryAdded` section of the hooks page).
- **Not documented**: the hook input doesn't say whether the call will run sandboxed. A hook that wants to say "this will run sandboxed because of the redirect" has to re-implement the shape rules from section 1. **[C]** 2.1.328 runs a command that a `PermissionRequest` hook rewrites into an excluded command outside the sandbox. The docs don't say whether a `PreToolUse` `updatedInput` rewrite gets the same treatment.

## Sources

- Claude Code docs: [sandboxing](https://code.claude.com/docs/en/sandboxing), [settings reference](https://code.claude.com/docs/en/settings-reference), [permissions](https://code.claude.com/docs/en/permissions), [hooks](https://code.claude.com/docs/en/hooks)
- [anthropics/claude-code CHANGELOG](https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md): 2.1.72, 2.1.77, 2.1.277, 2.1.281, 2.1.290, 2.1.314, 2.1.323, 2.1.326, 2.1.328
- [anthropic-experimental/sandbox-runtime](https://github.com/anthropic-experimental/sandbox-runtime) `src/sandbox/linux-sandbox-utils.ts` (denyRead tmpfs, write re-bind, `allowRead` `--ro-bind`)
- Observations: Bash tool calls in a Claude Code 2.1.333 session on Linux using this repo's settings
