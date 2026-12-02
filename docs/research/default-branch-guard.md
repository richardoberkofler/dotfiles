# What can tell a commit on the default branch from one on another branch?

Research for issue #23. Goal: Claude Code agents may run `git commit`, rebase,
cherry-pick, revert and merge on their own branches without a prompt, while
writes to the repository's default branch (`main`/`master`) still ask or are
refused. Claude Code hooks are out of scope.

Tested with git 2.53.0 and Claude Code 2.1.334 on Linux, December 2026. Docs
were read on the same date: Claude Code docs at code.claude.com, and the git
manuals at git-scm.com (current manuals are 2.54 to 2.56; the 2.53 manual was
checked wherever the behaviour differs).

## Short answers

1. **Permission rules can't see the branch, the working directory or a path.**
   A `Bash(...)` rule matches only the command text, after Claude Code splits
   compound commands and strips a fixed list of wrappers. Project settings
   load from the session's starting directory, but every worktree checks out
   the same tracked `.claude/settings.json`, and `.claude/settings.local.json`
   resolves to the main checkout for all worktrees. So no settings file makes
   `git commit` allowed in a worktree and asked in the main checkout. The
   nearest thing is per session: start worktree sessions with `--settings`
   that adds the allow rule. Subagents use the parent session's rules.
2. **Yes. `CLAUDECODE=1` is documented**, along with `CLAUDE_CODE_CHILD_SESSION=1`,
   `CLAUDE_CODE_SESSION_ID`, `CLAUDE_PID` and `CLAUDE_EFFORT`. Observed: all of
   these, plus the undocumented `AI_AGENT` and `CLAUDE_CODE_ENTRYPOINT`, in
   this worktree-isolated subagent's sandboxed shell. I could not observe the
   environment of an excluded (unsandboxed) git command: the worktree isolation
   check refused the probe. The docs describe the variables as set for Bash
   tool subprocesses, with no sandbox condition.
3. **Only `reference-transaction` covers every write.** In git 2.53 a non-zero
   exit in the `prepared` phase aborted every update of `refs/heads/main` I
   tried, 23 cases in all, including `commit --no-verify`, fast-forward merge,
   `merge --no-verify`, rebase, cherry-pick, revert, `am`, `update-ref`,
   `reset`, `branch -f/-D/-m`, `push .` and `fetch .`. Git 2.54 adds a
   `preparing` phase that can also abort. `pre-commit`,
   `pre-merge-commit`, `pre-rebase` and `pre-applypatch` each cover one command
   and can be skipped with `--no-verify`. `prepare-commit-msg` can't be skipped
   but misses fast-forwards, `am`, `reset` and plumbing.
4. **A global `core.hooksPath` replaces `.git/hooks`.** Repo-local hooks stop
   running unless the global hook passes control to them. A repo that sets its
   own `core.hooksPath`, as husky does, replaces the global one, so the guard
   stops running there. The pre-commit framework refuses to install while
   `core.hooksPath` is set. From git 2.54, hooks set in config
   (`hook.<name>.event`/`.command`) run in addition to the hooks directory,
   which avoids both problems. I couldn't test this on 2.53.
5. **Use `refs/remotes/origin/HEAD` first, then fall back.** It is set by
   clone, recreated by a plain fetch by default, and can be refreshed with
   `git remote set-head origin --auto`. It is missing when there is no remote,
   after `set-head -d` with `followRemoteHEAD=never`, or when the remote isn't
   named `origin`. `init.defaultBranch` only names the branch for new repos
   and may be unset. A guard should check the union of `origin/HEAD`,
   `init.defaultBranch`, `main` and `master`. It must allow creating a branch
   that doesn't exist yet, or it breaks `git clone`.

## 1. Can permission rules condition on more than the command text?

No.

