# What do stow, chezmoi, yadm and home-manager offer for machine-local config, secrets, no-sudo installs and WSL?

Research for issue #30, an input to "Keep stow, or move to another dotfiles
manager?" (#37) and "How do machines differ: machine-local config and a
configs-only install without sudo?" (#38).

The machines: a WSL (Ubuntu) work laptop, Arch, native Ubuntu, and SSH hosts
that may have no sudo. The repo is public and holds no secrets and no personal
or work identifiers. 1Password is the password manager; under WSL its CLI is
the Windows `op.exe`.

Sources were read on 2026-12-02: each tool's official docs and its source,
releases and issues on GitHub, the Nix manual and nix.dev, 1Password's
developer docs (now at 1password.dev; the old developer.1password.com URLs
redirect there), Microsoft Learn, and Claude Code's docs, changelog and issues.
Points marked **inference** are conclusions drawn from those sources that no
source states. Two things were tested locally (git 2.53.0): see
[Tested here](#tested-here).

## Short answers

1. **Machine-local config.** Only chezmoi has a built-in per-machine value
   store that lives outside the repo: the `[data]` section of
   `~/.config/chezmoi/chezmoi.toml`. A `promptStringOnce` in a committed
   `.chezmoi.toml.tmpl` fills it on first `init`. yadm stores `local.class`,
   `local.hostname` and similar in the yadm repo's own git config, which is
   never committed; these choose *which file* applies, not *values*.
   Home Manager can only read a value that isn't in the flake through
   `--impure` or a private flake input, because flakes ignore untracked
   files. Stow has nothing. For the actual case, though (a work email and
   per-host signing keys in git), **git's own `[include] path = …` to an
   untracked file works with all four managers**. A missing include file is
   silently skipped (tested), so the committed config stays the same on
   every machine.
2. **Templating.** chezmoi uses Go `text/template` plus sprig, can detect WSL
   (`.chezmoi.kernel.osrelease`), and a template that renders empty removes
   the file. yadm has a small built-in awk processor (`if`/`else` with
   `==`/`!=` only, no `elif`) or esh/j2cli/envtpl, and reports the OS as
   `WSL`. Home Manager uses the Nix language and program modules. Stow has
   none.
3. **1Password.** Only chezmoi integrates natively (`onepasswordRead` etc.).
   Its `onepassword.command` can be set to `op.exe`, which the chezmoi owner
   recommended for WSL in an issue. chezmoi calls `op` again on every
   `apply`, `diff` or `status` that renders such a template, and the template
   fails on machines without `op` unless guarded. yadm and stow have no
   integration: you'd call `op inject` from bootstrap or `install.sh`. Home
   Manager has third-party modules (opnix with a service-account token,
   sops-nix, agenix). Secrets must stay out of the world-readable
   `/nix/store`. 1Password documents that desktop-app (biometric) unlock
   doesn't work for a Linux `op` inside WSL: call the Windows `op.exe`.
4. **No-sudo installs.** chezmoi is one binary: `sh -c "$(curl -fsLS
   get.chezmoi.io/lb)"` puts it in `~/.local/bin`. yadm is one bash script
   that needs git and awk. Stow is Perl, and installs to a user prefix with
   `./configure --prefix`. **Home Manager is not realistic without root**:
   Nix needs `/nix`, created by root. The rootless options (a chroot store
   via user namespaces, nix-portable/proot) lose the binary cache or carry
   heavy overhead. Their `$HOME` symlinks would point at store paths that
   don't exist outside the namespace (inference).
5. **Machines drifting apart.** Stow links have no content drift, but stow
   has no diff either, only conflict detection. chezmoi has `diff`, `status`,
   `verify` (exit code), `merge` and `re-add`; `apply` asks before
   overwriting a target that was edited locally. yadm is plain git with
   `$HOME` as the work tree, so `yadm status`/`diff` show local edits
   directly. But template outputs are silently re-rendered over local edits
   on almost every `yadm` command. Home Manager is fully declarative, with
   generations and `--rollback`.
6. **Windows-side files of WSL.** None manages them well from inside WSL.
   Symlinks created by WSL on `/mnt/c` can't be followed by Windows apps.
   That evidence is third-party (a Trail of Bits post and a WSL issue);
   Microsoft doesn't document it. So **copying is the only safe route**:
   - in a chezmoi `run_` script (the chezmoi FAQ "strongly discourages"
     targets outside home and suggests scripts instead), or chezmoi running
     natively on Windows;
   - in a yadm bootstrap, or a second yadm repo with `-w /mnt/c/Users/<u>`;
   - in a Home Manager `home.activation` script (`home.file` refuses paths
     outside `$HOME`);
   - in an `install.sh` step with stow.
7. **Migrating from this stow repo.**
   - chezmoi has an official guide: `chezmoi add --follow` imports what a
     symlink points to. `.chezmoiroot` can keep the source state in a
     subdirectory, so README, `setup/` and CI can stay at the repo root.
     The stow packages collapse into one `$HOME`-shaped tree.
   - yadm has no guide. The repo's work tree becomes `$HOME`, so README,
     `docs/` and `.github/` would be checked out into `~` (inference).
   - Home Manager reuses files as they are (`home.file."x".source = ./x`,
     or `mkOutOfStoreSymlink` for editable links). It needs Nix on every
     machine.
   - All three need `stow -D` first, because each treats leftover stow links
     as foreign.
8. **Costs, especially for Claude Code.** Claude Code writes
   `~/.claude/settings.json` itself, e.g. `/config`, the theme and `/model`.
   What happens to those writes:
   - **stow:** the write lands in the repo through the link and shows up
     in `git diff`.
   - **yadm:** the file in `$HOME` *is* the tracked file, so the same holds.
   - **chezmoi:** the target is a copy. Every Claude-side write (and every
     edit Claude makes to `~/.config/...`) is local drift until
     `chezmoi re-add`, and `re-add` refuses templates. So a templated
     `settings.json` can't take Claude's writes back at all.
   - **Home Manager:** the file is a read-only store link. Claude Code then
     applies changes "for the current session only". Alternatives:
     `programs.claude-code.mutableSettings`, which merges into a writable
     file, or `mkOutOfStoreSymlink`, which behaves like stow.

   Separately, Claude's Edit/Write tools handle symlinks badly: an open
   report says they replace symlinks with regular files, and in this session
   Edit refused to write through one. So Claude should edit the repo path,
   not the `$HOME` path, under any symlink-based layout.
9. **Maintenance in 2026.**
   - chezmoi: very active (v2.74.2 on 2026-11-22, monthly minors).
   - Home Manager: active (26.11 stable in November 2026).
   - GNU Stow: stable but quiet (2.4.1, Sep 2024, current in Arch and
     Ubuntu ≥ 24.04).
   - **yadm has stalled**: 3.5.0 (Mar 2025) is the latest, there have been
     no commits since March 2025, and a collaborator wrote in March 2026
     that development "has been slow". Its OBS package repos are gone.

## Comparison

| | GNU Stow 2.4.1 | chezmoi 2.74 | yadm 3.5.0 | Home Manager 26.11 |
| --- | --- | --- | --- | --- |
| **What lands in `$HOME`** | Relative symlinks into the repo; whole dirs if not pre-created (folding) | Regular files (copies); opt-in `mode = "symlink"` for plain files only | The tracked files themselves (`$HOME` is the git work tree); alternates are symlinks, templates generated copies | Symlinks into the read-only `/nix/store`; `mkOutOfStoreSymlink` for links into a checkout |
| **Machine-local values outside repo** | None (use git `[include]` to an untracked file) | `[data]` in `~/.config/chezmoi/chezmoi.toml`, filled by `promptStringOnce` on `init` | `local.class/hostname/user/os…` in the repo's uncommitted git config; selects files, no values | Only via `--impure` (env/abs path) or a private flake input; untracked files invisible to flakes |
| **Templating** | None | Go templates + sprig; WSL detectable; empty output deletes target | awk built-in (if/else, `==`/`!=`), or esh/j2cli/envtpl; OS reported as `WSL` | Nix language, program modules generate configs |
| **Per-machine file selection** | Separate packages per host (convention) | `.chezmoiignore` (always a template) | `##os.WSL`, `##class.work`, `##hostname.x` suffixes | Separate `homeConfigurations` + modules |
| **1Password** | None (script `op inject`) | Native `onepassword*` functions; `onepassword.command = "op.exe"` works under WSL; calls `op` on every apply/diff | None (bootstrap/esh calling `op`) | Third-party: opnix (service account), sops-nix/agenix (encrypted in repo) |
| **Install without sudo** | Perl script; `./configure --prefix=~/.local` (needs Perl) | Single binary to `~/.local/bin` via `get.chezmoi.io/lb` | Single bash script; needs git, awk | Not realistic: Nix needs root to create `/nix` |
| **Drift visibility** | None beyond conflicts; `chkstow` lists foreign/broken links | `diff`, `status`, `verify`, `merge`, `re-add`; `apply` prompts on locally edited targets | `yadm status/diff` (untracked hidden); template output silently overwritten | Declarative; generations, `--rollback`; collision aborts activation |
| **Windows-side files** | Not usable (WSL symlinks on `/mnt/c` unreadable to Windows) | `run_` script copies, or chezmoi native on Windows; outside-home targets "strongly discouraged" | Bootstrap copies, or second repo with `-w` | `home.activation` script; `home.file` refuses outside `$HOME` |
| **Migrating from this repo** | n/a | Official guide; `add --follow`; `.chezmoiroot` keeps repo root free | No guide; repo root becomes `$HOME` | Reuse files as `source`; add Nix + flake |
| **Claude Code writes to `~/.claude/settings.json`** | Land in repo via link | Local drift until `re-add` (not for templates) | Land in tracked file directly | Session-only (read-only), or `mutableSettings` merge |
| **Learning curve** | Lowest | Moderate (source-name attributes `dot_`, `private_`, `.tmpl`, scripts) | Low (git with another work tree) | Highest (Nix, flakes still experimental) |
| **Maintenance (Dec 2026)** | Stable, quiet | Very active | Stalled since Mar 2025 | Active |

## Cross-cutting facts

### Keeping identifiers out of a public repo, whatever the manager

- git includes take a path "subject to tilde expansion", and relative paths
  are relative to the including file
  ([git-config: Includes](https://git-scm.com/docs/git-config#_includes)).
  Tested here with git 2.53.0: an `[include] path = ~/.config/git/<missing>`
  is silently skipped. So a committed `git/config` can end with an include of
  `~/.config/git/local` (untracked, per machine), holding the work email,
  `includeIf` blocks for the work host and `allowedSignersFile`. That covers
  the uncommitted identity split the map mentions, with no manager feature
  at all.
- What a manager adds is *creating* that local file on a new machine:
  - chezmoi: `promptStringOnce` during `init`
    ([setup](https://www.chezmoi.io/user-guide/setup/),
    [init functions](https://www.chezmoi.io/reference/templates/init-functions/)).
  - yadm: a bootstrap prompt.
  - Home Manager: an `--impure` read.
  - stow: an `install.sh` prompt.
- File names can leak identifiers too:
  - yadm `##hostname.<internal-host>` alternates and Home Manager's
    auto-selected `homeConfigurations."user@host"` both put the hostname into
    the public repo
    ([HM CLI lookup](https://github.com/nix-community/home-manager/blob/master/home-manager/home-manager)).
  - Generic names avoid this: `##class.work`, `.#work`.

### 1Password under WSL

- Biometric/app-integration unlock "authenticates over a local connection to
  the 1Password app on your Windows host, so it isn't available to a CLI
  binary installed inside the Linux side of WSL". Install the CLI on Windows
  and call `op.exe` from WSL
  ([about biometric unlock](https://www.1password.dev/cli/about-biometric-unlock/)).
- A zsh alias `op=op.exe` (as in `zshrc/.zshrc`) doesn't apply to programs
  that exec `op`. chezmoi runs `exec.Command(c.Onepassword.Command, …)`, so
  it needs `onepassword.command = "op.exe"`
  ([source](https://raw.githubusercontent.com/twpayne/chezmoi/master/internal/cmd/onepasswordtemplatefuncs.go),
  [chezmoi#3090](https://github.com/twpayne/chezmoi/issues/3090)).
- `op inject -i tpl -o out` resolves `op://vault/item/field` references in a
  template. Files containing only references "can be safely checked into
  Git", and resolved files should be deleted when no longer needed
  ([secret references](https://www.1password.dev/cli/secret-references/),
  [config files](https://www.1password.dev/cli/secrets-config-files/)).
  This is the manager-independent route for stow, yadm and Home Manager.
- SSH agent and signing under WSL: `core.sshCommand ssh.exe`, plus
  `op-ssh-sign-wsl.exe` (moved to
  `/mnt/c/Users/<User>/AppData/Local/Microsoft/WindowsApps/` in 1Password
  8.11.18). Each WSL session needs its own approval
  ([WSL integration](https://www.1password.dev/ssh/integrations/wsl/)).
- Environment variables reach `op.exe` only if listed in `WSLENV`
  ([WSL filesystems](https://learn.microsoft.com/en-us/windows/wsl/filesystems)).
  That matters for `OP_SERVICE_ACCOUNT_TOKEN`.
- Service accounts (`OP_SERVICE_ACCOUNT_TOKEN`) can't access the built-in
  Personal/Private/Employee vaults
  ([get started](https://www.1password.dev/service-accounts/get-started/)).
  They suit CI more than a personal laptop.

### Windows-side files

- Windows Terminal's `settings.json` is at
  `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\`
  (Preview: `…WindowsTerminalPreview_8wekyb3d8bbwe…`; unpackaged installs:
  `%LOCALAPPDATA%\Microsoft\Windows Terminal\`). JSON fragment extensions
  are an alternative
  ([install docs](https://learn.microsoft.com/en-us/windows/terminal/install)).
- `/mnt/c` is DrvFs; symlinks there are stored as reparse points
  ([file permissions](https://learn.microsoft.com/en-us/windows/wsl/file-permissions)).
  Microsoft doesn't say whether Windows apps follow them; third-party
  evidence says they don't
  ([Trail of Bits](https://blog.trailofbits.com/2024/02/12/why-windows-cant-follow-wsl-symlinks/),
  [WSL#3301](https://github.com/microsoft/WSL/issues/3301)).
  Use `wslpath` rather than a hard-coded `/mnt/c`
  ([interop](https://learn.microsoft.com/en-us/windows/dev-environment/wsl-interop)).
- Upshot: every manager ends up *copying* Windows-side files from a script.
  Only chezmoi can also run natively on Windows with the same repo, which
  the design FAQ mentions as "first-class support for Windows"
  ([design FAQ](https://www.chezmoi.io/user-guide/frequently-asked-questions/design/)).
  Which route to take is the subject of the ticket "How can a dotfiles repo
  manage the Windows side of a WSL setup?" (#35).

### Claude Code and symlinked or generated config

- **What Claude Code writes itself**
  ([settings](https://code.claude.com/docs/en/settings),
  [.claude directory](https://code.claude.com/docs/en/claude-directory)):
  - `~/.claude/settings.json` "when you save a user setting, such as the
    theme", from `/config` and from `/model` saved as default.
  - "Don't ask again" goes to the project's `settings.local.json`.
  - `~/.claude.json` holds account, MCP and per-project state. Its old
    versions rotate into `~/.claude/backups/`.
- **Read-only settings:** if `~/.claude/settings.json` can't be written
  ("because another tool generates it or links it to a read-only copy"), a
  change applies to the current session only (same settings page).
- **Symlinked settings work today for stow's layout.** The changelog has fixes
  for symlinked settings paths (1.0.61), hot reload of a symlinked
  `settings.json` (2.1.139), relative symlinks under a symlinked `~/.claude`
  (2.1.181) and sandbox cleanup no longer deleting a stow/home-manager
  symlink (2.1.247)
  ([CHANGELOG](https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md)).
- **Still open:**
  [#78162](https://github.com/anthropics/claude-code/issues/78162). The
  settings writer resolves only one hop of a symlink chain: EROFS with a
  read-only middle hop (Nix), or a silently replaced middle link. A plain
  one-hop stow link isn't affected.
- **Edit/Write tools:**
  [#28376](https://github.com/anthropics/claude-code/issues/28376) reports
  that they replace symlinks with regular files via atomic rename. It was
  closed as stale, with no fix in the changelog. In this worktree-isolated
  subagent session, Edit *refused* to write through a symlink (absolute and
  relative) and asked for the target path; see [Tested here](#tested-here).
  Either way, under stow Claude should edit `~/dotfiles/<pkg>/…`, not the
  `$HOME` path.
- **Drift from Claude's own writes:**
  [#13908](https://github.com/anthropics/claude-code/issues/13908) asks to
  split runtime state out of `settings.json` because dotfile managers see
  Claude's writes as drift (closed as duplicate). Under chezmoi this is
  constant: `apply` prompts on the file each time Claude has changed it.

## GNU Stow

- **Version:** 2.4.1 (2024-09-08) is current
  ([home page](https://www.gnu.org/software/stow/),
  [NEWS](https://raw.githubusercontent.com/aspiers/stow/master/NEWS)).
  - 2.4.0 made `--dotfiles` work on `dot-*` directories.
  - 2.4.1 matches ignore lists on package-side names and parses `.stowrc`
    shell-style.
  - Packaged as 2.4.1 in Arch
    ([extra/stow](https://archlinux.org/packages/extra/any/stow/)) and in
    Ubuntu Noble and later; Jammy has 2.3.1
    ([Launchpad](https://launchpad.net/ubuntu/+source/stow)).
- **Machine-local:** no templating or host logic
  ([manual](https://www.gnu.org/software/stow/manual/stow.html)). The tools
  it has:
  - `-t`/`-d`
  - ignore lists (`.stow-local-ignore`, `~/.stow-global-ignore`)
  - `.stowrc` (cwd, then `~`)
  - `--override`/`--defer`

  So per-host differences mean per-host packages (a convention) or files
  outside stow (git includes).
- **Drift:** stow checks for conflicts first. If there are any, they "are
  displayed and then Stow terminates without making any modifications". It
  never compares contents. `-n -v` previews; `chkstow -b/-a/-l` lists
  broken, foreign and owned links
  ([stow.texi](https://raw.githubusercontent.com/aspiers/stow/master/doc/stow.texi)).
- **`--adopt`** moves an existing target into the package, and the manual
  warns it "is specifically intended to alter the contents of your stow
  directory".
- **No sudo:** needs Perl ≥ 5.6.1. Install with
  `./configure --prefix=… && make install` and `--with-pmdir`
  ([INSTALL.md](https://raw.githubusercontent.com/aspiers/stow/master/INSTALL.md)),
  or run `perl stow/bin/stow` directly (manual, "Bootstrapping"). Whether
  Perl and stow exist on a given SSH host is not documented anywhere; check
  per host.
- **Folding:** a missing target directory becomes one symlink to the
  package directory. `--no-folding` disables it. This is why `install.sh`
  pre-creates `~/.claude`; without it, Claude Code's runtime data would land
  in the repo.
- **Secrets, Windows side:** nothing. Windows files have to be copied by a
  script, as `windows_terminal/` is today.

## chezmoi

- **Version:** v2.74.2 (2026-11-22), with roughly one minor release a month.
  Commits landed the day before this research
  ([releases](https://github.com/twpayne/chezmoi/releases)).
- **Model:** the source repo lives in `~/.local/share/chezmoi`, and per-machine
  config in `~/.config/chezmoi/chezmoi.toml`. `apply` computes the target
  state and writes regular files.
  ([setup](https://www.chezmoi.io/user-guide/setup/)).
- **Machine-local:**
  - `[data]` in the config (use mode 0600 if it's private), filled on
    `init` from a committed `.chezmoi.toml.tmpl` with `promptStringOnce`.
  - `.chezmoiignore` is always a template, so files can be skipped per OS
    or per data value.
  - `.chezmoidata.*` lives in the repo, so it isn't private, and it can't be
    a template.
  - Sources: [machine differences](https://www.chezmoi.io/user-guide/manage-machine-to-machine-differences/),
    [.chezmoiignore](https://www.chezmoi.io/reference/special-files/chezmoiignore/),
    [.chezmoidata](https://www.chezmoi.io/reference/special-files/chezmoidata-format/).
- **Templating:** Go `text/template` + sprig. Variables include `os`,
  `hostname`, `kernel`, `osRelease` and `username`
  ([variables](https://www.chezmoi.io/reference/templates/variables/)).
  WSL is detected with
  `.chezmoi.kernel.osrelease | lower | contains "microsoft"`
  ([Windows](https://www.chezmoi.io/user-guide/machines/windows/)).
- **1Password:**
  - Functions: `onepassword`, `onepasswordRead` (runs `op read`),
    `onepasswordDocument` and the field helpers.
  - Config: `onepassword.command` (default `op`) and `mode` (`account`,
    `connect` or `service`).
  - Sources: [functions](https://www.chezmoi.io/reference/templates/1password-functions/),
    [guide](https://www.chezmoi.io/user-guide/password-managers/1password/).
  - Results are cached in memory for one run only, so each `apply`/`diff`
    calls `op` again. A maintainer says that's by design
    ([chezmoi#4668](https://github.com/twpayne/chezmoi/issues/4668)).
  - On a machine without `op` the template errors (from the source). Guard
    with `lookPath` or skip the files via `.chezmoiignore`
    ([lookPath](https://www.chezmoi.io/reference/templates/functions/lookPath/)).
- **No sudo:** `sh -c "$(curl -fsLS get.chezmoi.io/lb)"` installs to
  `~/.local/bin`. `… -- init --apply <user>` installs and applies in one go.
  A musl build is offered; Arch and Debian packages exist
  ([install](https://www.chezmoi.io/install/)).
- **Drift:**
  - `diff`, `status` (columns: last written vs actual, actual vs target)
    and `verify` (exit 1 on any difference).
  - `merge` (three-way) and `re-add` ("will not overwrite templates").
  - `apply` prompts when a target changed since chezmoi last wrote it;
    `--force` skips the prompt.
  - Sources: [status](https://www.chezmoi.io/reference/commands/status/),
    [verify](https://www.chezmoi.io/reference/commands/verify/),
    [re-add](https://www.chezmoi.io/reference/commands/re-add/),
    [apply](https://www.chezmoi.io/reference/commands/apply/).
- **Windows side:**
  - Targets outside the destination dir are "strongly discouraged". Use
    `run_` scripts, or separate `--config`/`--source`/`--destination` runs
    ([design FAQ](https://www.chezmoi.io/user-guide/frequently-asked-questions/design/)).
  - The owner's advice: treat each WSL instance as its own machine.
    Outside-home targets "won't be implemented"
    ([chezmoi#3956](https://github.com/twpayne/chezmoi/issues/3956)).
- **Scripts and externals** (could replace `install.sh` and `setup/`):
  - `run_onchange_`/`run_once_` scripts can be templates that pick apt or
    pacman. They run alphabetically, and `before_`/`after_` control timing.
    The docs say to use them "sparingly"
    ([scripts](https://www.chezmoi.io/user-guide/use-scripts-to-perform-actions/)).
  - `.chezmoiexternal` fetches git repos or archives, e.g. TPM
    ([externals](https://www.chezmoi.io/user-guide/include-files-from-elsewhere/)).
- **Costs:**
  - Source names carry attributes: `dot_`, `private_`, `executable_`,
    `symlink_`, `modify_`, `run_`, `.tmpl`, …
    ([attributes](https://www.chezmoi.io/reference/source-state-attributes/)).
  - Edits made in `$HOME` (by you, an editor or Claude) stay local until
    `chezmoi add`/`re-add`/`merge`. The intended workflow is `chezmoi edit`
    (`--apply`/`--watch`) or editing in `chezmoi cd`
    ([usage FAQ](https://www.chezmoi.io/user-guide/frequently-asked-questions/usage/),
    [daily operations](https://www.chezmoi.io/user-guide/daily-operations/)).
  - `mode = "symlink"` exists, but only for files that are "not encrypted,
    executable, private, or a template"
    ([target types](https://www.chezmoi.io/reference/target-types/)).
- **CI:**
  - `init` takes `--promptString key=value`, `--promptDefaults`, and
    `--one-shot` (meant for containers)
    ([init](https://www.chezmoi.io/reference/commands/init/)).
  - Global flags `--dry-run` and `--no-tty`
    ([global flags](https://www.chezmoi.io/reference/command-line-flags/global/)).
  - `chezmoi docker run` exists
    ([docker](https://www.chezmoi.io/reference/commands/docker/)).
  - There is no first-party GitHub Actions guide.

## yadm

- **Version:** 3.5.0 (2025-03-03) is the latest tag. There are no GitHub
  Releases, and `master` and `develop` have had no commits since March 2025
  ([tags](https://github.com/yadm-dev/yadm/tags),
  [commits](https://github.com/yadm-dev/yadm/commits/develop)).
  - "Is the project dead?": "It's not dead, although development has been
    slow lately" (March 2026,
    [yadm#544](https://github.com/yadm-dev/yadm/issues/544)).
  - The OBS/Fedora repos are gone, and nobody has time to recreate them
    ([yadm#551](https://github.com/yadm-dev/yadm/issues/551)).
- **Model:** a bare repo at `~/.local/share/yadm/repo.git` with `$HOME` as
  the work tree. Most git commands work as `yadm <cmd>`
  ([getting started](https://yadm.io/docs/getting_started),
  [man page](https://raw.githubusercontent.com/yadm-dev/yadm/master/yadm.1)).
  Untracked files are hidden (`status.showUntrackedFiles no`).
- **Machine-local:**
  - Alternates select files by suffix: `##os`, `##distro`, `##class`,
    `##hostname`, `##user`, `##arch`, `##default`, `##template`, with `~`
    to negate. Values are case-insensitive.
  - `yadm config local.class work` and the other `local.*` keys are stored
    "in the local repository, not in the shared repository".
  - These choose files; values come only from templates reading `env.*`
    ([alternates](https://yadm.io/docs/alternates)).
- **Templating:**
  - The built-in awk processor supports `if`/`else`/`endif` with `==` and
    `!=` and `include`. Other processors: esh, j2cli (issue: unmaintained),
    envtpl ("might not be maintained").
  - The OS reports as `WSL` when `/proc/version` contains "microsoft".
  - Sources: [templates](https://yadm.io/docs/templates),
    [yadm#503](https://github.com/yadm-dev/yadm/issues/503).
- **Secrets:**
  - `yadm encrypt` uses gpg or openssl; transcrypt and git-crypt run as
    `yadm transcrypt`/`yadm git-crypt`. The docs recommend a *private* repo
    for encrypted files even so
    ([encryption](https://yadm.io/docs/encryption)).
  - There is no 1Password support; it only appears on the roadmap wish list
    ([yadm#483](https://github.com/yadm-dev/yadm/issues/483)).
- **No sudo:** download the script and put it on PATH
  ([install](https://yadm.io/docs/install)). Dependencies (from the source):
  git; awk for templates; gpg/openssl, esh and j2 optional.
  `yadm clone --bootstrap <url>` runs `~/.config/yadm/bootstrap` without
  asking ([bootstrap](https://yadm.io/docs/bootstrap)).
- **Drift:**
  - Edits to tracked files show directly in `yadm status`/`diff`.
  - Template output is replaced (`mv -f`) whenever the rendered content
    differs. That re-render runs after every git pass-through command, and
    after clone, encrypt/decrypt and `config local.*`.
  - So edits to generated files vanish
    ([source](https://raw.githubusercontent.com/yadm-dev/yadm/master/yadm),
    [PR #454](https://github.com/yadm-dev/yadm/pull/454), unmerged since 2023).
- **Windows side:** only the configured work tree is managed
  ([FAQ](https://yadm.io/docs/faq)). The FAQ's `sysyadm` pattern shows a
  second repo with its own `--yadm-dir`/`--yadm-data` and `-w`. There is no
  `/mnt/c` guidance.
- **Costs:**
  - The lowest conceptual overhead (it's git), and Claude edits the real
    tracked files.
  - But the whole of `$HOME` is a work tree of a public repo. The only
    safeguards are `.gitignore`/`info/exclude` and an optional `pre_commit`
    hook (e.g. running gitleaks)
    ([hooks](https://yadm.io/docs/hooks)).
  - No CI guidance for users.

## Home Manager

- **Version:** 26.11 became stable in November 2026; master is 27.05
  ([26.11 notes](https://nix-community.github.io/home-manager/release-notes/rl-2611.html)).
  - The manual still calls channels "the standard way". Flake support "is
    still experimental"
    ([installation](https://nix-community.github.io/home-manager/installation.html),
    [flakes](https://nix-community.github.io/home-manager/nix-flakes.html)).
  - Nix 2.36 still lists flakes as experimental
    ([features](https://nix.dev/manual/nix/latest/development/experimental-features.html)).
- **Machine-local:** flakes see only files tracked by git, and copy the
  flake into the store ([nix.dev flakes](https://nix.dev/concepts/flakes),
  [nix flake](https://nix.dev/manual/nix/latest/command-ref/new-cli/nix3-flake.html)).
  So a gitignored `local.nix` is invisible in pure mode. The options:
  - `--impure` with an absolute path or `getEnv`;
  - a private or `path:` input with `--override-input`;
  - leaving the value to runtime, e.g. `programs.git.includes = [{ path =
    "~/.config/git/local"; }]`
    ([programs.git](https://nix-community.github.io/home-manager/options/home-manager/programs/git.html)).

  Anything that enters Nix lands in the world-readable store.
- **Templating:** the Nix language. `home.file.<n>.text|source` and
  `xdg.configFile` take paths relative to `$HOME`; program modules generate
  native config files
  ([home options](https://nix-community.github.io/home-manager/options/home-manager/home.html)).
- **Secrets:**
  - sops-nix's HM module needs systemd user services and decrypts to
    `$XDG_RUNTIME_DIR` ([sops-nix](https://github.com/Mic92/sops-nix)).
  - agenix decrypts to `$XDG_RUNTIME_DIR/agenix`, and warns against identity
    paths that copy keys into the store
    ([agenix reference](https://ryantm.github.io/agenix/reference/)).
  - opnix pulls `op://` references with a service-account token file
    ([opnix](https://github.com/brizzbuzz/opnix/blob/main/docs/configuration-reference.md)).
  - 1Password ships a shell-plugins HM module
    ([1Password Nix](https://www.1password.dev/cli/shell-plugins/nix/)).
  - Nothing is documented for `op.exe`.
- **No sudo:**
  - The single-user install still needs `/nix`: "If you don't have sudo,
    manually create /nix as root"
    ([installing](https://nix.dev/manual/nix/latest/installation/installing-binary.html)).
  - A chroot store (`--store ~/nix`) works only with user namespaces, and
    relocating the store rules out cache.nixos.org, so everything is built
    from source
    ([local store](https://nix.dev/manual/nix/latest/store/types/local-store.html)).
  - nix-portable falls back to proot ("significant performance overhead").
    Programs outside it can't call programs inside
    ([nix-portable](https://github.com/DavHau/nix-portable)).
  - The Determinate installer needs root in every mode
    ([nix-installer](https://github.com/DeterminateSystems/nix-installer)).
- **Drift:**
  - Generations, `home-manager switch --rollback`
    ([rollbacks](https://nix-community.github.io/home-manager/usage/rollbacks.html)).
  - An existing file aborts activation. `-b backup` moves only non-symlinks
    aside, and `force = true` "can silently delete local changes"
    ([dotfiles](https://nix-community.github.io/home-manager/usage/dotfiles.html)).
- **Windows side:** `home.file` errors on targets outside `$HOME`
  ([files.nix](https://github.com/nix-community/home-manager/blob/master/modules/files.nix)).
  A `home.activation` DAG entry after `writeBoundary` can copy files
  anywhere, but HM doesn't track them. NixOS-WSL only applies to a NixOS
  distro.
- **Costs:**
  - Store links are read-only. HM's own guidelines say "A store symlink may
    fail writes or be replaced by a regular file, causing later activation
    collisions"
    ([guidelines](https://nix-community.github.io/home-manager/contributing/guidelines.html)).
  - For self-rewriting configs, HM offers
    `programs.claude-code.mutableSettings` (merges into a writable file,
    loses comments, removed keys stay)
    ([claude-code module](https://nix-community.github.io/home-manager/options/home-manager/programs/claude-code.html))
    and `programs.vscode.profiles.<n>.mutableUserSettings`.
  - Steepest learning curve; old generations hold disk until collected.
- **CI:** no first-party HM guide. nix.dev's recipe uses
  `cachix/install-nix-action`
  ([CI recipe](https://nix.dev/guides/recipes/continuous-integration-github-actions)).
  Building `.#homeConfigurations.<n>.activationPackage` and running
  `./result/activate` is what the CLI itself does.

## What migrating this repo would take

What exists today: eight stow packages. `install.sh` installs packages
(`setup/*.sh`, sudo), runs `chsh`, pre-creates `~/.claude`, backs up blocking
files, then runs `stow -R`. `windows_terminal/` is copied by hand. CI lints,
runs `stow -n`, runs the installer in an `ubuntu:26.04` container, and
`.github/ci/check-install.sh` asserts that every config's `realpath` is inside
`~/dotfiles`.

None of the alternatives replace the system-level part of `install.sh`: apt or
pacman, `chsh`, locales. All of them keep a bootstrap script; they change
how configs land.

### Stay on stow

- **Machine-local:** add `[include] path = ~/.config/git/local` at the end of
  `git/.config/git/config` (it must come after `[user]` to override it). An
  `install.sh` step creates a stub, or prompts for it, if missing.
- **Secrets:** an optional `op inject` step for templates of `op://`
  references, writing untracked files.
- **No sudo:** a configs-only mode in `install.sh` that skips `setup/*.sh`
  and `chsh`. Needs `stow` on the host, or a vendored or user-prefix install
  (Perl required).
- **Windows side:** a copy step guarded by `$WSL_DISTRO_NAME`, using
  `wslpath`.
- **CI:** unchanged. A no-sudo job could run the configs-only mode as a user
  without sudo.
- **Existing machines:** rerun `install.sh`.
- **Claude Code:** unchanged. Writes go to the repo through the link, so they
  show up as diffs to commit or revert.

### chezmoi

- **Layout:** put a `.chezmoiroot` (e.g. `home`) at the repo root so README,
  `setup/`, `docs/` and `.github/` stay outside the source state. Merge the
  eight packages into one tree, renaming as you go:
  - `git/.config/git/config` becomes `home/dot_config/git/config`
  - `zshrc/.zshrc` becomes `home/dot_zshrc`
  - `claude/.claude/settings.json` becomes `home/dot_claude/settings.json`

  The `mkdir -p ~/.claude` workaround goes away: chezmoi creates the
  directory and writes only the files it manages.
- **Machine-local:** a `.chezmoi.toml.tmpl` that asks for a work email and
  similar values once, and a templated `git/config` (or the untracked
  include). Keep templates away from `settings.json`, or Claude's writes
  can't be re-added.
- **install.sh and setup/:** a `run_onchange_before_install-packages.sh.tmpl`
  that picks apt or pacman. TPM can come from `.chezmoiexternal`.
  `install.sh` shrinks to installing chezmoi and running `chezmoi init
  --apply`, which also works without sudo.
- **Secrets:** `onepasswordRead` in templates, with `onepassword.command =
  "op.exe"` on WSL. Guard with `.chezmoiignore`/`lookPath` for SSH hosts and
  CI.
- **Windows side:** a `run_onchange_after_` script, conditional on WSL, that
  copies Windows Terminal settings via `wslpath`.
- **CI:** replace `stow -n` with `chezmoi apply --dry-run`. In the container,
  use `chezmoi init --apply --promptString …`. Replace the `realpath` checks
  in `check-install.sh` with `chezmoi verify`.
- **Existing machines (one-off):** `stow -D` every package, then `chezmoi
  init --apply`. Alternatively `chezmoi add --follow` on each link, but
  rebuilding from the repo is cleaner.
- **Day-to-day change:** edit through `chezmoi edit` or the source tree,
  then `chezmoi apply`. Every write Claude Code makes to
  `~/.claude/settings.json` needs a `chezmoi re-add`, or `apply` prompts.

### yadm

- **Layout:** the repo root becomes `$HOME`. Every config moves to its
  `$HOME`-relative path at the repo root (`.config/git/config`, `.zshrc`,
  `.claude/settings.json`, …).
  - README, `docs/`, `.github/`, `setup/` and `install.sh` would then be
    checked out into `~` (inference from the work-tree model; no doc
    covers this).
  - Avoiding that means moving them under e.g. `~/.config/yadm/`, where
    the bootstrap lives anyway. GitHub then wouldn't show a root README.
- **install.sh:** becomes `~/.config/yadm/bootstrap`; `setup/*.sh` is
  sourced from there.
- **Machine-local:** `local.class work` plus `##class.work` alternates, or
  the untracked git include.
- **Secrets:** none built in; `op inject` from bootstrap.
- **CI:** clone into a test user's home with `yadm clone --bootstrap`.
  Adapt `check-install.sh`: files are real, not links, so check
  `yadm status` is clean instead of `realpath`.
- **Existing machines:** `stow -D` everything, then `yadm clone`. Resolve the
  files that clone leaves unmodified, e.g. with `yadm checkout "$HOME"`.
- **Risks:** a public repo whose work tree is all of `$HOME`, and a project
  with no release since March 2025.

### Home Manager

- **Layout:** add `flake.nix` and `home.nix` with `home.file`/`xdg.configFile`
  entries pointing at the existing files (no renames needed). Optionally
  convert git, tmux, zsh and starship to program modules later.
  `home.packages` could replace the user-level tools in `setup/*.sh`, but
  `chsh`, locales, bubblewrap/socat for the Claude sandbox and the distro
  basics stay in a script.
- **Machines:** Nix installed with root on Arch, Ubuntu and WSL. The
  no-sudo SSH hosts need a separate, non-Nix path (stow or plain copies), so
  two install mechanisms exist side by side.
- **Claude Code:**
  - `~/.claude/settings.json` via `mkOutOfStoreSymlink` to the checkout,
    which behaves like stow today; or `programs.claude-code` with
    `mutableSettings`.
  - Plain `home.file` would make it read-only, and Claude Code's own
    settings writes become session-only.
  - Watch [#78162](https://github.com/anthropics/claude-code/issues/78162)
    for symlink chains.
- **Machine-local:** the untracked git include, or `--impure`.
- **Secrets:** opnix, sops-nix or agenix, or `op inject` in an activation
  script.
- **CI:** an install-nix action, `nix build
  .#homeConfigurations.ci.activationPackage`, `./result/activate` in the
  container, then the existing checks adapted to store links.
- **Existing machines:** install Nix, `stow -D` everything (HM won't back up
  foreign symlinks), then `home-manager switch`.

## Tested here

- **git include of a missing file:** with git 2.53.0, a config containing
  `[include] path = ~/.config/git/does-not-exist` followed by `[user] name`
  read back `user.name` without error. The missing include is silently
  ignored.
- **Claude Code Edit/Write through a symlink:** in this worktree-isolated
  subagent session, the Edit and Write tools refused a relative stow-style
  link (`home/conf.txt -> ../repo/conf.txt`) as a path that "cannot be
  safely resolved". They refused an absolute link with "it is a symbolic
  link. Write to the link's target path instead". The links were left
  intact. Not tested: a normal (non-isolated) session, where #28376 reports
  silent replacement instead.

## Unverified or open

- Whether Perl and stow are present on the no-sudo SSH hosts. Check on each
  host; this decides whether a configs-only stow install needs a vendored
  stow.
- Whether Windows apps can follow symlinks that WSL created on `/mnt/c`
  (third-party evidence only), and whether Windows Terminal keeps a
  symlinked `settings.json` when it saves.
- How Claude Code's Edit/Write behave on symlinks in a normal session in the
  current release (#28376 closed without a fix; this session refused rather
  than replaced).
- chezmoi on a machine without `op`: the behaviour comes from the source, not
  the docs. A bare `op.exe` being found relies on WSL appending the Windows
  PATH.
- Home Manager inside nix-portable or a chroot store: inferred from READMEs,
  untested.
- yadm's minimum bash version and whether the `seed` template has been
  released: not stated.
