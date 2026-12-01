# gh and glab: bodies from files, JSON output without redirects

Research for [#9](https://github.com/richardoberkofler/dotfiles/issues/9), part of [#7](https://github.com/richardoberkofler/dotfiles/issues/7).

The sandbox excludes `gh *` and `glab *` only when the command is a single plain command. A multi-line argument, a redirect (`<`, `>`), a pipe or `$(...)` puts it back in the sandbox, where it has no login. This note answers which flags let an agent pass multi-line text in from a file, and get JSON out, with flags alone.

## Versions

| Tool | Version the facts apply to | Notes |
| --- | --- | --- |
| `gh` | 2.106.0 (2026-11-25), the latest release | Checked against local `gh --help` and `gh help reference`, and the `cli/cli` source at tag `v2.106.0`. |
| `glab` | 1.134.0 (2026-12-01), the latest release | Checked against `docs/source/` and `internal/` in `gitlab-org/cli` at tag `v1.134.0`. |
| `glab` (Ubuntu package) | 1.53.0 (2025-02) | What `setup/ubuntu.sh` installs from the Ubuntu archive. **It lacks `--description-file`, `--jq` and stdin bodies for `issue note`.** See [glab 1.53.0](#glab-1530-the-ubuntu-package). |
| GitLab REST API | `master` docs, retrieved 2026-12-01 | `doc/api/{issues,merge_requests,notes}.md`. |
| Claude Code | docs retrieved 2026-12-01 | Tools reference, "Output limits". |

## Bodies from files

`<file>` is a path the agent wrote first (for example in `.scratch/`) with the Write tool. Every form below is one plain command with no shell plumbing.

| Operation | `gh` 2.106.0 | `glab` 1.134.0 | `glab api` fallback (works on 1.53.0 too) |
| --- | --- | --- | --- |
| Issue create | `gh issue create -t T -F <file>` | `glab issue create -t T --description-file <file>` (add `-y` to skip the confirmation prompt) | `glab api projects/:fullpath/issues -F title=T -F description=@<file>` → `POST /projects/:id/issues` |
| Issue edit | `gh issue edit N -F <file>` | `glab issue update N --description-file <file>` | `glab api -X PUT projects/:fullpath/issues/N -F description=@<file>` → `PUT /projects/:id/issues/:issue_iid` |
| Issue comment / note | `gh issue comment N -F <file>` (edit your last one: add `--edit-last`) | **No file flag.** Only `-m` or stdin (`glab issue note N < <file>`), and the redirect puts it in the sandbox. Use the `glab api` form. | `glab api projects/:fullpath/issues/N/notes -F body=@<file>` → `POST /projects/:id/issues/:issue_iid/notes` |
| Edit an issue note | No `gh issue` subcommand. `gh api -X PATCH repos/{owner}/{repo}/issues/comments/ID -F body=@<file>` | No subcommand | `glab api -X PUT projects/:fullpath/issues/N/notes/NOTE_ID -F body=@<file>` → `PUT /projects/:id/issues/:issue_iid/notes/:note_id` |
| PR / MR create | `gh pr create -t T -F <file>` | `glab mr create -t T --description-file <file>` (add `-y`; add `-b <target>` and `-s <source>` as needed) | `glab api projects/:fullpath/merge_requests -F source_branch=S -F target_branch=B -F title=T -F description=@<file>` → `POST /projects/:id/merge_requests` |
| PR / MR edit | `gh pr edit N -F <file>` | `glab mr update N --description-file <file>` | `glab api -X PUT projects/:fullpath/merge_requests/N -F description=@<file>` → `PUT /projects/:id/merge_requests/:merge_request_iid` |
| PR / MR comment / note | `gh pr comment N -F <file>` (`--edit-last` to edit) | **No file flag.** `glab mr note create N` (alias `glab mr note N`) takes `-m` or stdin only. Use the `glab api` form. | `glab api projects/:fullpath/merge_requests/N/notes -F body=@<file>` → `POST /projects/:id/merge_requests/:merge_request_iid/notes` |
| Edit a PR / MR note | `gh api -X PATCH repos/{owner}/{repo}/issues/comments/ID -F body=@<file>` | `glab mr note update N NOTE_ID` takes `-m` or stdin only | `glab api -X PUT projects/:fullpath/merge_requests/N/notes/NOTE_ID -F body=@<file>` → `PUT /projects/:id/merge_requests/:merge_request_iid/notes/:note_id` |
| PR review | `gh pr review N --comment -F <file>` | n/a (draft notes take `-m` or stdin only) | n/a |
| PR merge commit body | `gh pr merge N -F <file>` | n/a | n/a |
| Release notes | `gh release create TAG -F <file>` | `glab release create TAG -F <file>` (`--notes-file`) | n/a |
| Discussions (GitHub) | `gh discussion create/edit/comment … -F <file>` | n/a | n/a |
| Whole JSON request body | `gh api ENDPOINT --input <file>` | `glab api ENDPOINT --input <file>` (sent as `application/json`) | same |

Notes:

- **`gh` is complete.** Every write command that takes a body has `-F, --body-file` ("Read body text from file (use "-" to read from standard input)"). Release commands use `-F, --notes-file`. In 2.106.0, `issue create/edit/comment` and `pr create/edit/comment` also take `--attach`; image paths inside a `--body-file` resolve relative to that file's directory. ([gh manual](https://cli.github.com/manual/gh_issue_create), local `gh help reference`)
- **`glab` covers descriptions, not notes.** `--description-file` exists on `issue create`, `issue update`, `mr create`, `mr update` and `work-items create/update` since **v1.115.0** (2026-08-25, commit `5e2f2bdb`). It is mutually exclusive with `--description` and, on `create`, with `--template`. A file whose whole content is `-` is rejected, because `--description -` means "open an editor". ([`internal/cmdutils/description_file.go`](https://gitlab.com/gitlab-org/cli/-/blob/v1.134.0/internal/cmdutils/description_file.go), [`docs/source/issue/create.md`](https://gitlab.com/gitlab-org/cli/-/blob/v1.134.0/docs/source/issue/create.md))
- **`glab` notes have no file flag** in any version. `issue note`, `incident note`, `mr note create`, `mr note update` and `mr note draft create` read the body from `-m`, else from stdin when stdin is not a terminal, else from an editor. The docs' own file example is `glab issue note 123 < comment.md`, a redirect. ([`docs/source/issue/note.md`](https://gitlab.com/gitlab-org/cli/-/blob/v1.134.0/docs/source/issue/note.md), [`docs/source/mr/note/create.md`](https://gitlab.com/gitlab-org/cli/-/blob/v1.134.0/docs/source/mr/note/create.md), [`internal/cmdutils/note_body.go`](https://gitlab.com/gitlab-org/cli/-/blob/v1.134.0/internal/cmdutils/note_body.go))
- **`glab api -F key=@file`** reads the file and sends its content as a JSON string (bytes converted to `string` before `json.Marshal`). `-f/--raw-field` does not read files. Any `-F` or `-f` switches the default method to `POST`, so updates need `-X PUT`. `gh api -F key=@file` behaves the same (`string(b)` in [`pkg/cmd/api/fields.go`](https://github.com/cli/cli/blob/v2.106.0/pkg/cmd/api/fields.go)). ([`internal/commands/api/api.go`](https://gitlab.com/gitlab-org/cli/-/blob/v1.134.0/internal/commands/api/api.go) `magicFieldValue`/`readUserFile`, [`http.go`](https://gitlab.com/gitlab-org/cli/-/blob/v1.134.0/internal/commands/api/http.go))
- **Placeholders**: in `glab api`, `:fullpath` expands to the URL-escaped `group/project` of the current repo with no extra request; `:id` costs an extra API call to look up the numeric project ID. `gh api` uses `{owner}/{repo}`.
- **Size limits** (GitLab REST docs): issue and MR `description` up to 1,048,576 characters; note `body` up to 1,000,000 characters.
- **Non-interactive rules** (from the source): `glab issue create` without a terminal needs `--title` and one of `--description`/`--description-file`/`--template`/`--attach`. `glab mr create` without a terminal needs `--title` or `--fill`. `gh issue create`/`gh pr create` likewise need title and body flags when not on a terminal.

## Output to a file

**Neither CLI has a flag that writes command output (JSON or text) to a file.**

- `gh`: the only file-writing output flags are for downloads (`gh release download -O/-D`, `gh run download -D`, `gh issue artifact download -O/-D`, `gh repo read-file -o`). `gh api` has `--jq`, `--template`, `--paginate`, `--slurp`, `--silent`, `--include`, `--verbose`, and no output path. ([`pkg/cmd/api/api.go`](https://github.com/cli/cli/blob/v2.106.0/pkg/cmd/api/api.go), `gh help reference`)
- `glab`: likewise only download flags (`release download -D`, `securefile download --output-dir`). `glab api --output` means the *format* (`json` or `ndjson`), not a path. (`docs/source/api/_index.md` at v1.134.0)

What does work with flags alone:

| Need | `gh` 2.106.0 | `glab` 1.134.0 |
| --- | --- | --- |
| JSON from list/view | `gh issue list --json number,title,labels` (fields required) | `glab issue list -O json` (**`-O`**, because on `issue list` `-F` is `--output-format` details/ids/urls); `glab mr list -F json`, `glab issue view N -F json`, `glab mr view N -F json`, `glab mr note list N -F json` |
| Filter it (built-in jq, no external `jq` needed) | `--jq '.[] \| .number'` on any command with `--json`, and on `gh api` | `--jq '…'` on the commands with JSON output (81 doc pages list it) since **v1.100.0** (2026-05-27); requires the JSON output flag set to `json`. **Not on `glab api`.** |
| Templates | `--template '{{range .}}…{{end}}'` (Go templates, `tablerow`, `timeago`…) | none |
| API with pagination | `gh api … --paginate --slurp --jq …` | `glab api … --paginate --output ndjson` (no jq) |

So the practical pattern is: shrink the output with `--json <fields>` and `--jq` until it fits in what the agent reads inline, rather than saving raw JSON for a later script.

### How much output the agent sees

From the Claude Code tools reference, "Output limits" (retrieved 2026-12-01):

- A successful command's output arrives inline up to about **30,000 characters**. Past that, the agent gets a **2,000-character preview plus the path of a file** in the session directory holding the full output (truncated past 64 MiB). The agent can open that file with the Read or Grep tools.
- A failing command (non-zero exit, except benign exit 1 for `grep`, `find`, `diff` and similar) gets only about **10,000 characters** inline, as a head-and-tail excerpt, with no file.
- `bashOutputMaxChars` (settings, up to 128,000, Claude Code ≥ 2.1.261) raises the inline ceiling; `BASH_MAX_OUTPUT_LENGTH` (default 30,000, max 150,000) only widens the read-back window.

Verified in this session: a 35 KB result came back as a preview plus a file path, and the Read tool returned the full content from that file. **But sandboxed Bash cannot see that file** (`wc -c <path>` → "No such file or directory": the session directory under `~/.claude/projects` is hidden by the sandbox read rules). So a large JSON result can be read by the agent, but not post-processed by `python3`/`jq` in a later sandboxed command unless the agent copies it into the repo through its own context (Read, then Write), which costs tokens.

## Where `-` means stdin or an editor

The Claude Code Bash tool runs commands with **stdin = `/dev/null`** and no terminal (checked: `/proc/self/fd/0 -> /dev/null`, `[ -t 0 ]` and `[ -t 1 ]` false). That decides how these behave:

| Form | Meaning | In an agent session |
| --- | --- | --- |
| `glab issue/mr create/update -d -` (`--description -`) | Open `$EDITOR` | **Avoid.** Launches an external editor with no terminal; will block or fail (not run here). |
| `glab issue/mr create/update --description-file -` | Read stdin | Reads empty `/dev/null`, so an **empty description** is sent without error. Only useful with a pipe, which puts glab in the sandbox. |
| `glab issue note N`, `glab mr note create N`, `mr note draft create N` without `-m` | Stdin when not a terminal, else editor | Reads empty stdin; `issue note` then fails with "aborted: note is empty". Harmless but useless. |
| `glab mr note update N ID` without `-m` | Stdin replaces the body when piped; otherwise appends `--attach` references to the existing body | Empty stdin; avoid. |
| `glab … --attach -` | Upload a file read from stdin | Needs a pipe. Use a path. |
| `glab api -F key=@-`, `--input -`, `--form key=@-` | Read stdin | Needs a pipe. Use `@<file>` / `--input <file>`. |
| `glab release create -F -` (`--notes-file -`) | Read stdin | Needs a pipe. |
| `gh … -F -` (`--body-file -`, `--notes-file -`), `gh api -F key=@-`, `--input -` | Read stdin | Reads empty `/dev/null`: an empty body (inferred from the code path, not run). Use a path. |
| `gh … -e/--editor`, `gh … -w/--web` | Editor / browser | Avoid. |

Rule of thumb for agents: always pass a real file path, never `-`, and never omit the body flag on a write command.

## glab 1.53.0 (the Ubuntu package)

`setup/ubuntu.sh` installs `glab` 1.53.0 from the Ubuntu archive (`1.53.0-1build1`). Its local `--help` shows:

- `issue create/update`, `mr create/update`: `-d/--description` only, no `--description-file`.
- `issue note`, `mr note`: `-m/--message` only; reading the body from stdin for `issue note` arrived in v1.127.0.
- No `--jq` anywhere (arrived in v1.100.0). JSON flags: `issue list -O json`, `mr list -F json`, `issue view -F json`, `mr view -F json`.
- `glab api -F key=@file`, `--input <file>`, `-X` work as described above, so **the `glab api` column is the only file-body route on 1.53.0** for every operation.

`setup/arch.sh` installs `glab` from the Arch repos, which track upstream releases (not checked here).

## Sources

- gh manual: <https://cli.github.com/manual/gh_issue_create>, `gh_issue_edit`, `gh_issue_comment`, `gh_pr_create`, `gh_pr_edit`, `gh_pr_comment`, `gh_pr_review`, `gh_api`; local `gh help reference` for 2.106.0.
- cli/cli at `v2.106.0`: [`pkg/cmd/api/api.go`](https://github.com/cli/cli/blob/v2.106.0/pkg/cmd/api/api.go), [`pkg/cmd/api/fields.go`](https://github.com/cli/cli/blob/v2.106.0/pkg/cmd/api/fields.go).
- gitlab-org/cli at `v1.134.0`: `docs/source/{issue,mr,mr/note,incident,release,api}/*.md` (published under <https://docs.gitlab.com/cli/>); `internal/cmdutils/description_file.go`, `note_body.go`, `jq_flag.go`; `internal/commands/api/api.go`, `http.go`; `internal/commands/issue/create/issue_create.go`, `internal/commands/mr/create/mr_create.go`, `internal/commands/issuable/note/issuable_note_create.go`.
- glab release notes (GitLab releases API for `gitlab-org/cli`): v1.100.0 "add global --jq flag", v1.115.0 "add --description-file to issue, MR, and work item commands", v1.127.0 "read note body from piped stdin".
- GitLab REST API: <https://docs.gitlab.com/api/issues/>, <https://docs.gitlab.com/api/merge_requests/>, <https://docs.gitlab.com/api/notes/>.
- Claude Code: <https://code.claude.com/docs/en/tools-reference#output-limits>, <https://code.claude.com/docs/en/env-vars> (`BASH_MAX_OUTPUT_LENGTH`).

## Not verified

- No write command was run against GitHub or GitLab for this note; behaviour comes from help text, docs and source.
- What `--description -` / `gh --editor` do with no terminal (hang vs. error) was not run.
- `gh --body-file -` with stdin at `/dev/null` sending an empty body is inferred, not run.
- Whether stdin is also `/dev/null` for commands that run *outside* the sandbox (excluded `gh`/`glab`) was only checked inside it.