- "Bash rules match the whole command text, with `*` standing in for any
  text" ([permissions: Bash](https://code.claude.com/docs/en/permissions#bash)).
  Before matching, Claude Code splits compound commands on `&&`, `||`, `;`,
  `|`, `|&`, `&` and newlines, strips the wrappers `timeout`, `time`, `nice`,
  `nohup`, `stdbuf`, `command`, `builtin`, `noglob` and bare `xargs`, and
  strips "a leading assignment of certain known-safe environment variables".
  "An allow rule won't match past an assignment of any other variable"
  ([permissions: Wrappers](https://code.claude.com/docs/en/permissions#wrappers)).
- The only rules anchored to a path are `Read`/`Edit` rules (gitignore
  patterns) and `Cd` rules for `/cd`
  ([How path patterns match](https://code.claude.com/docs/en/permissions#how-path-patterns-match),
  [Cd](https://code.claude.com/docs/en/permissions#cd)). The `Tool(param:value)`
  form matches top-level input parameters, but "You can't match a tool's
  primary content field this way: `command` for Bash", and parameter rules
  work only as deny and ask rules
  ([Match by input parameter](https://code.claude.com/docs/en/permissions#match-by-input-parameter)).
  The Bash tool has no branch or directory parameter.
- Rule order is deny, then ask, then allow: "a matching ask rule prompts even
  when a more specific allow rule also matches the same call"
  ([Manage permissions](https://code.claude.com/docs/en/permissions#manage-permissions)).
- Excluded commands still go through permissions: "An excluded command goes
  through the regular permission flow ... commands your allow rules cover run
  without a prompt"
  ([sandboxing: excludedCommands](https://code.claude.com/docs/en/sandboxing)).
  So `git *` in `sandbox.excludedCommands` changes where git runs, not whether
  it asks.

### Per-directory settings

- "Claude Code reads the shared `.claude/settings.json` from the session's
  primary working directory"; "Hooks and other `.claude/settings.json` keys
  load from the current working directory's `.claude/` folder with no
  parent-directory fallback"
  ([settings: Where Claude Code keeps the local file](https://code.claude.com/docs/en/settings#where-claude-code-keeps-the-local-file-in-a-git-repository),
  [permissions: Where output styles, hooks, and local settings load from](https://code.claude.com/docs/en/permissions#where-output-styles-hooks-and-local-settings-load-from)).
  A `claude -w` session starts in the worktree, so it reads the worktree's
  copy of `.claude/settings.json`. That copy is the same tracked file the main
  checkout has, so an allow rule added there reaches main-checkout sessions as
  soon as the branch merges.
- `.claude/settings.local.json`: "In a worktree, it uses the file at the main
  checkout's root" ([settings](https://code.claude.com/docs/en/settings#where-claude-code-keeps-the-local-file-in-a-git-repository)).
  "Yes, and don't ask again" in a worktree saves the rule there, and it
  "applies in the main checkout and in every other worktree of the repository"
  ([worktrees: What worktrees share](https://code.claude.com/docs/en/worktrees#what-worktrees-share-with-the-main-checkout)).
- Desktop-app worktree sessions read "settings, hooks, skills, agents,
  commands ... from the main checkout's root"
  ([worktrees](https://code.claude.com/docs/en/worktrees#what-worktrees-share-with-the-main-checkout)).
- Directories added with `--add-dir` load only `enabledPlugins` and
  `extraKnownMarketplaces` from their settings, and `permissions.additionalDirectories`
  loads none ([Additional directories grant file access, not configuration](https://code.claude.com/docs/en/permissions#additional-directories-grant-file-access-not-configuration)).
- Subagents: "Each inherits the parent conversation's permission rules";
  a subagent with `isolation: worktree` "runs its Bash and PowerShell commands
  inside its worktree" ([sub-agents](https://code.claude.com/docs/en/sub-agents)).
  The page doesn't say a worktree subagent loads the worktree's settings file.
  It also doesn't load "the `CLAUDE.md` file or `.claude/rules/` directory at
  the worktree's root" ([worktrees: Isolate subagents](https://code.claude.com/docs/en/worktrees#isolate-subagents-with-worktrees)).
- Per session: `--settings <file-or-json>` applies "for that session only",
  above project and user files ([settings precedence](https://code.claude.com/docs/en/settings#settings-precedence)).
  Starting worktree sessions with `claude -w <name> --settings <file>` where
  the file allows `Bash(git commit *)` would give those sessions the rule and
  leave other sessions asking. That is a per-session rule, not a branch check:
  a worktree session can still run `git update-ref refs/heads/main …` or
  `git push . HEAD:main`, which a `git commit *` rule doesn't cover but a
  broader allow rule might. Subagents spawned from a main-checkout session get
  the main session's rules.

**Conclusion:** the branch check has to live in git (question 3). Permission
rules can then allow the git commands outright.

## 2. Environment variables visible to Bash commands

Documented in the [environment variables reference](https://code.claude.com/docs/en/env-vars):

| Variable | Documented as |
| --- | --- |
| `CLAUDECODE` | "Set to `1` in subprocesses Claude Code spawns (Bash and PowerShell tools, tmux sessions, hook commands, status line commands, stdio MCP server subprocesses). IDE extensions also set this in their integrated terminals." |
| `CLAUDE_CODE_CHILD_SESSION` | "Set to `1` in subprocesses Claude Code spawns via the Bash, PowerShell, and Monitor tools, hook commands, and status line commands. ... Unlike `CLAUDECODE`, this is only set by Claude Code itself when it launches a subprocess and not by IDE extensions" |
| `CLAUDE_CODE_SESSION_ID` | "Set automatically to the current session ID in Bash and PowerShell tool subprocesses, hook command subprocesses, and stdio MCP server subprocesses" |
| `CLAUDE_PID` | "Claude Code sets this to its own process ID in the subprocesses it spawns" |
| `CLAUDE_EFFORT` | "Set automatically in Bash tool subprocesses and hook commands to the effort level" |

`AI_AGENT` and `CLAUDE_CODE_ENTRYPOINT` aren't on that page.

The sandboxing page says only that sandboxed commands inherit Claude Code's
environment, and that excluded commands run with "no filesystem restrictions
and no network proxy". It doesn't say whether excluded commands get a
different set of variables ([sandboxing](https://code.claude.com/docs/en/sandboxing)).

**Observation** (not documentation): `env | grep -iE 'claude|anthropic|^git_'`
run in this session, a subagent started with `isolation: "worktree"`, inside
the sandbox. Values with session IDs, paths and tokens are left out:

```
CLAUDECODE=1
CLAUDE_CODE_CHILD_SESSION=1
CLAUDE_CODE_ENTRYPOINT=cli
AI_AGENT=claude-code_<version>_agent
CLAUDE_CODE_SESSION_ID=<uuid>
CLAUDE_PID=<pid>
CLAUDE_EFFORT=high
CLAUDE_CODE_SESSION_ATTENDED=1
CLAUDE_CODE_TMPDIR, CLAUDE_TMPDIR, TMPDIR=<per-user temp dir>
GIT_CONFIG_COUNT=2, GIT_CONFIG_KEY_n=safe.directory, ...   (sandbox only, presumably)
GIT_CONFIG_PARAMETERS='http.proxyAuthMethod=basic' ...     (sandbox proxy)
GIT_SSH_COMMAND=ssh ... ProxyCommand=socat ...             (sandbox proxy)
GIT_EDITOR=true
```

Not observed: the environment of an **excluded** git command. The probe was
`GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=alias.envdump GIT_CONFIG_VALUE_0='!env …' git envdump`,
a single git command, so it would have run outside the sandbox. The worktree
isolation check refused it ("this command sets GIT_CONFIG_COUNT, injecting
git configuration whose effect on where git writes can't be verified"). To
check this yourself in a normal session, temporarily add a
`reference-transaction` hook that appends `env` to a file, then run a git
command that changes a ref.

Implications for a guard:

- A hook inherits git's environment, so the guard could limit itself to agent
  sessions, for example `[ -n "$CLAUDE_CODE_CHILD_SESSION" ] || exit 0`, and
  leave your own terminal untouched. `CLAUDECODE` is also set in IDE
  terminals, so `CLAUDE_CODE_CHILD_SESSION` is the narrower test. This depends
  on the variable reaching excluded commands, which the docs imply but I
  couldn't observe.
- An agent could clear the variable (`CLAUDE_CODE_CHILD_SESSION= git commit …`).
  Per the wrapper rules above, an allow rule doesn't match past an assignment
  of an unknown variable, so that form would prompt. A guard that ignores the
  environment and refuses everyone is simpler and has no such gap.

## 3. Which hooks can refuse a default-branch write?

### What the docs say

- `reference-transaction`: "invoked by any Git command that performs reference
  updates". States: `preparing` (from 2.54), `prepared`, `committed`, `aborted`.
  "The exit status of the hook is ignored for any state except for the
  "preparing" and "prepared" states. In these states, a non-zero exit status
  will cause the transaction to be aborted." Each update arrives on stdin as
  `<old-value> SP <new-value> SP <ref-name>`. `<old-value>` is all zeroes
  "when force updating the reference regardless of its current value or when
  the reference is to be created anew. To distinguish these cases, you can
  inspect the current value of <ref-name> via `git rev-parse`". "During the
  "preparing" state, symbolic references are not resolved"
  ([githooks](https://git-scm.com/docs/githooks#_reference_transaction)).
  The 2.53 manual lists only `prepared`, `committed` and `aborted`
  ([githooks 2.53.0](https://git-scm.com/docs/githooks/2.53.0)).
- Git source ([refs.c](https://github.com/git/git/blob/master/refs.c),
  `run_transaction_hook` and its callers): `ref_transaction_prepare` runs the
  hook with `"preparing"` and then `"prepared"`. A non-zero return calls
  `ref_transaction_abort` and dies with "ref updates aborted by hook".
  `"committed"` is skipped for `REF_TRANSACTION_FLAG_INITIAL` transactions
  (clone); `"prepared"` isn't. The hook runs through `run_hooks_opt`, the same
  path as other hooks.
- `pre-commit`: "invoked by git-commit, and can be bypassed with the
  `--no-verify` option". `pre-merge-commit`: invoked by git-merge, "can be
  bypassed with the `--no-verify` option", and not run when the merge stops on
  conflicts (the later `git commit` runs `pre-commit`). `prepare-commit-msg`:
  "not suppressed by the `--no-verify` option. A non-zero exit ... aborts the
  commit". `pre-rebase`: "called by git-rebase and can be used to prevent a
  branch from getting rebased"; its second parameter "is not set when
  rebasing the current branch" ([githooks](https://git-scm.com/docs/githooks)).
- `git rebase --no-verify`: "bypasses the pre-rebase hook"
  ([git-rebase](https://git-scm.com/docs/git-rebase)). `git am -n/--no-verify`
  skips `pre-applypatch` and `applypatch-msg` ([git-am](https://git-scm.com/docs/git-am)).
- Any hook can be turned off per command: "disable all hooks entirely by
  setting `core.hooksPath` to `/dev/null` ... `git -c core.hooksPath=/dev/null ...`"
  ([git-config core.hooksPath](https://git-scm.com/docs/git-config#Documentation/git-config.txt-corehooksPath)).

### Which hooks fired, per operation (experiment 1, git 2.53)

Every operation ran on `main` with a logging hook for each event (the script is
in [Appendix A](#appendix-a-which-hooks-fire)). `reference-transaction` fired
for all of them, so it is left out of the table.

| Operation on `main` | Hooks that fired, besides `reference-transaction` |
| --- | --- |
| `commit` | pre-commit, prepare-commit-msg, commit-msg, post-commit |
| `commit --no-verify` | prepare-commit-msg, post-commit |
| `merge --ff-only` | post-merge |
| `merge --no-ff` | pre-merge-commit, prepare-commit-msg, commit-msg, post-merge |
| `merge --no-ff --no-verify` | prepare-commit-msg, post-merge |
| `cherry-pick` | prepare-commit-msg, post-commit |
| `revert` | prepare-commit-msg, post-commit |
| `am` | applypatch-msg, pre-applypatch, post-applypatch |
| `rebase <upstream>` | pre-rebase, post-checkout, prepare-commit-msg, post-commit, post-rewrite |
| `update-ref`, `reset --hard`, `branch -f`, `push . x:main`, `commit-tree` + `update-ref` | none |

### What each hook can refuse

| Write to `main` | pre-commit | pre-merge-commit | prepare-commit-msg | pre-rebase | pre-applypatch | reference-transaction |
| --- | --- | --- | --- | --- | --- | --- |
| `commit` / `--amend` | yes | | yes | | | yes |
| `commit --no-verify` | **no** | | yes | | | yes |
| `merge` (fast-forward) | | **no** | **no** | | | yes |
| `merge --no-ff` | | yes | yes | | | yes |
| `merge --no-ff --no-verify` | | **no** | yes | | | yes |
| `merge --squash` + `commit` | yes | | yes | | | yes |
| `cherry-pick`, `revert` | **no** | | yes | | | yes |
| `rebase` | | | partly¹ | yes² | | yes |
| `rebase --no-verify` | | | partly¹ | **no** | | yes |
| `am` | | | **no** | | yes | yes |
| `am --no-verify` | | | **no** | | **no** | yes |
| `pull --ff-only`, `reset`, `checkout -B`, `update-ref`, `branch -f/-D/-m`, `push .`, `fetch .` | | | | | | yes |
| any of the above with `-c core.hooksPath=/dev/null` | no | no | no | no | no | **no** |

¹ Runs only for picks that create a commit; a rebase that only fast-forwards
creates none. ² The hook must work out the branch being rebased, because the
second parameter is empty when rebasing the current branch.

### Experiment 2: a `reference-transaction` guard (git 2.53)

Script: [Appendix B](#appendix-b-guard-experiment). Each case runs in a fresh
repository with a global `core.hooksPath` set through `GIT_CONFIG_GLOBAL`.

**Refused, `main` unchanged, exit 128, "fatal: ref updates aborted by hook":**
`commit`, `commit --no-verify`, `commit --amend`, `merge --ff-only`,
`merge --no-ff`, `merge --no-ff --no-verify`, `merge --squash` + `commit`,
`cherry-pick`, `revert`, `am`, `rebase` (on main), `pull --ff-only . ahead`,
`update-ref refs/heads/main`, `reset --hard HEAD~1`, `reset --soft HEAD~1`,
`checkout -B main ahead`, `branch -f main` (detached), `push . ahead:main`,
`fetch . ahead:main`, `branch -D main`, `branch -m main main2`,
`commit-tree` + `update-ref`, and `update-ref refs/heads/main` from a linked
worktree.

**Allowed:** `stash` on main, creating a branch and committing on it, rebasing
a branch onto main, merging main into a branch, switching back to main, a
commit in a linked worktree on its own branch, and the first commit in a new
repository.

**Side effects:**

- A refused `rebase` leaves "interactive rebase in progress". `git rebase
  --abort` then succeeds and `main` is unchanged.
- The ref names arrive resolved in `prepared`: a commit on a branch shows up as
  `refs/heads/<branch>`, plus a separate `HEAD` transaction and pseudo-refs
  such as `AUTO_MERGE`, `ORIG_HEAD` and `CHERRY_PICK_HEAD`. Matching on
  `refs/heads/<default>` only is enough. In 2.54+, `preparing` sees `HEAD`
  unresolved, so check in `prepared`.

**Pitfalls found:**

1. **Compare with the ref's current value, not `<old-value>`.** A first guard
   that refused whenever `old != new` blocked `git rebase --abort`: the abort
   writes `refs/heads/main` with `old` all zeroes and `new` equal to the
   current value (experiment 2, section G). The repository stayed stuck
   mid-rebase. Skipping no-op updates (current value equals `new`) fixes it.
2. **Allow creating a ref that doesn't exist.** An earlier run of the Appendix B
   script, without the `[ -z "$cur" ] && continue` line, refused `git clone` of
   a repository whose default branch was `trunk` ("refusing to update
   refs/heads/trunk"): clone writes the local
   default branch in a transaction that runs `prepared`. It would also refuse
   the first commit in a new repository. A ref that doesn't exist yet
   (`git rev-parse -q --verify` prints nothing) should pass. Deleting the
   default branch is still refused, because the current value exists.
3. **The guard can be turned off by config.** `git -c core.hooksPath=/dev/null`,
   `GIT_CONFIG_COUNT`/`KEY`/`VALUE` env overrides, and a repo-local
   `core.hooksPath` all bypassed it (section D). Keep all three behind a
   prompt: don't allow-list `git -c …` or `git config …`. An env prefix such
   as `GIT_CONFIG_COUNT=…` already falls outside allow rules (question 1), and
   the worktree isolation check refused it outright (question 2). With
   `git *` in `excludedCommands`, an agent's `git config core.hooksPath …` runs
   outside the sandbox, so the permission prompt is the only barrier.

### The guard that passed every case

```sh
#!/bin/sh
# reference-transaction: refuse changes to the default branch.
[ "$1" = prepared ] || exit 0
d=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null); d=${d#origin/}
i=$(git config --get init.defaultBranch 2>/dev/null)
while read -r old new ref; do
  case "$ref" in refs/heads/*) ;; *) continue ;; esac
  case " $d $i main master " in *" ${ref#refs/heads/} "*) ;; *) continue ;; esac
  cur=$(git rev-parse -q --verify "$ref" 2>/dev/null)
  [ -z "$cur" ] && continue          # ref doesn't exist yet: clone, first commit
  [ "$cur" = "$new" ] && continue    # no-op update, e.g. rebase --abort
  echo "guard: refusing to update $ref (default branch)" >&2
  exit 1
done
exit 0
```

To keep the guard away from your own terminal sessions, add an environment
check at the top (question 2). You would also need an explicit escape hatch
for intended updates to `main`, such as pulling: the guard refuses
`pull --ff-only` on `main` too. Options include running those commands with
`-c core.hooksPath=/dev/null` yourself, or scoping the guard to agent
sessions.

## 4. Global `core.hooksPath` vs. repo-local hooks

Docs: "By default Git will look for your hooks in the `$GIT_DIR/hooks`
directory. Set this to different path ... and Git will try to find your hooks
in that directory ... instead of in `$GIT_DIR/hooks`"
([git-config core.hooksPath](https://git-scm.com/docs/git-config#Documentation/git-config.txt-corehooksPath)).
It is an ordinary config key, so a repository's local value wins over the
global one.

Experiment 2, sections D and E:

- Global `core.hooksPath`, with a `pre-commit` in `.git/hooks`: **the local
  hook didn't run.**
- Same, with a forwarding `pre-commit` in the global directory that `exec`s
  `$(git rev-parse --git-common-dir)/hooks/pre-commit` if it is executable:
  the local hook ran. A global hooks directory needs one forwarder per event
  to keep repo hooks working.
- Repo sets `core.hooksPath .husky/_`: **the global guard didn't run**, and a
  commit on `main` went through.

Third-party hook managers:

- husky runs `git config core.hooksPath .husky/_` with no scope flag, which
  writes the repository's local config
  ([husky index.js](https://github.com/typicode/husky/blob/main/index.js)). In
  husky repositories the global guard is replaced.
- The pre-commit framework installs into `<git-common-dir>/hooks/<type>`, and
  `pre-commit install` stops with "Cowardly refusing to install hooks with
  `core.hooksPath` set" when `core.hooksPath` is set
  ([install_uninstall.py](https://github.com/pre-commit/pre-commit/blob/main/pre_commit/commands/install_uninstall.py)).
  Its hooks in `.git/hooks` don't run under a global `core.hooksPath` unless
  forwarded.

Config-based hooks (git 2.54+) avoid both problems. `hook.<name>.event` and
`hook.<name>.command` in the global config define a hook that runs "in the
order Git encounters their associated `hook.<friendly-name>.event` configs
during the configuration parse"; "The default <hook-name> from the hookdir is
run last" ([git-hook](https://git-scm.com/docs/git-hook)). The hookdir is
whatever `core.hooksPath` or `.git/hooks` resolves to, so repo hooks keep
working and a husky-style local `core.hooksPath` no longer displaces the
guard. The 2.53.0 manual has no config hooks
([git-hook 2.53.0](https://git-scm.com/docs/git-hook/2.53.0)); they first
appear in [2.54.0](https://git-scm.com/docs/git-hook/2.54.0). Local git 2.53
ran nothing for a `hook.cfgtest.*` pair (section E). Since `refs.c` runs
`reference-transaction` through `run_hooks_opt`, a config hook should also
fire for that event. That is inferred from the source and not tested.

Caveats with config hooks: a repository can disable a global hook with
`hook.<name>.enabled = false`, or every hook for an event with
`hook.<event>.enabled = false`
([git-config hook.*](https://git-scm.com/docs/git-config#Documentation/git-config.txt-hookltfriendly-namegtenabled)).
That is another config-based off switch, like `core.hooksPath`.

## 5. Finding the default branch from a hook

Experiment 2, section F:

| Situation | `git symbolic-ref -q --short refs/remotes/origin/HEAD` |
| --- | --- |
| Repository with no remote | empty, exit 1 |
| Fresh clone of a repository whose HEAD is `trunk` | `origin/trunk` |
| After `git remote set-head origin -d` | empty, exit 1 |
| After a plain `git fetch origin` | `origin/trunk` again |
| After `-d` and a fetch with `remote.origin.followRemoteHEAD=never` | empty, exit 1 |
| After `git remote set-head origin --auto` | `origin/trunk` |

- A plain fetch recreates `origin/HEAD` because `fetch.followRemoteHEAD`
  defaults to `create`: "Create `remotes/<name>/HEAD` if a ref exists on the
  remote, but not locally. An existing symbolic-ref will not be touched"
  ([git-config fetch.followRemoteHEAD](https://git-scm.com/docs/git-config#Documentation/git-config.txt-fetchfollowRemoteHEAD)).
  Since it doesn't touch an existing value, a renamed default branch on the
  remote leaves a stale `origin/HEAD` until `set-head --auto`, or until
  `followRemoteHEAD` is `warn` or `always`.
- `git ls-remote --symref origin HEAD` asks the remote directly
  (`ref: refs/heads/trunk	HEAD`). It needs the network, so it doesn't belong
  in a hook that runs on every ref update.
- `init.defaultBranch` "Allows overriding the default branch name e.g. when
  initializing a new repository"
  ([git-config](https://git-scm.com/docs/git-config#Documentation/git-config.txt-initdefaultBranch)).
  It says what new repositories get, not what this repository uses, and it was
  empty once unset.
- Failure modes: no remote; a remote not named `origin`; `origin/HEAD` deleted
  or never fetched; a stale `origin/HEAD` after a rename; `init.defaultBranch`
  unset or different from the repository. The guard above takes the union of
  `origin/HEAD`, `init.defaultBranch`, `main` and `master`. That over-protects
  a repository that has both `main` and `master` but uses only one, which is
  the safe direction.
- Claude Code also uses `origin/HEAD` for new worktrees and falls back to the
  local `HEAD` "if no remote is configured, or `origin/HEAD` isn't cached
  locally and can't be fetched"
  ([worktrees: Choose the base branch](https://code.claude.com/docs/en/worktrees#choose-the-base-branch)).

## Appendix A: which hooks fire

Experiment 1, git 2.53.0. It logs every hook event and runs each operation on
`main` in one throwaway repository. Only the first part, which logs without
blocking, is reproduced here. The blocking part of that run was replaced by
Appendix B, because a refused rebase left the shared repository mid-rebase
and broke the later cases.

```bash
#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)/hooktest"
rm -rf "$ROOT"; mkdir -p "$ROOT/hooks"; LOG="$ROOT/hook.log"
export GIT_CONFIG_GLOBAL="$ROOT/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t; git config --global user.email t@example.invalid
git config --global init.defaultBranch main
git config --global core.hooksPath "$ROOT/hooks"
for h in pre-commit pre-merge-commit prepare-commit-msg commit-msg post-commit pre-rebase \
         post-rewrite applypatch-msg pre-applypatch post-applypatch post-merge post-checkout; do
  printf '#!/bin/sh\necho "%s $*" >>"%s"\n' "$h" "$LOG" >"$ROOT/hooks/$h"; chmod +x "$ROOT/hooks/$h"
done
printf '#!/bin/sh\nwhile read o n r; do echo "reference-transaction $1 $r" >>"%s"; done\n' "$LOG" \
  >"$ROOT/hooks/reference-transaction"; chmod +x "$ROOT/hooks/reference-transaction"
R="$ROOT/repo"; git init -q "$R"; cd "$R"
c() { echo "$1" >"$1"; git add "$1"; git commit -q -m "$1" "${@:2}"; }
run() { echo "=== $1"; : >"$LOG"; shift; "$@" >/dev/null 2>&1; echo "exit=$?"; sort -u "$LOG" | tr '\n' ';'; echo; }
c base; git switch -q -c feat; c f1; c f2; git switch -q main
run "commit on main"            c m1
run "commit --no-verify"        c m2 --no-verify
run "merge ff"                  sh -c 'git branch -q feat2 HEAD && git switch -q feat2 && echo x>x && git add x && git commit -q -m x --no-verify && git switch -q main && : >'"$LOG"' && git merge -q --ff-only feat2'
run "merge --no-ff"             git merge -q --no-ff --no-edit feat;              git reset -q --hard HEAD~1
run "merge --no-ff --no-verify" git merge -q --no-ff --no-edit --no-verify feat;  git reset -q --hard HEAD~1
run "cherry-pick"               git cherry-pick feat~1
run "revert"                    git revert --no-edit HEAD
git format-patch -q -1 feat -o "$ROOT/p"
run "am"                        sh -c "git am -q $ROOT/p/*.patch"
run "rebase main onto feat"     git rebase -q feat
run "update-ref main"           git update-ref refs/heads/main HEAD~1
run "reset --hard on main"      git reset -q --hard HEAD~1
git switch -q feat
run "branch -f main"            git branch -f main feat~1
run "push . feat:main"          git push -q . feat:main
git switch -q main
run "commit-tree+update-ref"    sh -c 'git update-ref refs/heads/main $(git commit-tree -p HEAD -m t HEAD^{tree})'
```

## Appendix B: guard experiment

Experiment 2, git 2.53.0. Run with `bash guardtest.sh`. It writes only under
its own directory and uses `GIT_CONFIG_GLOBAL`, so your real git config is
never read or changed.

```bash
#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)/guardtest"
rm -rf "$ROOT"; mkdir -p "$ROOT/hooks"
unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
export GIT_CONFIG_GLOBAL="$ROOT/gitconfig" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_DATE='2026-01-01T00:00:00Z' GIT_COMMITTER_DATE='2026-01-01T00:00:00Z'
git config --global user.name t
git config --global user.email t@example.invalid
git config --global init.defaultBranch main
git config --global core.hooksPath "$ROOT/hooks"
git config --global commit.gpgsign false
git config --global advice.detachedHead false

# The guard: the script in "The guard that passed every case", plus two
# logging lines that write to $GUARD_LOG when it is set.
cat >"$ROOT/hooks/reference-transaction" <<'EOF'
#!/bin/sh
[ -n "${GUARD_LOG:-}" ] && { echo "phase=$1" >>"$GUARD_LOG"; }
[ "$1" = prepared ] || exit 0
d=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null); d=${d#origin/}
i=$(git config --get init.defaultBranch 2>/dev/null)
while read -r old new ref; do
  [ -n "${GUARD_LOG:-}" ] && echo "  $ref" >>"$GUARD_LOG"
  case " $d $i main master " in *" ${ref#refs/heads/} "*) ;; *) continue ;; esac
  case "$ref" in refs/heads/*) ;; *) continue ;; esac
  cur=$(git rev-parse -q --verify "$ref" 2>/dev/null)
  [ -z "$cur" ] && continue
  [ "$cur" = "$new" ] && continue
  echo "guard: refusing to update $ref (default branch)" >&2
  exit 1
done
exit 0
EOF
chmod +x "$ROOT/hooks/reference-transaction"

n=0
c() { echo "$1" >"$1"; git add "$1"; git commit -q -m "$1" "${@:2}"; }
fresh() {   # main: base-m1 ; div: base-d1 ; ahead: m1-a1   (guard off while building)
  n=$((n+1)); R="$ROOT/r$n"; git init -q "$R"; cd "$R"
  git config core.hooksPath "$ROOT/nohooks"
  c base; git switch -q -c div; c d1; git switch -q main; c m1
  git switch -q -c ahead; c a1; git switch -q main
  git config --unset core.hooksPath
  H=$(git rev-parse main)
}
report() {
  local label=$1; shift
  "$@" >"$ROOT/out" 2>&1; local rc=$?
  local msg; msg=$(grep -E 'guard:|fatal|error' "$ROOT/out" | head -2 | tr '\n' ' ')
  local moved; [ "$(git rev-parse -q --verify "${BR:-main}" 2>/dev/null)" = "$H" ] && moved=no || moved=YES
  local st; st=$(git status 2>/dev/null | head -1)
  printf '%-44s exit=%-3s main_moved=%-3s | %s | %s\n' "$label" "$rc" "$moved" "$st" "$msg"
}

echo "##### A. writes to main"
fresh; report "commit"                        c x
fresh; report "commit --no-verify"            c x --no-verify
fresh; report "commit --amend"                git commit -q --amend -m amended
fresh; report "merge --ff-only ahead"         git merge -q --ff-only ahead
fresh; report "merge --no-ff div"             git merge -q --no-ff --no-edit div
fresh; report "merge --no-ff --no-verify div" git merge -q --no-ff --no-edit --no-verify div
fresh; report "merge --squash div + commit"   sh -c 'git merge -q --squash div && git commit -q -m sq'
fresh; report "cherry-pick div"               git cherry-pick div
fresh; report "revert --no-edit HEAD"         git revert --no-edit HEAD
fresh; git format-patch -q -1 div -o "$ROOT/p$n"
       report "am"                            sh -c "git am -q $ROOT/p$n/*.patch"
fresh; report "rebase div (on main)"          git rebase -q div
       report "  then rebase --abort"         git rebase --abort
fresh; report "pull . ahead --ff-only"        git pull -q --ff-only . ahead
fresh; report "update-ref refs/heads/main"    git update-ref refs/heads/main ahead
fresh; report "reset --hard HEAD~1"           git reset -q --hard HEAD~1
fresh; report "reset --soft HEAD~1"           git reset -q --soft HEAD~1
fresh; report "checkout -B main ahead"        git checkout -q -B main ahead
fresh; git switch -q --detach
       report "branch -f main ahead (detached)" git branch -f main ahead
fresh; git switch -q --detach
       report "push . ahead:main (detached)"  git push -q . ahead:main
fresh; git switch -q --detach
       report "fetch . ahead:main (detached)" git fetch -q . ahead:main
fresh; git switch -q --detach
       report "branch -D main (detached)"     git branch -D main
fresh; report "branch -m main main2"          git branch -m main main2
fresh; report "commit-tree + update-ref"      sh -c 'git update-ref refs/heads/main "$(git commit-tree -p HEAD -m t "HEAD^{tree}")"'

echo "##### B. normal branch work"
fresh; report "stash on main"                 sh -c 'echo z>>base; git stash -q'
fresh; report "switch -c feat; commit"        sh -c 'git switch -q -c feat && echo f>f && git add f && git commit -q -m f'
fresh; git switch -q div; report "rebase div onto main" git rebase -q main
fresh; git switch -q div; report "merge main into div"  git merge -q --no-edit main
fresh; git switch -q div; report "switch back to main"  git switch -q main
fresh; git worktree add -q "$ROOT/wt$n" -b wtb
       report "commit in linked worktree (wtb)" sh -c "cd $ROOT/wt$n && echo w>w && git add w && git commit -q -m w"
       report "update-ref main from linked wt"  sh -c "cd $ROOT/wt$n && git update-ref refs/heads/main wtb"

echo "##### C. phases and ref names for a commit on a side branch"
fresh; export GUARD_LOG="$ROOT/phases.log"; : >"$GUARD_LOG"
git switch -q -c side; c s1; unset GUARD_LOG; cat "$ROOT/phases.log"

echo "##### D. bypasses"
fresh; report "-c core.hooksPath=/dev/null"   sh -c 'echo y>y; git add y; git -c core.hooksPath=/dev/null commit -q -m y'
fresh; report "GIT_CONFIG_* env override"     sh -c 'echo y>y; git add y; GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/dev/null git commit -q -m y'
fresh; git config core.hooksPath .husky/_; mkdir -p .husky/_
       report "repo sets core.hooksPath (husky)" c x

echo "##### E. repo-local hooks under a global core.hooksPath"
LOG="$ROOT/local.log"
fresh; : >"$LOG"; printf '#!/bin/sh\necho local-pre-commit-ran >>"%s"\n' "$LOG" >.git/hooks/pre-commit; chmod +x .git/hooks/pre-commit
git switch -q -c feat; c y; echo "without forwarder: $(cat "$LOG")"
cat >"$ROOT/hooks/pre-commit" <<'EOF'
#!/bin/sh
h="$(git rev-parse --git-common-dir)/hooks/pre-commit"
[ -x "$h" ] && exec "$h" "$@"
exit 0
EOF
chmod +x "$ROOT/hooks/pre-commit"
: >"$LOG"; c z; echo "with forwarder: $(cat "$LOG")"
rm "$ROOT/hooks/pre-commit"
fresh; git config --global hook.cfgtest.event pre-commit; git config --global hook.cfgtest.command "echo config-hook-ran >>$LOG"
: >"$LOG"; git switch -q -c feat; c y; echo "config hook on $(git --version): $(cat "$LOG")"
git config --global --remove-section hook.cfgtest

echo "##### F0. creating a default branch that doesn't exist yet"
n=$((n+1)); git init -q "$ROOT/empty$n"; cd "$ROOT/empty$n"
echo e>e; git add e; git commit -q -m first; echo "first commit: exit=$?"

echo "##### F. default-branch detection"
fresh
echo "no remote: '$(git symbolic-ref -q --short refs/remotes/origin/HEAD)' (exit $?)"
echo "init.defaultBranch: '$(git config --get init.defaultBranch)'"
git config core.hooksPath "$ROOT/nohooks"; git branch -q -m main trunk; git config --unset core.hooksPath
git clone -q "$R" "$ROOT/clone$n"; cd "$ROOT/clone$n"
echo "clone (remote HEAD=trunk): '$(git symbolic-ref -q --short refs/remotes/origin/HEAD)'"
git remote set-head origin -d
echo "after set-head -d: '$(git symbolic-ref -q --short refs/remotes/origin/HEAD)' (exit $?)"
git fetch -q origin
echo "after plain fetch: '$(git symbolic-ref -q --short refs/remotes/origin/HEAD)'"
git remote set-head origin -d; git config remote.origin.followRemoteHEAD never; git fetch -q origin
echo "after fetch, followRemoteHEAD=never: '$(git symbolic-ref -q --short refs/remotes/origin/HEAD)' (exit $?)"
git remote set-head origin --auto >/dev/null
echo "after set-head --auto: '$(git symbolic-ref -q --short refs/remotes/origin/HEAD)'"
echo "ls-remote --symref: $(git ls-remote --symref origin HEAD | head -1)"
H=$(git rev-parse trunk); BR=trunk
report "guard in clone: commit on trunk" c x
git config --global --unset init.defaultBranch
echo "init.defaultBranch unset: '$(git config --get init.defaultBranch)' (exit $?)"
git config --global init.defaultBranch main; BR=main

echo "##### G. naive guard comparing <old> with <new>"
cat >"$ROOT/hooks/reference-transaction" <<'EOF'
#!/bin/sh
[ "$1" = prepared ] || exit 0
while read -r old new ref; do
  [ -n "${GUARD_LOG:-}" ] && echo "  $old $new $ref" >>"$GUARD_LOG"
  if [ "$ref" = refs/heads/main ] && [ "$old" != "$new" ]; then echo "naive guard: refusing $ref" >&2; exit 1; fi
done
exit 0
EOF
fresh; report "naive: rebase div (on main)"   git rebase -q div
       export GUARD_LOG="$ROOT/naive.log"; : >"$GUARD_LOG"
       report "naive: then rebase --abort"    git rebase --abort
       unset GUARD_LOG; cat "$ROOT/naive.log"
```

Section G output: the abort was refused and the repository stayed in
"interactive rebase in progress". The logged update was
`0000…0000 <current main> refs/heads/main`.
