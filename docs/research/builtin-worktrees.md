# Claude Code's built-in worktrees

Research for [#4](https://github.com/richardoberkofler/dotfiles/issues/4), part of the map [#1 Worktrees in sibling folders from within Claude Code](https://github.com/richardoberkofler/dotfiles/issues/1).

Question: what can Claude Code's built-in worktree feature do, how does a session use it, can a `WorktreeCreate`/`WorktreeRemove` hook put the worktree in a sibling folder (`../<repo>-worktrees/<name>`), and does the sandbox then treat that worktree as the session's own?

Researched on 2026-12-01 against Claude Code **v2.1.333** (observed: `AI_AGENT=claude-code_2-1-333_agent` in the session environment), the docs at code.claude.com, and the [CHANGELOG](https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md).

Source labels:

- **[docs: page#section]**: code.claude.com/docs/en/&lt;page&gt;
- **[changelog vX]**: the anthropics/claude-code CHANGELOG entry for that version
- **[observed]**: seen in a subagent session started with `isolation: "worktree"` under this repo's global settings (sandbox on, `blockReadsOutsideWorkingDirectories` and `blockWritesOutsideWorkingDirectories` on, `git *` in `excludedCommands`)
- **[unverified]**: inferred; needs a settings change or a hook to confirm

## Short answer

- **Default location and names**: `<repo>/.claude/worktrees/<name>` on branch `worktree-<name>`. Subagent worktrees are named `agent-<id>` [docs: worktrees; observed].
- **No base-directory setting for the CLI.** `worktree.location` exists but only the desktop app's SSH sessions read it [docs: settings-reference#worktree-location]. The only way to a sibling folder is a `WorktreeCreate` hook, which replaces git worktree creation entirely and may return any absolute, normalized path [docs: hooks#worktreecreate; docs: worktrees#replace-worktree-creation-with-a-hook].
- **What an agent can trigger by itself mid-session**: with this repo's settings, only a **subagent with `isolation: "worktree"`** (Agent tool parameter or agent frontmatter). `EnterWorktree`/`ExitWorktree` exist but are removed while `permissions.blockWritesOutsideWorkingDirectories` is on, which it is here [docs: settings-reference#permissions-blockwritesoutsideworkingdirectories; observed]. `claude --worktree` is a launch flag, so the user has to start it.
- **Sandbox and hook-created sibling worktrees: not documented, unverified.** The docs say the sandbox re-opens "worktrees Claude Code creates in the session" and keeps the shared `.git` writable when the working directory is a linked worktree. Neither passage says whether a worktree whose path came from a hook counts as created by Claude Code. Indirect evidence points to yes for the worktree a session or subagent runs in, but a hook-created sibling worktree has to be tested. A procedure is at the end.
- **Cleanup caveat for hooks**: when a subagent finishes, Claude Code keeps a hook-created worktree and doesn't run `WorktreeRemove`. The periodic sweep doesn't touch it either. Inside the sandbox an agent can't remove a sibling worktree, so subagent worktrees in a sibling folder leak until the user removes them in a terminal [docs: hooks#worktreeremove].

## 1. Where, how named, which branch

| Entry point | Folder | Branch | Source |
| :- | :- | :- | :- |
| `claude --worktree <name>` / `-w` | `<repo>/.claude/worktrees/<name>` | `worktree-<name>` | docs: worktrees#start-claude-in-a-worktree |
| `claude -w` without a name | generated name such as `bright-running-fox` | `worktree-<generated>` | docs: worktrees |
| `claude -w "#1234"` or a PR/MR URL | `.claude/worktrees/pr-1234` | from the fetched PR head | docs: worktrees#branch-from-a-pull-request |
| Subagent with `isolation: "worktree"` | `<repo>/.claude/worktrees/agent-<id>` | `worktree-agent-<id>` | observed |
| `EnterWorktree` (no `path`) | under `.claude/worktrees/` | `worktree-<name>` | docs: tools-reference#enterworktree-tool-behavior |

- **Base commit**: `worktree.baseRef` is `"fresh"` (default, `origin/<default-branch>`, fetched if older than 24 h) or `"head"` (local `HEAD`; inside a worktree that worktree's `HEAD`). It can't name a branch [docs: worktrees#choose-the-base-branch]. Subagent worktrees use the same base [docs: worktrees#isolate-subagents-with-worktrees].
- **Reusing a name**: if `.claude/worktrees/<name>` exists, `--worktree <name>` opens it instead of creating a new one. With `"fresh"` and the sandbox **off**, a clean worktree without its own commits is reset to the default branch. With the sandbox on, it reopens at its old tip [docs: worktrees#reuse-a-worktree-name].
- **Recorded metadata** [observed]: Claude Code writes a `CLAUDE_BASE` file (the base commit) into `.git/worktrees/agent-<id>/`. It also locks the worktree with the reason `claude agent agent-<id> (pid … start …)`. The docs confirm the lock: it stops concurrent cleanup from removing an agent's worktree during its first run [docs: worktrees#worktree-locks-and-manual-removal].
- `.worktreeinclude` (gitignore syntax) copies gitignored files such as `.env` into every worktree Claude Code creates with git. A hook replaces this, so the hook has to copy them itself [docs: worktrees#copy-gitignored-files-into-worktrees].
- Other settings: `worktree.sparsePaths` and `worktree.symlinkDirectories` [docs: settings-reference#worktree].
- Add `.claude/worktrees/` to `.gitignore` [docs: worktrees]. Default worktrees live inside the repo, which is why a vault opened in Obsidian sees them (see [#5](https://github.com/richardoberkofler/dotfiles/issues/5)).

## 2. Entry points, and which an agent can trigger itself

| Entry point | Who triggers it | Approval | Available under this repo's settings? |
| :- | :- | :- | :- |
| `claude --worktree <name>` / `-w` | user, at launch | workspace trust only | yes |
| `claude --bg --worktree`, background sessions | user | none | yes. Without `--worktree`, a background session needs `EnterWorktree` and so can't edit [docs: worktrees#claude-has-no-enterworktree-tool] |
| `EnterWorktree` tool ("work in a worktree") | Claude, mid-session | none for a new worktree or a path under `.claude/worktrees/`. A `path` outside it always prompts: no allow rule suppresses that prompt, only `bypassPermissions` skips it [docs: worktrees#ask-claude-to-create-a-worktree; changelog 2.1.206] | **no**: removed or refused while `blockWritesOutsideWorkingDirectories` is on [docs: tools-reference; observed: not in the tool list] |
| `ExitWorktree` tool | Claude | asks before removing a worktree that may hold work [changelog 2.1.327] | **no**, same reason. Never available to `isolation: worktree` subagents [docs: tools-reference] |
| Agent tool with `isolation: "worktree"` | Claude, mid-session | the Agent tool needs no permission. Gate it with `Agent(isolation:worktree)` in `ask` or `deny` [docs: permissions#tool-specific-permission-rules] | **yes** (this session was started this way) |
| Agent definition frontmatter `isolation: worktree` (`.claude/agents/*.md`, `~/.claude/agents/*.md`) | Claude, whenever it picks that agent | as above | yes |
| `/batch` (bundled skill), workflows, `/fork`, `claude remote-control` worktree mode | Claude or the user | n/a | `/batch` and workflows are off here (`disableBundledSkills`, `disableWorkflows`), as is remote control |

There is no `/worktree` slash command [docs: commands].

Notes on the subagent route:

- A subagent in a worktree is **isolated** [docs: worktrees#how-claude-code-enforces-isolation]. Edits to the main checkout are refused, as are commands whose working directory resolves there and git redirected there (`git -C`, `--git-dir`, `GIT_DIR`, `cd <main> && git …`). So is any Bash command whose git use can't be verified from the text. Observed: `cd <main-checkout> && ls …` and a command that defined shell functions were both refused with "Split it into plain, separate commands". Plain non-git writes into the main checkout are not refused by these checks (observed: `touch <main-checkout>/x` succeeded in the sandbox).
- The subagent takes its instruction files from the main conversation, and for a default-location worktree does not load the worktree's own `CLAUDE.md` [docs: worktrees#isolate-subagents-with-worktrees].
- Under `blockWritesOutsideWorkingDirectories`, a subagent's file edits are refused when its worktree sits outside the working directories [docs: settings-reference#what-the-write-block-refuses-and-what-stays-writable]. A sibling worktree would therefore need its folder in `additionalDirectories` in **user** settings, or `--add-dir`. Directories added only in repository settings don't count.

### What `CLAUDE.md` needs to say

Under the current settings:

1. To isolate work, spawn a subagent with `isolation: "worktree"`, or use a named agent whose frontmatter sets it. Never run `git worktree add/move/remove` yourself.
2. If the main session itself should work in a worktree, ask the user to restart with `claude -w <name>`. Mid-session there is no `EnterWorktree`.
3. Inside a worktree, run git as plain single commands from the worktree root: no `git -C`, no `cd <elsewhere> && git`, no shell functions or computed command names. The isolation checks refuse those.
4. Commit, and push if wanted, before finishing. A worktree with commits is kept. If the branch should have a meaningful name, `git switch -c <name>` inside the worktree. This worked here: the branch of this research was created that way.
5. Report the worktree path and branch in the final message, because a hook-created subagent worktree is never removed automatically (section 5).

If `blockWritesOutsideWorkingDirectories` were dropped, `EnterWorktree` would come back and the main session could move itself into a worktree with no prompt. That would trade away a write block the user chose, so it's an option for the spec, not a recommendation.

## 3. `WorktreeCreate` / `WorktreeRemove` hooks

They exist (added in [changelog 2.1.50]; HTTP variant in 2.1.84) [docs: hooks#worktreecreate].

**When `WorktreeCreate` fires**: `claude --worktree`, `EnterWorktree` creating a worktree, subagents with `isolation: "worktree"`, workflow agents, background-session isolation, and `remote-control` worktree mode. It does **not** fire for `git worktree add` run through Bash. No matcher support: it fires for every worktree in every repo the settings apply to [docs: hooks#worktreecreate; docs: hooks matcher table].

**Input** (stdin JSON): the common fields (`session_id`, `transcript_path`, `cwd`, `hook_event_name`) plus `name`, a slug such as `feature-auth` or `agent-<id>`. No base ref, no repo root and no "is this a subagent" flag [docs: hooks#worktreecreate-input].

**Output**:

- Command hook: print the path as the **last non-empty line of stdout**; everything else goes to stderr. Exit code non-zero means creation fails. Can't return JSON.
- HTTP hook: `{"hookSpecificOutput": {"hookEventName": "WorktreeCreate", "worktreePath": "/abs/path"}}`.
- A relative path is resolved against the hook's directory. An absolute path containing `.` or `..` segments is **refused**, as is any path through a symlink below the repo root. Print a normalized real path [docs: hooks#worktreecreate-output; changelog 2.1.325].
- The hook **replaces** the git logic entirely: `.worktreeinclude`, `worktree.baseRef` and branch naming become the hook's job [docs: hooks#worktreecreate].

**Can it place the worktree in `../<repo>-worktrees/<name>`?** Yes, per the docs. Hooks run outside the sandbox with the user's full access [docs: sandboxing#what-runs-outside-the-sandbox; docs: hooks#directoryadded "Hook commands themselves run unsandboxed"], so `git worktree add` to a sibling folder works there. The docs advertise "placing worktrees somewhere other than `.claude/worktrees/`" [docs: worktrees#replace-worktree-creation-with-a-hook]. Claude Code then verifies the directory's git identity. A linked git worktree whose metadata points to its own `.git/worktrees/<name>` should pass, like a default worktree. The refusal cases are metadata that resolves into the main checkout, or a non-git directory inside a repository [docs: worktrees#claude-code-refuses-to-use-a-worktree].

**`WorktreeRemove`** fires only for hook-created worktrees, when:

- the user exits an interactive worktree session and chooses removal, or exits an unnamed clean session
- `ExitWorktree` removes the worktree
- a background session is deleted
- `remote-control` cleans up

It does **not** fire when a subagent or workflow agent finishes: "Claude Code keeps the worktree your WorktreeCreate hook made for it … Remove those worktrees yourself" [docs: hooks#worktreeremove].

- Input: common fields plus `worktree_path`, the absolute path the create hook returned.
- Output: exit code only, JSON is discarded. Non-zero with the directory still present means the removal failed.
- With no `WorktreeRemove` hook, Claude Code falls back to the equivalent of `git worktree remove --force` at exit or `ExitWorktree`.
- Claude Code **never deletes the branch** of a hook-created worktree, so the hook should do it.

Untested sketch for user settings, marked **[unverified]**. It mirrors the default layout but in a sibling folder and branches from the main checkout's `HEAD`, not `origin/<default>`:

```json
{
  "hooks": {
    "WorktreeCreate": [{ "hooks": [{ "type": "command", "command": "bash -c 'set -euo pipefail; in=$(cat); name=$(jq -r .name <<<\"$in\" | tr / +); cwd=$(jq -r .cwd <<<\"$in\"); common=$(git -C \"$cwd\" rev-parse --path-format=absolute --git-common-dir); repo=$(dirname \"$common\"); dir=$(realpath -m \"$repo/../$(basename \"$repo\")-worktrees/$name\"); git -C \"$repo\" worktree add -b \"worktree-$name\" \"$dir\" >&2; echo \"$dir\"'" }] }],
    "WorktreeRemove": [{ "hooks": [{ "type": "command", "command": "bash -c 'set -euo pipefail; p=$(jq -er .worktree_path); common=$(git -C \"$p\" rev-parse --path-format=absolute --git-common-dir); b=$(git -C \"$p\" symbolic-ref --short -q HEAD || true); git -C \"$common/..\" worktree remove \"$p\"; if [ -n \"$b\" ]; then git -C \"$common/..\" branch -d \"$b\" >&2 || true; fi'" }] }]
  }
}
```

`branch -d` (not `-D`) keeps branches with unmerged commits. Because the hook has no matcher, it applies to **every** repo. To keep the default layout for some repos, the hook itself has to branch on the repo path.

## 4. The sandbox and these worktrees (the key question)

What is documented:

- With `blockReadsOutsideWorkingDirectories` on, the sandbox hides `/home` etc. "It then re-opens the working directories, worktrees Claude Code creates in the session, the session temp directory, …" [docs: settings-reference#sandboxed-commands-under-the-block].
- "When the session's working directory is a linked git worktree, including one Claude Code entered mid-session, the repository's common `.git` directory stays readable and writable to sandboxed commands." `hooks/` and `config` inside it stay denied [docs: settings-reference; docs: sandboxing#filesystem-isolation].
- Since v2.1.323: "`git worktree add`, `move` and `remove` now fail read-only, as do commits in a worktree the session wasn't started in or given, even one inside the project" [changelog 2.1.323].
- Separately, `excludedCommands: ["git *"]` does not take `git worktree add|move` with an absolute, `~` or `..` path out of the sandbox. The same goes for any call containing `cd`, a redirect, a subshell or a heredoc [docs: settings-reference#sandbox-excludedcommands]. This answers most of [#2](https://github.com/richardoberkofler/dotfiles/issues/2).

What I observed in this subagent session (default worktree, no hook):

- The sandbox write allow list held the worktree folder and the repo's `.git`. Under `.git/worktrees/`, writes were denied except for an explicit exception list: this subagent's `agent-<id>` entry and the entries of **two earlier subagents of the same parent session**. The exception list in the session's sandbox description grew when this worktree was created.
- Probe results (sandboxed `touch`/`mkdir`):

  | Path | Result |
  | :- | :- |
  | `.git/worktrees/<own agent-id>/x` | write OK |
  | `.git/worktrees/<earlier sibling subagent's id>/x` | write OK |
  | `.git/worktrees/<new-name>` (mkdir), `.git/worktrees/x` | denied |
  | `.git/x`, `.git/refs/heads/x` | write OK |
  | `.git/hooks/x` | denied |
  | `<main checkout>/x` | write OK |
  | `../<repo>-worktrees` (mkdir) | **appeared to succeed, but the folder was gone in the next command**: under the read block, `/home/<user>` is an ephemeral tmpfs in the sandbox, so writes outside the re-opened paths vanish silently |

- So "this session's own worktrees" ([#3](https://github.com/richardoberkofler/dotfiles/issues/3)) means the worktrees Claude Code created for this top-level session and any of its subagents, finished ones included. A worktree made with `git worktree add` by hand, or by another session, is not on the list (consistent with changelog 2.1.323).

**Does a hook-created sibling worktree get the same exception? Unverified.** Indirect evidence:

- *For*: the sandbox must re-open a subagent's or `-w` session's working directory and its `.git/worktrees/<name>`, or git and even `ls` would fail there under the read block. The documented rule "working directory is a linked git worktree" ⇒ common `.git` writable is stated generically, not limited to `.claude/worktrees/`. The v2.1.323 wording "started in or given" also covers a worktree handed to the session or subagent, whoever created it on disk. Hook-created worktrees are a supported path for subagents and background sessions, which run sandboxed.
- *Against / unclear*: Claude Code only knows the path a hook returns. It treats hook worktrees differently elsewhere: transcripts stay at the launch directory, resume needs extra vouching, no branch deletion, no `WorktreeRemove` for subagents. The observed exception list names `.git/worktrees/<name>` entries explicitly, and it's unknown whether that list is filled from Claude Code's own `git worktree add` or from the worktree's `.git` file. The sibling **folder** itself also has to be re-opened for read and write, and the docs only promise that for "worktrees Claude Code creates".
- Even if the sandbox re-opens it, `blockWritesOutsideWorkingDirectories` refuses a subagent's `Edit`/`Write` in a worktree outside the working directories, unless the sibling folder is added via user-level `additionalDirectories` or `--add-dir` [docs: settings-reference]. That is a separate gate from the sandbox.

### How to verify (needs the user: settings change)

1. Add the hook sketch above to `~/.claude/settings.json` (or start with `claude --settings <file>`), with `jq` installed.
2. In a throwaway repo, start `claude` and ask for a subagent with `isolation: "worktree"` that reports `pwd`, the sandbox description in its system prompt (the `allowWithinDeny` lists), and the results of `touch .git/worktrees/<name>/x` (via the absolute main-repo path), `git commit --allow-empty -m probe`, and `ls` of the worktree.
3. Repeat with `claude -w probe` (session-level) and run the same commands.
4. Repeat 2 with the sibling folder added to `permissions.additionalDirectories` in user settings, and check whether the subagent's `Edit` works.
5. Exit and check that `WorktreeRemove` runs for the `-w` case and not for the subagent.

## 5. Cleanup, commits, parallel sessions

**Interactive `-w` exit** [docs: worktrees#clean-up-worktrees]:

| State at exit | What happens |
| :- | :- |
| Clean | an unnamed session removes the worktree and branch; a named session asks first |
| Changes or **commits** | asks keep or remove. *Removing deletes the directory and its branch, along with all the work.* |
| Another session in the worktree | kept |
| State can't be verified | asks |

Gitignored files don't count as work. `-p` runs never clean up.

**Subagent worktrees (git-created)** [docs: worktrees#clean-up-subagent-and-background-session-worktrees]:

- Clean with no new commits: removed right away.
- Otherwise kept until the periodic sweep, after `cleanupPeriodDays` (default 30). The sweep still keeps worktrees with changes, untracked files or **unpushed commits**, and never touches worktrees made with `git worktree add` outside `.claude/worktrees/`.
- Locks from dead processes are released [changelog 2.1.187].

**Hook-created worktrees**:

- `WorktreeRemove` runs on interactive exit (after the same prompt) and on `ExitWorktree`.
- For subagents it never runs, and the sweep doesn't apply.
- Branches are never deleted by Claude Code.
- In the sandbox, an agent can't run `git worktree remove` on a sibling path. `git worktree remove` fails read-only, and a sibling path isn't writable. So the user removes those worktrees in a terminal.

**Parallel sessions**: each `claude -w <name>` with a different name is independent. The same name reopens the same worktree. Exit keeps a worktree another session is using [changelog 2.1.330 fixed `ExitWorktree` deleting one in use]. Each session's sandbox only re-opens its own worktrees' `.git/worktrees/<name>`, so one session can't commit in another's worktree [changelog 2.1.323; observed exception list]. Approvals ("don't ask again") are saved to the main checkout's `.claude/settings.local.json` and shared by all worktrees [docs: worktrees#what-worktrees-share-with-the-main-checkout].

## 6. Settings that control worktrees

| Setting | Effect |
| :- | :- |
| `worktree.baseRef` | `"fresh"` or `"head"` |
| `worktree.bgIsolation` | `"worktree"` (default) or `"none"` for background sessions |
| `worktree.sparsePaths`, `worktree.symlinkDirectories` | lighter checkouts |
| `worktree.location` | Desktop SSH sessions only; CLI, `EnterWorktree`, subagents and background sessions ignore it |
| `cleanupPeriodDays` | age for the subagent and background worktree sweep |
| `hooks.WorktreeCreate` / `hooks.WorktreeRemove` | replace creation and removal; the only way to a sibling folder |
| `permissions.blockWritesOutsideWorkingDirectories` | removes `EnterWorktree`/`ExitWorktree`; refuses subagent edits in a worktree outside the working directories |
| `permissions.blockReadsOutsideWorkingDirectories` | the sandbox hides home and re-opens only working dirs and session-created worktrees |
| `permissions.additionalDirectories` (user or managed scope) | adds working directories, such as a sibling worktree folder |
| `Agent(isolation:worktree)` permission rule | ask or deny for worktree subagents |
| `.worktreeinclude` (file) | gitignored files to copy; ignored when a hook is set |

## Not verified

- Whether the sandbox re-opens a hook-created sibling worktree folder and its `.git/worktrees/<name>`, for subagents and for `claude -w`. This is the key question; see the procedure in section 4.
- The hook sketches. They were not run.
- Whether a git linked worktree in a sibling folder passes Claude Code's "isolation worktree" identity check. The documentation implies it does.
- The behaviour of `EnterWorktree` with a path outside `.claude/worktrees/`, because the tool is absent under the current settings.
