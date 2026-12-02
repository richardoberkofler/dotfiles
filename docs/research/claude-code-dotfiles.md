# How others keep Claude Code config in their dotfiles

Research for [How do others keep Claude Code config in their dotfiles?](https://github.com/richardoberkofler/dotfiles/issues/32) (map: [Improve the dotfiles across every daily workflow](https://github.com/richardoberkofler/dotfiles/issues/28)).
Notifications and tmux integration belong to [How do others switch tmux projects and sessions, and get notified by Claude Code?](https://github.com/richardoberkofler/dotfiles/issues/33), and the stow-vs-chezmoi-vs-home-manager choice to [What do stow, chezmoi, yadm and home-manager offer for machine-local config, secrets, no-sudo installs and WSL?](https://github.com/richardoberkofler/dotfiles/issues/30). They're touched here only where Claude Code adds something specific.

- **Docs**: read 2026-12-02 from code.claude.com (`settings`, `settings-reference`, `claude-directory`, `memory`, `permissions`, `sandboxing`, `hooks`, `statusline`, `terminal-config`, `skills`, `mcp`, `env-vars`, `authentication`, `managed-settings`, `plugins/install`, `plugins/loading`, `plugins/cli-reference`, `plugins/marketplace-reference`).
- **Repo under comparison**: `main` at `cfb05df`: `claude/.claude/settings.json`, `claude/.claude/CLAUDE.md`, `install.sh`, `.github/workflows/ci.yml`, `.github/ci/check-install.sh`.

Labels: **[D]** documented, **[I]** anthropics/claude-code issue tracker, **[R]** seen in public dotfile repos, **[O]** observed in this session (Claude Code on Linux with this repo's settings stowed), **[Inf]** my inference.

## 1. What `~/.claude` holds, and which parts are config

**[D]** The [`.claude` directory reference](https://code.claude.com/docs/en/claude-directory) separates files you author from data Claude Code writes:

| Authored config (safe to version) | Written by Claude Code (keep out of git) |
| :- | :- |
| `settings.json` | `~/.claude.json` (account, per-project trust, user/local MCP servers, `/config` toggles; rewritten constantly, backups in `backups/`) |
| `CLAUDE.md` (may `@import` other files) | `.credentials.json` (the login on Linux, mode `0600`) |
| `rules/*.md` (optionally path-scoped) | `projects/` (transcripts **and auto memory**), `history.jsonl`, `file-history/`, `plans/`, `tasks/`, `session-env/`, `shell-snapshots/`, `paste-cache/`, `debug/`, `stats-cache.json`, `usage-data/` |
| `skills/<name>/SKILL.md`, `commands/*.md` | `skills/synced/` and `skills/.trash/` (skills downloaded from the claude.ai account) |
| `agents/*.md` | `plugins/` (marketplace clones, `installed_plugins.json`, `known_marketplaces.json`, cache, `plugins/synced/`) |
| `output-styles/*.md`, `themes/*.json`, `keybindings.json` | `remote-settings.json`, `policy-limits.json`, `cache/`, `jobs/`, `daemon/`, `agent-memory/` |
| `workflows/*.js`, a status line script, hook scripts | legacy `todos/`, `statsig/`, `logs/` |

Points that matter for a dotfiles repo:

- **[D]** The docs' own file table marks `CLAUDE.md`, `rules/`, `settings.json`, `skills/`, `commands/`, `output-styles/`, `agents/`, `workflows/` as "commit" for the project `.claude/`; the same formats apply at `~/.claude/`. `~/.claude.json`, `projects/…/memory/`, `keybindings.json` and `themes/` are "global only" with no commit mark.
- **[D]** Transcripts and history are plaintext; anything a tool read (a `.env`, a printed token) ends up in `projects/<project>/<session>.jsonl` ([Plaintext storage](https://code.claude.com/docs/en/claude-directory#plaintext-storage)). Nothing under `projects/` should ever be linked into a repo.
- **[D]** `~/.claude.json` is where **user-scope MCP servers** live, next to OAuth account data and trust decisions ([MCP installation scopes](https://code.claude.com/docs/en/mcp#mcp-installation-scopes)). It can't be versioned as a file; see section 5.
- **[D]** `CLAUDE_CONFIG_DIR` moves all of `~/.claude`, `~/.claude.json` and `.credentials.json` elsewhere ([env-vars](https://code.claude.com/docs/en/env-vars)). It's meant for running several accounts side by side (`alias claude-work='CLAUDE_CONFIG_DIR=~/.claude-work claude'`), not for pointing Claude at a dotfiles checkout: the whole runtime state would then live in the repo. In a settings `env` block it must be an absolute path, because `~` and `$HOME` aren't expanded there.

## 2. How the files get linked, and what Claude Code does with links

### Linking patterns

**[R]** Twelve public repos with commits between Oct and Dec 2026, chosen for nontrivial Claude Code config (star counts as of the survey date):

| Repo | Install method | What's versioned |
| :- | :- | :- |
| [benswift/.dotfiles](https://github.com/benswift/.dotfiles) | `ln -s` manifest, plus a jq merge for settings | `CLAUDE.md` (also linked as Codex/Gemini `AGENTS.md`), `settings.json` + `settings.seed.json`, guard/format/statusline scripts in `bin/` |
| [jml/dotfiles](https://github.com/jml/dotfiles) | `stow --no-folding claude`, plus a jq merge for settings | `CLAUDE.md`, `skills/`, statusline script; `claude-settings/{base.json,apply,lib.jq,test}` |
| [semyonfox/dotfiles](https://github.com/semyonfox/dotfiles) | `stow --no-folding claude` | `AGENTS.md`, `CLAUDE.md` (a link to `AGENTS.md`), `agents/`, `skills/`; `settings.json` deliberately untracked |
| [liby/dotfiles](https://github.com/liby/dotfiles) (155★) | chezmoi `modify_` templates | `CLAUDE.md.tmpl`, `hooks/`, statusline; settings, `~/.claude.json` and **managed settings** from shared templates |
| [ahal/chezmoi](https://github.com/ahal/chezmoi) | chezmoi `modify_` scripts (jq) | `CLAUDE.md.tmpl`, `modify_settings.json.tmpl`, `skills/`, `modify_dot_claude.json.tmpl`, a `run_once` plugin script |
| [dacorvo/dotfiles](https://github.com/dacorvo/dotfiles) | chezmoi `modify_` script (Python) | `CLAUDE.md`, `modify_settings.json`, a hook script |
| [mizchi/chezmoi-dotfiles](https://github.com/mizchi/chezmoi-dotfiles) (608★) | chezmoi templates | `CLAUDE.md.tmpl`, `settings.json.tmpl`, `commands/`, `skills/` |
| [natsukium/dotfiles](https://github.com/natsukium/dotfiles) (106★) | home-manager `programs.claude-code` | settings, context, agents, plugins, LSP servers in Nix; a work-host override |
| [noib3/dotfiles](https://github.com/noib3/dotfiles) (108★) | home-manager `programs.claude-code` | settings, commands, `configDir = ~/.config/claude` |
| [archibate/dotfiles-claude](https://github.com/archibate/dotfiles-claude) | `~/.claude` itself is the git repo | `settings.json`, `CLAUDE.md`, `agents/`, `skills/`, ~40 hooks, statusline |
| [justinmk/config](https://github.com/justinmk/config) (214★) | `$HOME` is the repo, `.gitignore` is `*` | `.claude/{CLAUDE.md,settings.json,statusline-command.sh}` |
| [himkt/config](https://github.com/himkt/config) | mise `[dotfiles]` in copy mode | `CLAUDE.md`, `settings.json`, statusline, `skills/` |

What they have in common:

- **`settings.json` is rarely a plain symlink any more.** Because Claude Code rewrites the file (plugin installs, `/model`, the auto-mode block), most repos merge a tracked layer into a real file instead:
  - jml's Justfile: "`~/.claude/settings.json` is a real file, not a symlink, so Claude Code's own edits stay out of this public repo". Its `apply` deep-merges the live file, `base.json` and an untracked `~/.claude/settings.private.json`, keeps a `.bak`, and has `--check`/`--drift` modes with tests.
  - benswift's `settings-merge.jq` enforces the repo's keys (a `null` deletes one), writes `settings.seed.json` keys only if they're missing, and leaves every other key to the machine.
  - chezmoi users write `modify_settings.json` scripts. dacorvo's says a plain managed file "would un-register the … plugin on every apply", because `claude plugin` writes `enabledPlugins` into the same file. liby's returns its input unchanged when nothing differs.
  - home-manager links a read-only store file unless `mutableSettings = true`, which jq-merges the declared values on activation.
  - Only the whole-`$HOME` or whole-`~/.claude` repos (justinmk, archibate) and mizchi's plain template track the file directly.
- **Markdown and scripts are linked or copied**: `CLAUDE.md` (often shared with other agents as `AGENTS.md`), `skills/`, `agents/`, `commands/`, hook scripts, a statusline script. Both stow users pass **`--no-folding`** so `~/.claude` and its subdirectories stay real directories.
- **Rare**: `keybindings.json` (only natsukium, by `home.file`), `output-styles/` (none; three repos only set `outputStyle`), `rules/` (only via the home-manager module's option).
- **home-manager's module** ([nix-community/home-manager `modules/programs/claude-code`](https://github.com/nix-community/home-manager/tree/master/modules/programs/claude-code)) has options for `settings`, `context`, `agents`, `commands`, `hooks`, `rules`, `outputStyles`, `skills`, `plugins`, `marketplaces`, `mcpServers`, `lspServers` and `configDir` (exports `CLAUDE_CONFIG_DIR`). It puts MCP and LSP servers in a generated personal plugin, says it "does not manage application state in `~/.claude.json`", and warns that values land in the world-readable Nix store.
- **chezmoi's docs** say nothing Claude-specific. The documented `modify_` mechanism (current file on stdin, new contents on stdout) is what people use for both `settings.json` and `~/.claude.json`.

### How Claude Code treats a symlinked file or directory

- **Settings writes go through a single-hop symlink.** **[D]** Claude Code writes `~/.claude/settings.json` itself: `/config`, `/model`, theme changes, `claude plugin install/enable`, `claude plugin marketplace add` (which also adds the marketplace to `extraKnownMarketplaces`). **[I]** The writer resolves the link one hop and does an atomic temp-file-and-rename next to the target ([anthropics/claude-code#78162](https://github.com/anthropics/claude-code/issues/78162), labelled `reproduced`). With stow's single hop the write lands in the repo file and the link survives; with a link-to-a-link through a read-only directory (home-manager's `mkOutOfStoreSymlink` via the Nix store) the save fails and plugin operations abort halfway. **[D]** If the file isn't writable at all (a read-only store copy), changes made in a session are lost at the next start ([A change you made in Claude Code is lost](https://code.claude.com/docs/en/settings#a-change-you-made-in-claude-code-is-lost-in-new-sessions)).
- **Consequence for a stowed file**: every `/model`, `/config` or plugin toggle shows up as a diff in the dotfiles repo. That's a feature (the change is tracked) and a chore (unreviewed keys such as `theme` creep in).
- **The Edit/Write tools refuse to write through a symlinked file** and direct Claude to the target ([permissions: Writes through a symlink](https://code.claude.com/docs/en/permissions#writes-through-a-symlink)) **[D]**. Deny rules match either the link or its target; allow rules need both.
- **Rules and CLAUDE.md**: **[D]** `.claude/rules/` "supports symlinks" and is the documented way to share rules; a project rule linked from outside the working directory needs the external-import approval, while `~/.claude/rules/` and `~/.claude/CLAUDE.md` imports load without a dialog ([memory: Share rules across projects with symlinks](https://code.claude.com/docs/en/memory#share-rules-across-projects-with-symlinks)). Only in Cowork desktop sessions is a symlinked `~/.claude/CLAUDE.md` or `~/.claude/rules/` skipped.
- **Managed settings** may be deployed as symlinks too (a warning appears if the target is outside `/etc/claude-code/`) **[D]** ([managed-settings](https://code.claude.com/docs/en/managed-settings)).
- **Plugins**: a plugin may not contain symlinks that lead outside it (links between plugins of one marketplace excepted), and `claude plugin validate` doesn't follow symlinks: it warns about linked `skills`/`agents`/`commands` directories and errors if the directory you name is itself a link **[D]** ([plugins/loading](https://code.claude.com/docs/en/plugins/loading), [plugins/cli-reference](https://code.claude.com/docs/en/plugins/cli-reference)).

### The stow folding trap for `~/.claude` subdirectories

**[D]** Claude Code writes into some of the directories people want to version: synced claude.ai skills go to `~/.claude/skills/synced/` and removed ones to `~/.claude/skills/.trash/` ([skills: Where synced skills load](https://code.claude.com/docs/en/skills#where-synced-skills-load)); `/statusline` writes a script into `~/.claude/`; `/keybindings` and `/theme` create files there. **[Inf]** If `claude/.claude/skills/` were added to this repo, stow would fold `~/.claude/skills` into a single directory link into the repo unless that directory already exists. Synced skills from the claude.ai account, which may be private, would then appear as untracked files in a public repo. `install.sh` already avoids this for the top level (`mkdir -p "$HOME/.claude"`), but not for subdirectories. `stow --no-folding` for the `claude` package (or `mkdir -p` for each subdirectory) closes it, plus `.gitignore` entries for `synced/` and `.trash/` as a backstop.

## 3. Settings layering for a single user across machines

**[D]** Precedence, highest first: managed, `--settings`, `.claude/settings.local.json`, `.claude/settings.json`, `~/.claude/settings.json`. Lists such as `permissions.allow` and `sandbox.network.allowedDomains` merge across files; scalars take the highest file; `hooks` merge; `extraKnownMarketplaces` entries replace whole by name ([settings precedence](https://code.claude.com/docs/en/settings#settings-precedence)).

What this means for keeping machine-specific bits out of the shared file:

- **There is no user-level local file.** `settings.local.json` exists only per project. A user-wide, per-machine override has four documented homes **[D]**:
  1. `claude --settings <file>` via a shell alias or wrapper: sits above user and project settings, below managed. It can't set managed-only or global-config keys.
  2. A file in `/etc/claude-code/managed-settings.d/*.json` (merged alphabetically after `managed-settings.json`; lists combine). Needs root, so not on hosts without sudo.
  3. The `env` block or shell exports for values with a paired env var.
  4. Generating `~/.claude/settings.json` from a template at install time (the chezmoi/home-manager route). This loses the "Claude writes back into the repo" property from section 2.
- **Settings files are strict JSON with no variable expansion.** `~/` is understood by sandbox path entries and the status line `command`, but `$UID`/`$XDG_RUNTIME_DIR` are not **[D]**. That's why this repo hard-codes `/run/user/1000` and warns from `install.sh` on a different uid.
- **`$schema`**: **[D]** the docs recommend `"$schema": "https://json.schemastore.org/claude-code-settings.json"` for editor validation and note the schema can lag new keys.

### Managed settings as a personal "floor"

**[D]** Managed settings aren't only for organisations: a root-owned `/etc/claude-code/managed-settings.json` (or `managed-settings.d/` drop-ins) works on any Linux box, and a sandboxed command can't write it **[O]** (it is in this session's sandbox write-deny list). What it adds over user settings:

- **The sandbox becomes "admin-required"** when managed settings set `sandbox.allowUnsandboxedCommands: false` (or `--settings` does). Only then does Claude Code ignore a repository's `.claude/settings.json`/`settings.local.json` attempts to loosen the sandbox: `excludedCommands`, `network.allowedDomains`, `filesystem.allowWrite`, `allowAllUnixSockets: true`, and `enabled: false` when the user file says `true` ([sandboxing: Repository settings under an admin-required sandbox](https://code.claude.com/docs/en/sandboxing#repository-settings-under-an-admin-required-sandbox)). **This repo sets `allowUnsandboxedCommands: false` in user settings, which doesn't trigger this.** So a cloned repository that you trust can add its own excluded commands or domains, or turn the sandbox off. Repository `deny` rules and `autoAllowBashIfSandboxed` still apply either way.
- Managed-only switches: `allowManagedPermissionRulesOnly`, `allowManagedHooksOnly`, `strictKnownMarketplaces`, `allowManagedDomainsOnly`. Anthropic's own [example settings](https://github.com/anthropics/claude-code/tree/main/examples/settings) (`settings-strict.json`, `settings-bash-sandbox.json`) are managed-settings files built on these.
- Before trust, repositories can still run hooks, the `env` block and `apiKeyHelper` from their settings ([permissions: What runs before you trust a folder](https://code.claude.com/docs/en/permissions#what-runs-before-you-trust-a-folder)) **[D]**. For `claude -p` in foreign repos the docs suggest `--setting-sources user` or `--bare`.

Cost: it needs sudo, so it fits the WSL laptop, Arch and Ubuntu, not the no-sudo SSH hosts. Rule changes then live in `/etc`, outside stow's reach, so `install.sh` would have to copy or link them with `sudo`.

## 4. Sandbox, permission and hook patterns

**[R]** In the surveyed repos:

- **Sandbox blocks are uncommon and mostly light.** justinmk: `enabled`, `excludedCommands: ["gh *"]`, `allowedDomains` for GitHub. liby is the one strict setup, closest to this repo: `failIfUnavailable`, excluded `git`/`chezmoi`, and generated `allowWrite`/`denyRead`/`allowRead`/`allowedDomains`/`allowUnixSockets` from shared templates.
- **Managed settings in a personal repo**: liby installs a root-owned `managed-settings.json` with `sudo install` from a chezmoi `run_onchange` script. The rule file next to it explains why: it covers keys "every session must honor, including runs started with `--setting-sources project,local`, which skip user settings". It also warns that any managed file seats the bundled `cc-plugin-sec-default@builtin` plugin first unless managed `prependPlugins` is set. That's from their notes; I didn't check it in the docs.
- **Secret deny rules**: natsukium `Bash(cat *.ssh/*)`, `Bash(cat *.env*)`, `Bash(sops -d *)`, `Bash(age -d *)`; liby `Edit(~/.claude/.credentials.json*)`; ahal `Bash(sops *)`. natsukium comments out `Read(**/.ssh/**)` because "any Read deny rule stops Claude Code from auto-approving Bash". I didn't verify that claim; this repo has `Read` denies and sandbox auto-allow together.
- **PreToolUse guards** for what prefix rules can't express:
  - benswift's `claude-git-guard` blocks bare `push --force`/`-f` but allows `--force-with-lease`, and blocks `git add .`/`-A`.
  - archibate has `no-destructive-git.sh`, `no-git-amend.sh` and others.
  - liby has an `agent-guard` with `onFailure: "block"` and a PostToolUse secret scan of Bash output.
- **Other hooks**: a formatter on `Write|Edit` (benswift), iTerm2 status on `Notification`/`Stop`/`PermissionRequest` (jml), OTEL export via `env` (natsukium).
- **Plugins from a script**: benswift's `sync-agent-config` reads `enabledPlugins`/`extraKnownMarketplaces` from the tracked settings and runs `claude plugin marketplace add` / `install --scope user` one at a time ("parallel adds race on that write").
- **MCP**: ahal and liby merge `mcpServers` into `~/.claude.json` with chezmoi `modify_` scripts (ahal's only on the work machine, and it also pre-sets `hasTrustDialogAccepted`). home-manager uses a generated plugin. None of the twelve used `claude mcp add` scripts.

From the docs, the patterns relevant to this repo:

- **Hooks run outside the sandbox** **[D]** (hooks page, `DirectoryAdded`). User-level hook scripts are usually kept in `~/.claude/hooks/` and referenced by absolute or `~` path; project hooks use `${CLAUDE_PROJECT_DIR}` ([hooks: Reference scripts by path](https://code.claude.com/docs/en/hooks#reference-scripts-by-path)). **[O]** `~/.claude/hooks` is in this session's sandbox write-deny list, so a sandboxed command can't plant a hook there.
- **Protected paths follow stowed files on Linux.** **[D]** The sandbox denies writes to "most of" `~/.claude`, and "if a symlink appears at a protected settings file's path … also denies writes to the file it points to". The doc's broader "denied path through a symlink also denies the real location" note is macOS-only. **[O]** This session's write-deny list contains the repo targets `dotfiles/claude/.claude/settings.json` and `dotfiles/claude/.claude/CLAUDE.md`, so the stowed files stay protected even when the dotfiles checkout is the working directory. Whether a *folded directory* link (`~/.claude/skills` → repo) gets the same treatment on Linux isn't documented. That's another reason for `--no-folding`.
- **Git config re-open skips symlinks on Linux.** **[D]** Under `blockReadsOutsideWorkingDirectories`, sandboxed commands get `~/.gitconfig` and `~/.config/git/{config,ignore,attributes}` re-opened, but "on Linux and WSL2, a configuration file that is a symlink can stay unreadable at its own path, and git then runs without it" ([settings-reference: Sandboxed commands under the block](https://code.claude.com/docs/en/settings-reference#sandboxed-commands-under-the-block)). **[O]** This session's read re-open list has `~/.gitconfig` and `~/.config/git/attributes` but not `~/.config/git/config` or `ignore`, the two files this repo stows. Mostly harmless here because `git *` is excluded from the sandbox, but a sandboxed `git` (one in a pipe or after `cd`) runs without the user's git config: no delta, no signing config, and no global ignore. This belongs to the git and machine-local decisions.
- **Notifications**: built-in desktop notifications or `preferredNotifChannel: "terminal_bell"`, plus `Notification`/`Stop` hooks; tmux needs `allow-passthrough` ([terminal-config](https://code.claude.com/docs/en/terminal-config#get-a-terminal-bell-or-notification)). Details in the tmux/notification ticket.
- **Status line**: `statusLine.command` may use `~`; optional `padding` and `refreshInterval`; `/statusline` generates a script in `~/.claude/` ([statusline](https://code.claude.com/docs/en/statusline)) **[D]**.

## 5. Plugins, marketplaces and MCP on a fresh machine

- **[D]** A plugin is "declared" by `enabledPlugins` (`"name@marketplace": true`) and `extraKnownMarketplaces` in settings, "fetched" into `~/.claude/plugins/`, and "loaded" at session start. After an interactive session starts, Claude Code clones any declared marketplace it doesn't know and downloads enabled plugins that aren't cached ([plugins/loading: Check which stage a plugin reached](https://code.claude.com/docs/en/plugins/loading#check-which-stage-a-plugin-reached)). So a versioned `enabledPlugins` is enough for plugins to appear, from the **second** session on, on a new machine.
- **[D]** For scripted installs: "on a machine where no one has opened an interactive Claude Code session yet, the official marketplace isn't registered, so a script that installs from it runs `claude plugin marketplace add anthropics/claude-plugins-official` before the install" ([plugins/install](https://code.claude.com/docs/en/plugins/install)). `claude plugin install <p>@<m> --scope user` writes to `~/.claude/settings.json`, which here is the stowed repo file.
- **[D]** Marketplace sources: `github`, `git`, `url`, `file`, `directory`, and an inline `settings` source. A `directory` marketplace inside the dotfiles repo loads its relative-path plugins **in place** (edits apply on `/reload-plugins`, no version bump), and installs from it skip the network refresh. That's a way to ship personal skills, agents, hooks and MCP servers as one plugin without symlinking anything into `~/.claude`.
- **[D]** Auto-update defaults: on for Anthropic's official marketplaces, off for third-party ones; per-marketplace `autoUpdate` in `extraKnownMarketplaces` overrides. Plugin versions for `github`/`url` sources are commit SHAs, and those sources take optional `ref` (branch or tag) and `sha` fields to pin them ([marketplace reference](https://code.claude.com/docs/en/plugins/marketplace-reference)).
- **MCP**: **[D]** user-scope servers live in `~/.claude.json` and can't be stowed. Versionable routes: (a) `claude mcp add-json <name> '<json>' --scope user` run by the installer; (b) `.mcp.json` per project (project scope, approval required); (c) an MCP server bundled in a personal plugin. `${VAR}` and `${VAR:-default}` expand in `command`, `args`, `env`, `url` and `headers` of `.mcp.json` and of `~/.claude.json` entries, so tokens stay in the environment ([mcp: Environment variable expansion](https://code.claude.com/docs/en/mcp#environment-variable-expansion-in-mcp-json)).

## 6. Secrets and identifiers

- **[D]** Login credentials live in `~/.claude/.credentials.json` (Linux, `0600`) or under `CLAUDE_CONFIG_DIR`. API-key users can use `apiKeyHelper` (a command that prints a key, e.g. from a password manager) instead of `ANTHROPIC_API_KEY` in a file ([authentication](https://code.claude.com/docs/en/authentication#credential-management)).
- **[D]** The sandbox protects `~/.claude.json` and `.credentials.json` from sandboxed writes; reads of credential files should be denied with `Read(...)` rules and `sandbox.filesystem.denyRead` (both are needed: one covers Claude's file tools, the other sandboxed commands).
- **[D]** `cleanupPeriodDays` limits transcript retention; `CLAUDE_CODE_SKIP_PROMPT_HISTORY` stops writing transcripts at all.

**[R]** In the surveyed repos:

- **Ignore lists for runtime state**:
  - semyonfox's `claude/.gitignore`: `.claude.json`, `.credentials.json`, `settings.json`, `history.jsonl`, `todos/`, `statsig/`, `shell-snapshots/`, `file-history/`, `plugins/*`.
  - archibate's is about 60 entries, adding `projects/`, `sessions/`, `settings.local.json`, `CLAUDE.local.md`.
  - justinmk ignores `*` and force-adds files.
- **Private overlays**: jml's untracked `settings.private.json` (needed because, per its comment, "Claude Code reads autoMode only from the user settings file"); benswift's `private/manifest.sh`; natsukium's work `AGENTS.md` as a sops-encrypted file.
- **Templating and gating**: liby's `{{ .chezmoi.homeDir }}` and `.chezmoi.uid` (the same uid problem this repo warns about); ahal's `.chezmoiignore` drops `.claude` unless a provider flag is set; mizchi's ignores private skills.
- **Not seen**: no repo used `apiKeyHelper` or 1Password `op` references for Claude Code. They all log in with `/login`, which leaves `.credentials.json` outside the repo.

## 7. Comparison with this repo

What this repo does today:

- **Linking**: stow package `claude/` with only `settings.json` and `CLAUDE.md`. `install.sh` pre-creates `~/.claude` so stow links files, not the directory. CI runs `jq empty` on the settings, a stow dry run, and `check-install.sh` checks both links exist and the ccusage status line runs.
- **Sandbox and permissions**: sandbox on with `failIfUnavailable`, `allowUnsandboxedCommands: false`, `autoAllowBashIfSandboxed`, network allowlist for package registries, `git`/`gh`/`glab` excluded and governed by allow/ask/deny rules, read and write blocks outside working directories, credential file deny rules, socket directories hidden, bypass and auto mode disabled. This is stricter than anything Anthropic's docs show for user settings and in line with their managed examples.
- **Other keys**: model and effort, `enabledPlugins` for one official-marketplace plugin, ccusage status line, `cleanupPeriodDays: 10`, several feature kill switches.
- **Not versioned**: skills, agents, commands, rules, output styles, hooks, keybindings, MCP servers, `~/.claude.json`, auto memory.

### Gaps

1. **Stow folding for `~/.claude` subdirectories.** Both stow users in the survey pass `--no-folding`. Adding `skills/`, `agents/`, `commands/`, `rules/` or `hooks/` to the package would fold those directories into links into the repo, pulling claude.ai-synced skills (`skills/synced/`, `skills/.trash/`) into the working tree of a public repo. Use `stow --no-folding` for `claude` (or `mkdir -p` each subdirectory in `install.sh`), add `.gitignore` backstops, and extend `check-install.sh` to assert `~/.claude/skills` etc. are real directories.
2. **No user-level machine-local layer.** The `/run/user/1000` paths are the only machine-specific values today, handled by a warning. Any future per-machine value (an extra allowed domain, a work-only plugin or marketplace, a work MCP server) has no home. Options in section 3: a `--settings` wrapper file outside the repo, a `managed-settings.d` drop-in, or generating the file. This should follow the machine-local decision in the stow/chezmoi/home-manager ticket rather than be decided here.
3. **The sandbox isn't admin-required.** Because `allowUnsandboxedCommands: false` sits in user settings, a trusted repository's `.claude/settings.json` can add `excludedCommands`, network domains and write paths, or set `sandbox.enabled: false`. A small root-owned `/etc/claude-code/managed-settings.d/` drop-in (`sandbox.enabled`, `allowUnsandboxedCommands: false`, and the excluded commands and domains this setup needs, since repositories can no longer supply them) would make the user's sandbox a floor on the sudo machines. liby does this from its dotfiles with `sudo install`. That's a decision with a cost (sudo, a second file outside stow), not a must.
4. **Fresh-machine plugin install.** `enabledPlugins` names `mattpocock-skills@claude-plugins-official`, but nothing registers the official marketplace or installs the plugin; it appears only after a first interactive session. `install.sh` could run `claude plugin marketplace add anthropics/claude-plugins-official` and `claude plugin install mattpocock-skills@claude-plugins-official --scope user` (idempotent), and CI could assert `claude plugin list --json` shows it. Because the settings file is stowed, the install writes into the repo file. It should write back the same entry, which a CI `git diff --exit-code` would confirm.
5. **A symlinked `settings.json` is the minority pattern.** `/model`, `/config`, theme and plugin toggles rewrite the stowed file, so Claude-written keys land in the public repo, and nothing flags it. Most surveyed repos instead keep the live file real and merge a tracked base (plus an untracked private layer) into it with an idempotent script that has a `--check` mode: jml with stow, benswift with plain links, and the chezmoi `modify_` users. That pattern also answers gap 2. Its cost: edits made in Claude don't flow back on their own, so you need a drift check or an export step. And the README's "copy a proposal over the settings file" workflow becomes "edit the base, rerun the merge". Whether to switch belongs with the machine-local decision.
6. **Schema validation.** CI checks only that the JSON parses. Adding `$schema` gives editor validation, and CI could validate against schemastore (with the documented caveat that it lags) or run `claude doctor` in the install job, which lists rejected entries.
7. **Personal skills, agents, rules, hooks and MCP servers have no home yet.** If they come, the two documented routes are stowing them (with gap 1 fixed) or a `directory` marketplace with one personal plugin in the repo, loaded in place. The plugin route also covers MCP servers, which can't be stowed because they live in `~/.claude.json`.
8. **Sandboxed `git` loses the stowed git config.** On Linux the git-config re-open skips symlinked files, and `~/.config/git/config` is a stow link (section 4). This matters only for git calls that end up sandboxed. Note it for the git and machine-local decisions.

Not gaps: keeping `~/.claude.json`, `.credentials.json`, `projects/` and auto memory out of the repo; credential `Read` deny rules plus `denyRead`; short `cleanupPeriodDays`; settings protected from Claude by the sandbox and the README's "change it yourself" workflow.

## Sources

- Claude Code docs: [settings](https://code.claude.com/docs/en/settings), [settings reference](https://code.claude.com/docs/en/settings-reference), [.claude directory](https://code.claude.com/docs/en/claude-directory), [memory](https://code.claude.com/docs/en/memory), [permissions](https://code.claude.com/docs/en/permissions), [sandboxing](https://code.claude.com/docs/en/sandboxing), [hooks](https://code.claude.com/docs/en/hooks), [statusline](https://code.claude.com/docs/en/statusline), [terminal config](https://code.claude.com/docs/en/terminal-config), [skills](https://code.claude.com/docs/en/skills), [MCP](https://code.claude.com/docs/en/mcp), [env vars](https://code.claude.com/docs/en/env-vars), [authentication](https://code.claude.com/docs/en/authentication), [managed settings](https://code.claude.com/docs/en/managed-settings), [plugins: install](https://code.claude.com/docs/en/plugins/install), [loading](https://code.claude.com/docs/en/plugins/loading), [CLI reference](https://code.claude.com/docs/en/plugins/cli-reference), [marketplace reference](https://code.claude.com/docs/en/plugins/marketplace-reference)
- [anthropics/claude-code `examples/settings`](https://github.com/anthropics/claude-code/tree/main/examples/settings)
- [anthropics/claude-code#78162](https://github.com/anthropics/claude-code/issues/78162): atomic settings write through symlinks
- Dotfile repos (section 2 table), read 2026-12-02 through the GitHub API and web; [nix-community/home-manager `modules/programs/claude-code`](https://github.com/nix-community/home-manager/tree/master/modules/programs/claude-code). Not verified: how semyonfox applies its `lib/claude-settings.json`, mizchi's MCP setup, and the contents of Notification hooks in a few chezmoi repos found by code search. Code-search counts are samples, not totals.
- Observations: the resolved sandbox config of a Claude Code session on Linux running with this repo's stowed settings
