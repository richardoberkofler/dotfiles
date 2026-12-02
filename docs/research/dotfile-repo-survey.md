# Which practices do maintained dotfile repos with a similar stack use that this one lacks?

Research for wayfinder ticket #29 (map #28). Gathered 2026-12-02. Research only: nothing here is configured or enabled. Every practice links to the file where it was seen; repos were read through the GitHub API on the default branch as of this date.

## Answer in short

The repo already does the hard parts well: pinned plugins, a real install in CI with a check script, gitleaks over the whole history, no installer allowed to touch tracked files. What the surveyed repos have and this one lacks falls into five groups:

1. **Convergence after the first install.** An `update` command that pulls (with guards), shows what changed, restows and upgrades tools; a `--doctor`/`--dry-run` mode; a safe uninstall. Today rerunning `install.sh` only installs what is *missing*.
2. **A machine-local layer.** Sourced-if-present local files (`~/.zshrc.local`, a `conf.d`, `[include] path = …_corp`) and a per-machine profile file (`work`, `minimal`, `no-sudo`) written once on first run.
3. **Packages as data.** Package lists and pinned versions in files rather than inline in `apt-get`/`pacman` lines, split into "needs sudo" and "user-local", which gives the no-sudo mode for free.
4. **CI that proves convergence.** An Arch container job, a second install run (idempotency), a simulated-WSL job, a doctor/dry-run check against an empty `HOME`, and pre-commit as the single lint entry point (with a forbidden-identifiers hook for a public repo).
5. **Bootstrap without a key.** Clone over HTTPS, push over SSH (`pushInsteadOf`).

The ranked list is at the end.

## Scope

Six sibling research tickets already cover the manager choice, pin-update automation, Claude Code config, tmux session switching and notifications, secrets and SSH keys, and the Windows side of WSL. This survey covers what they don't: repo structure, bootstrap and re-sync UX, machine-local overrides, package lists, CI and testing, docs, shell/tmux/git conventions, and small workflow wins. Where a finding overlaps a sibling, it links there instead of repeating it:

- [What do stow, chezmoi, yadm and home-manager offer…](https://github.com/richardoberkofler/dotfiles/issues/30) (`research/dotfile-managers`)
- [How can pinned plugins and tools get automatic update PRs?](https://github.com/richardoberkofler/dotfiles/issues/31) (`research/pin-updates`)
- [How do others keep Claude Code config in their dotfiles?](https://github.com/richardoberkofler/dotfiles/issues/32) (`research/claude-code-dotfiles`)
- [How do others switch tmux projects and sessions, and get notified by Claude Code?](https://github.com/richardoberkofler/dotfiles/issues/33) (`research/tmux-sessions`)
- [How do others provision secrets and SSH keys across machines, including WSL with 1Password?](https://github.com/richardoberkofler/dotfiles/issues/34) (`research/secrets-ssh-keys`)
- [How can a dotfiles repo manage the Windows side of a WSL setup?](https://github.com/richardoberkofler/dotfiles/issues/35) (`research/wsl-windows-side`)

## This repo today (baseline)

- **Structure:** GNU stow, one top-level package per tool (`zshrc`, `git`, `tmux`, `atuin`, `lazygit`, `starship`, `vscode`, `claude`); `windows_terminal/` is copied by hand.
- **Bootstrap:** `install.sh` is a `curl | bash` one-liner that clones over SSH (a GitHub key must exist first), sources `setup/arch.sh` or `setup/ubuntu.sh`, then `setup/common.sh`, then backs up conflicting files to `.bak` next to the original and runs `stow -R`.
- **Re-sync:** rerunning `install.sh` pulls, installs whatever is missing and restows. No dry-run, no update command, no uninstall; installed tools never converge on a changed pin (see the pin-updates research).
- **Packages:** inline in one `pacman`/`apt-get` line per distro; lazygit, starship, atuin and the Nerd Font from upstream `latest` on Ubuntu.
- **Machine-local overrides:** none for zsh or tmux. git has an `includeIf` for GitHub remotes only.
- **No sudo:** every path assumes sudo (`apt-get`, `pacman`, `chsh`, `sudo install`).
- **zsh:** one `.zshrc`, zinit with commit pins, plain `compinit` on every start, starship, zoxide, atuin (initialised on first prompt), direnv.
- **tmux:** one `tmux.conf`, TPM with tag pins, catppuccin, resurrect and continuum.
- **CI:** gitleaks, shellcheck (`-S warning`), `bash -n`/`zsh -n`/tmux `source-file -n`, `jq empty`, a stow dry run, and a real `install.sh` run in `ubuntu:26.04` checked by `.github/ci/check-install.sh`. No Arch, no second run, no schedule, no formatter, no pre-commit hooks.
- **Docs:** one README (setup, packages, everyday use, updating plugins, Claude Code, testing) plus `docs/agents/`.

## Repos surveyed

Chosen from GitHub topic searches (`dotfiles` + `wsl`, `atuin`, `stow`/`tmux`) for a similar stack and commits in late 2026; the last-push dates were checked through the API on 2026-12-02.

| Repo | Stack | Last activity | Why chosen |
|---|---|---|---|
| [felipecrs/dotfiles](https://github.com/felipecrs/dotfiles) | chezmoi, Ubuntu incl. WSL, zsh (oh-my-zsh) | commit 2026-10-08, push 2026-12-01 | Ubuntu/WSL focus, container test harness with a simulated-WSL variant, one guarded upgrade command |
| [jwnmulder/dotfiles](https://github.com/jwnmulder/dotfiles) | chezmoi, mise, zsh; Linux, WSL2, Windows | commit 2026-12-02 | Package manifest split by "can elevate", pinned versions file, per-profile CI matrix, pre-commit in CI |
| [twpayne/dotfiles](https://github.com/twpayne/dotfiles) | chezmoi (its author), zsh | commit 2026-11-16 | Machine classification, HTTPS clone then SSH, install/remove package scripts. No CI |
| [thiagowfx/.dotfiles](https://github.com/thiagowfx/.dotfiles) | GNU stow, one package per tool, zsh, Justfile | push 2026-12-02 | Closest structural twin: stow packages, work overlay includes, prek/pre-commit stack |
| [morandeirachema/console](https://github.com/morandeirachema/console) | zsh + zinit + starship + atuin + tmux + sesh, own linker, WSL-aware | push 2026-11-21 | Exact stack match; `--dry-run`/`--doctor`, uninstall, checksum-verified binaries, distro matrix with idempotency checks. Caveat: created 2026-07, no stars, one author |
| [gbraad-dotfiles/upstream](https://github.com/gbraad-dotfiles/upstream) | stow, zsh, tmux, many distros | commit 2026-11-25 | `dotfiles` CLI with subcommands, per-machine INI toggles, no-sudo helpers (no `chsh`, no stow) |
| [weikinhuang/dotfiles](https://github.com/weikinhuang/dotfiles) | bash framework, own symlinker, WSL1/WSL2 overlays | commit 2026-11-28 | Layered local overrides, cached `tool init` output, bats tests for the bootstrap with WSL mocks |
| [rwxrob/dot](https://github.com/rwxrob/dot) | bash, per-tool `setup`, Linux/WSL2/macOS | commit 2026-12-02 | Best Linux-side WSL2 handling, `./check` script with `forbid` rules, generated machine-local env |
| [excalith/.dotfiles](https://github.com/excalith/.dotfiles) | zsh/fish, per-OS profiles incl. Arch and `wsl_ubuntu` | commit 2026-08-07 | Arch + Ubuntu + WSL in one installer; local stub files. No CI |
| [Alex-D/dotfiles](https://github.com/Alex-D/dotfiles) | zsh, starship, WSL2 Ubuntu | commit 2026-05-19 | Committed `wsl.conf` with `appendWindowsPath=false`; lazy-loaded toolchains. Low relevance otherwise |

Skimmed and dropped: [elithrar/dotfiles](https://github.com/elithrar/dotfiles) (mostly macOS; one idea kept, below), [IvanWng97/dotfiles](https://github.com/IvanWng97/dotfiles) (moved to chezmoi on macOS; two CI ideas kept). `shunk031/dotfiles`, a well-known chezmoi repo with heavy CI, now returns 404.

Reference points:

- **[webpro/awesome-dotfiles](https://github.com/webpro/awesome-dotfiles):** mostly a tool list. Relevant pointers: `conf.d`-style shell directories, the shell startup-order articles, `xdg-ninja` for auditing `$HOME`, and yutkat/dotfiles listed as "use CI to test and measure startup speeds" on Arch/Ubuntu/Fedora (not opened).
- **[dotfiles.github.io](https://github.com/dotfiles/dotfiles.github.com):** thin. Its tips suggest gitignore templates, submodules/subtree for third-party code, and "different branches for different boxes"; nothing on testing or bootstrap UX.
- **chezmoi's comparison table:** already worked through in the dotfile-managers research; not repeated.
- **Popular but stale, for structure only:** [holman/dotfiles](https://github.com/holman/dotfiles) (topic folders auto-loaded by glob, `~/.localrc`, [`bin/dot`](https://github.com/holman/dotfiles/blob/HEAD/bin/dot) as the "run periodically" update command, [`script/bootstrap`](https://github.com/holman/dotfiles/blob/HEAD/script/bootstrap) generating `gitconfig.local` from an `.example`) and [mathiasbynens/dotfiles](https://github.com/mathiasbynens/dotfiles/blob/HEAD/.bash_profile) (sources `~/.path` and `~/.extra` if readable, for uncommitted settings).

One general observation: CI is rare. twpayne, rwxrob, weikinhuang and excalith have no GitHub Actions at all (weikinhuang and rwxrob test locally). This repo's CI, with a real install and a check script, is already ahead of most; the gaps are in *what* it proves, not whether it exists.

## Practices

Each entry: what it is, where it was seen, and whether it fits here.

### 1. Bootstrap and re-sync

**1.1 Clone over HTTPS; push over SSH.** The installer needs no key: the public repo is cloned anonymously, and SSH is used only for pushes, via `[url "git@github.com:"] pushInsteadOf = https://github.com/` or by switching the remote later.
- Seen: thiagowfx's [gitconfig](https://github.com/thiagowfx/.dotfiles/blob/master/git/.gitconfig) (`pushInsteadOf`); twpayne's [set-origin-url script](https://github.com/twpayne/dotfiles/blob/master/home/.chezmoiscripts/run_onchange_after_set-origin-url.sh.tmpl) (HTTPS clone, `set-url` to SSH afterwards); weikinhuang's [bootstrap.sh](https://github.com/weikinhuang/dotfiles/blob/master/bootstrap.sh) (HTTPS, tarball if git is missing); console's [bootstrap.sh](https://github.com/morandeirachema/console/blob/main/bootstrap.sh); excalith (tarball first, SSH `origin` attached later).
- Fit: **yes.** Corroborates point 5 of the secrets-and-SSH-keys research and settles the map's "bootstrap before SSH keys exist" item. Replacing the global `insteadOf` with `pushInsteadOf` also lets CI drop `GIT_CONFIG_GLOBAL=/dev/null` in `check-install.sh`.

**1.2 An update command with guards and a "what's new" summary.** One command that pulls only when the checkout is clean, on the default branch and has nothing unpushed; prints `git log old..new`; re-applies the config; then upgrades installed tools (system packages, `uv tool upgrade`, plugin managers).
- Seen: felipecrs [`full-upgrade`](https://github.com/felipecrs/dotfiles/blob/master/home/dot_local/bin/executable_full-upgrade.tmpl) (skips the pull on uncommitted changes, a non-default branch or unpushed commits; prints "What's new?"); jwnmulder [`do-upgrade-all`](https://github.com/jwnmulder/dotfiles/blob/main/home/private_dot_local/bin/executable_do-upgrade-all.tmpl) (pacman, `uv tool upgrade --all`, `mise upgrade`); gbraad's `dotfiles up|restow|unstow` in [install.sh](https://github.com/gbraad-dotfiles/upstream/blob/main/install.sh); holman's `bin/dot`.
- Fit: **yes**, as a small `dot` script in a stowed `~/.local/bin` or as `install.sh update`. Its plugin step is where the "installers converge on the pin" work from the pin-updates research lands (`zinit update`, TPM checkout of the pinned tag, ccusage version compare). A guarded pull matters here because `install.sh` today runs a bare `git pull` on whatever is checked out.

**1.3 `--dry-run` and `--doctor`.** Dry-run prints every action instead of doing it. Doctor checks tools, links and local-file permissions and exits non-zero if anything needs fixing.
- Seen: console's [install.sh](https://github.com/morandeirachema/console/blob/main/install.sh) (`--dry-run`, `--doctor`, both run in CI against an empty `HOME` that must stay empty); IvanWng97's [bootstrap workflow](https://github.com/IvanWng97/dotfiles/blob/main/.github/workflows/bootstrap.yml) runs `make doctor` after the second bootstrap.
- Fit: **yes, cheaply.** `stow -n -v` already is a dry run for the links; a `--doctor` adds `command -v` checks for each tool, link checks (what `check-install.sh` does today) and pin comparisons. Moving the check script's logic into `install.sh --doctor` gives one check for CI and for real machines.

**1.4 Remember install options.** Re-runs reuse the flags of the first run.
- Seen: weikinhuang saves options to `~/.config/dotfiles/.install` ([bootstrap.sh](https://github.com/weikinhuang/dotfiles/blob/master/bootstrap.sh)); rwxrob writes `~/.config/dot/env` ([config/bash/setup](https://github.com/rwxrob/dot/blob/main/config/bash/setup)); twpayne/felipecrs/jwnmulder keep answers in the chezmoi config ([twpayne `.chezmoi.toml.tmpl`](https://github.com/twpayne/dotfiles/blob/master/home/.chezmoi.toml.tmpl)).
- Fit: **yes**, merges with 2.2 below (one per-machine profile file).

**1.5 Backups in one dated folder, plus a run log.** Instead of `.bak` files next to each original, copy everything a run replaces into `~/backup/<timestamp>/` (owner-only), log each command and exit code to `~/.local/state/…/install-<ts>.log`, and repeat warnings at the end. weikinhuang additionally deletes the target instead of backing it up when it's identical to the repo file.
- Seen: console [install.sh](https://github.com/morandeirachema/console/blob/main/install.sh) (`BACKUP_DIR="$HOME/backup/zsh/$STAMP"`); weikinhuang [bootstrap.sh](https://github.com/weikinhuang/dotfiles/blob/master/bootstrap.sh).
- Fit: **yes, small.** Today a second conflicting run would overwrite the first `.bak`.

**1.6 Safe uninstall.** Remove only links that point into the repo, never real files; undo the few non-stow changes; safe to run twice.
- Seen: console [uninstall.sh](https://github.com/morandeirachema/console/blob/main/uninstall.sh); thiagowfx [Justfile](https://github.com/thiagowfx/.dotfiles/blob/master/Justfile) `unstow`; twpayne's [remove-packages script](https://github.com/twpayne/dotfiles/blob/master/home/.chezmoiscripts/linux/run_onchange_before_remove-packages.sh.tmpl) for packages no longer wanted.
- Fit: **partly.** `stow -D` covers links. More useful here is the *removed-packages* half: a list of packages the installer takes away again, so existing machines converge when a tool is dropped (part of the map's migration-path condition). This also matters if the manager decision moves off stow: the migration starts with `stow -D`.

**1.7 Keep going on failure, report at the end.** Each step is a function; failures are collected and reported together with a non-zero exit.
- Seen: rwxrob's top-level [`setup`](https://github.com/rwxrob/dot/blob/main/setup) ("setup did not finish for: …").
- Fit: **yes, for the no-sudo hosts**, where some steps are expected to fail. Today `set -e` stops at the first failure.

### 2. Machine-local overrides

**2.1 Sourced-if-present local files, outside the repo.** The shared config ends by sourcing a local file that is never committed; git uses `[include]`, which silently skips a missing file.
- Seen:
  - zsh/bash: console sources `~/.zshrc.local` only if owned by the user and not group/world-writable, and ships a [`zshrc.local.example`](https://github.com/morandeirachema/console/blob/main/zsh/zshrc.local.example) ([.zshrc](https://github.com/morandeirachema/console/blob/main/zsh/.zshrc)); thiagowfx sources `~/.zshrc.d` and `~/.zshrc.d.corp` ([.zshrc.local](https://github.com/thiagowfx/.dotfiles/blob/master/zsh/.zshrc.local), [.profilerc](https://github.com/thiagowfx/.dotfiles/blob/master/profile/.profilerc)); weikinhuang sources `~/.bash_local` and `~/.bash_local.d/*.sh` plus per-phase hooks ([bashrc.sh](https://github.com/weikinhuang/dotfiles/blob/master/bashrc.sh)); rwxrob sources `~/.bash_personal`, `~/.bash_private`, `~/.bash_work`; mathiasbynens `~/.extra`; holman `~/.localrc`.
  - git: thiagowfx ends with `[include] path = .gitconfig_corp`; weikinhuang's [gitconfig](https://github.com/weikinhuang/dotfiles/blob/master/gitconfig) ends with `~/.gitconfig.local`.
  - Stubs: excalith's installer `touch`es `~/.zsh.local`, `~/.bash.local` and `~/.config/git/config.local` so the hooks always exist ([symlink.sh](https://github.com/excalith/.dotfiles/blob/main/system/wsl_ubuntu/symlink.sh)).
- Fit: **yes, central.** Exactly what the map's "no identifiers in the repo" note needs: `~/.zshrc.local` (work aliases, SSH-host-specific bits), `~/.config/git/local` (work email, signing keys, `allowedSignersFile`, as the dotfile-managers research found), and `source-file -q ~/.config/tmux/local.conf`. Feeds [How do machines differ: machine-local config and a configs-only install without sudo?](https://github.com/richardoberkofler/dotfiles/issues/38). Console's ownership/permission check is a cheap hardening worth copying.

**2.2 A per-machine profile written once.** The installer classifies the machine (work/personal, minimal, has sudo, WSL) on the first run, from environment hints or one question, and stores the answer outside the repo; config and re-runs read it.
- Seen: twpayne classifies by hostname, Codespaces/devcontainer variables and username, asks once if there is a TTY, and defaults to "ephemeral, headless" otherwise ([.chezmoi.toml.tmpl](https://github.com/twpayne/dotfiles/blob/master/home/.chezmoi.toml.tmpl)); felipecrs has a "minimum mode", on by default in devcontainers ([.chezmoi.yaml.tmpl](https://github.com/felipecrs/dotfiles/blob/master/home/.chezmoi.yaml.tmpl)); jwnmulder has profiles plus a `can_elevate` flag ([.chezmoi.yaml.tmpl](https://github.com/jwnmulder/dotfiles/blob/main/home/.chezmoi.yaml.tmpl)); gbraad reads `~/.config/dotfiles/local/<name>.ini` before the repo default, with `stow.<pkg> = true` toggles ([dotfiles.ini](https://github.com/gbraad-dotfiles/upstream/blob/main/config/.config/dotfiles/dotfiles.ini)).
- Fit: **yes.** An untracked `~/.config/dotfiles/host.env` (`PROFILE=work`, `SUDO=0`, `MINIMAL=1`) is the switch the no-sudo configs-only install needs. Avoid twpayne's hostname matching: it would put hostnames into the public repo.

**2.3 Pin the dotfiles repo's own identity.** An `includeIf "gitdir:~/dotfiles/"` so commits to this repo always use the personal identity, even on the work laptop.
- Seen: jwnmulder's [git config](https://github.com/jwnmulder/dotfiles/blob/main/home/private_dot_config/git/config.tmpl).
- Fit: **yes, one line.** Input for [How should git identities, signing and aliases be set up?](https://github.com/richardoberkofler/dotfiles/issues/41).

### 3. Packages and no-sudo installs

**3.1 Package lists as data, split by "needs sudo".** Lists in files, not inline in commands: a system list (skipped without sudo) and a user-local list.
- Seen: jwnmulder's [packages.yaml](https://github.com/jwnmulder/dotfiles/blob/main/home/.chezmoidata/packages.yaml) (`packages_elevated`, "skipped on machines where .can_elevate is false"), from which the mise tool list is generated; felipecrs's `wanted_packages`/`unwanted_packages` in its [Homebrew script](https://github.com/felipecrs/dotfiles/blob/master/home/.chezmoiscripts/run_after_30-install-homebrew-packages.sh.tmpl); excalith's `apt_install` with a `dpkg -s` check and an OK line per package ([utils_ubuntu.sh](https://github.com/excalith/.dotfiles/blob/main/scripts/utils/utils_ubuntu.sh)).
- Fit: **yes.** `setup/packages/{arch,ubuntu}.txt` plus a user-local list gives the no-sudo mode almost for free (`sudo -n true` fails, skip the system list). Settles the map's "package manifest" item, though its exact shape depends on [Keep stow, or move to another dotfiles manager?](https://github.com/richardoberkofler/dotfiles/issues/37) (chezmoi would use `.chezmoidata`).

**3.2 One file of pinned versions for release binaries, installed into `~/.local/bin`.**
- Seen: jwnmulder's [versions.yaml](https://github.com/jwnmulder/dotfiles/blob/main/home/.chezmoidata/versions.yaml) (about 25 tools) feeding [external_linux.yaml.tmpl](https://github.com/jwnmulder/dotfiles/blob/main/home/.chezmoiexternals/external_linux.yaml.tmpl) with per-arch assets.
- Fit: **yes.** Same as the `FOO_VERSION=` option in the pin-updates research; a single `setup/versions.env` keeps them together for Renovate. These installs already need no sudo except lazygit's `sudo install` into `/usr/local/bin`, which can move to `~/.local/bin`.

**3.3 Verify checksums of downloaded binaries.** Compare SHA-256 against the release's own `checksums.txt`/`.sha256`, refuse on mismatch or absence, with an offline test that fakes `curl` to prove every helper rejects a bad hash.
- Seen: console's [install.sh](https://github.com/morandeirachema/console/blob/main/install.sh) and [ci-checksum-check.sh](https://github.com/morandeirachema/console/blob/main/scripts/ci-checksum-check.sh).
- Fit: **maybe.** Cheap for lazygit, atuin and the font, and it proves integrity, not provenance. Most useful once versions are pinned (3.2). Not seen elsewhere.

**3.4 No-sudo helpers.** For hosts where `chsh` isn't allowed: an interactive bash that `exec`s zsh. For hosts without stow: a tiny bash replacement. When running as root (containers), set the `sudo` prefix to empty.
- Seen: gbraad's [`.bashrc-nochsh`](https://github.com/gbraad-dotfiles/upstream/blob/main/zsh/.bashrc-nochsh) and [`gstow`](https://github.com/gbraad-dotfiles/upstream/blob/main/zsh/.local/bin/gstow); twpayne's [install-packages script](https://github.com/twpayne/dotfiles/blob/master/home/.chezmoiscripts/linux/run_onchange_before_install-packages.sh.tmpl) (empty `sudo` as root); felipecrs falls back to a home-directory Homebrew when `sudo` fails.
- Fit: **yes for the `exec zsh` fallback** (the SSH hosts can't `chsh` without sudo either way). The stow replacement depends on the open question from the dotfile-managers research: whether Perl and stow exist on those hosts.

### 4. CI and testing

**4.1 Run the install twice and assert nothing changed.** Second run: no new backups, includes added exactly once, no prompts, doctor clean.
- Seen: console's [ci-lifecycle-check.sh](https://github.com/morandeirachema/console/blob/main/scripts/ci-lifecycle-check.sh) (also uninstalls twice and runs the README restore recipe); IvanWng97's [bootstrap.yml](https://github.com/IvanWng97/dotfiles/blob/main/.github/workflows/bootstrap.yml); weikinhuang's [bootstrap.bats](https://github.com/weikinhuang/dotfiles/blob/master/tests/bootstrap.bats) (run against a temp `--dir` with a stubbed `git`, asserting links, `.bak` contents and the stash/pull/pop order on a dirty repo).
- Fit: **yes, top priority for CI.** The map requires a migration path ("rerunning `install.sh`") for every hand-off; a second run in the `install-ubuntu` job is what proves it. Cheap: rerun `install.sh --no-pull` and re-run `check-install.sh`, plus "no `.bak` created".

**4.2 An Arch container job.**
- Seen: console's distro matrix (Ubuntu, Fedora, Arch, openSUSE) in [ci.yml](https://github.com/morandeirachema/console/blob/main/.github/workflows/ci.yml); jwnmulder's Ubuntu/Debian × profile matrix ([ci.yml](https://github.com/jwnmulder/dotfiles/blob/main/.github/workflows/ci.yml)); awesome-dotfiles points to yutkat/dotfiles for Arch/Ubuntu/Fedora CI.
- Fit: **yes.** `archlinux:latest` as a container job; `pacman -Syu` (already what `arch.sh` does) and yay need a non-root user with sudo, which the Ubuntu job already sets up. Settles the map's "Arch in CI" item; the no-sudo install could be a third leg once it exists (a user *without* sudo in the same container).

**4.3 A simulated-WSL job.** Fake WSL in a Linux container: set the WSL flag, put stub `wslpath`/`wslvar` (or `cmd.exe`/`powershell.exe`) on `PATH`, run the installer.
- Seen: felipecrs's [scripts/test.sh](https://github.com/felipecrs/dotfiles/blob/master/scripts/test.sh) `--variant wsl` and its [CI matrix](https://github.com/felipecrs/dotfiles/blob/master/.github/workflows/ci.yaml); weikinhuang's test helper mocks `wslpath`, `cmd.exe`, `powershell.exe` ([TESTING.md](https://github.com/weikinhuang/dotfiles/blob/master/TESTING.md)).
- Fit: **yes**, and it pairs with the `WIN_HOME` temp-dir idea in the Windows-side research. Today the WSL branches (`DISPLAY`, the `.exe` aliases, `explorer.exe` for fzf-url) are never executed in CI.

**4.4 One test script, same locally and in CI.**
- Seen: felipecrs's `scripts/test.sh` (CI calls it per matrix cell); rwxrob's [`./check`](https://github.com/rwxrob/dot/blob/main/check); thiagowfx's Justfile.
- Fit: **yes.** Today the lint steps live inline in `ci.yml`, so running them locally means copying commands.

**4.5 pre-commit (or prek) as the single lint entry point.** The same hook config runs locally and in CI: shellcheck, a secrets scanner, `actionlint`, JSON-schema checks, end-of-file/whitespace fixers, `check-executables-have-shebangs`.
- Seen: jwnmulder's [.pre-commit-config.yaml](https://github.com/jwnmulder/dotfiles/blob/main/.pre-commit-config.yaml) run in CI via [prek-action](https://github.com/jwnmulder/dotfiles/blob/main/.github/workflows/pre-commit.yml); thiagowfx's [.pre-commit-config.yaml](https://github.com/thiagowfx/.dotfiles/blob/master/.pre-commit-config.yaml) (shellcheck, gitleaks, actionlint, zizmor, check-jsonschema, codespell); weikinhuang's husky hook running shellcheck + shfmt; elithrar's installer sets `core.hooksPath .githooks` so a repo hook is active on every machine.
- Fit: **yes.** Moves gitleaks and shellcheck out of inline CI steps; `check-jsonschema` would also cover the missing `$schema` validation for `settings.json` noted in the Claude Code research.

**4.6 A forbidden-patterns check for a public repo.** A regex list that no tracked file may match, complementing gitleaks (which looks for secrets, not identifiers).
- Seen: rwxrob's `forbid DESCRIPTION REGEX` helper in [`check`](https://github.com/rwxrob/dot/blob/main/check); thiagowfx's local hook banning an employer name and [check-no-hardcoded-home.sh](https://github.com/thiagowfx/.dotfiles/blob/master/scripts/check-no-hardcoded-home.sh) rejecting `/Users/<name>` paths.
- Fit: **yes, direct match** for the map's "no personal or work identifiers" rule: work email domains, internal hostnames, `/home/<user>`, and the hard-coded `/run/user/1000`. Catch: the forbidden list itself can't contain the identifiers it guards against in clear text. Options: generic patterns (any `@` address not ending in `users.noreply.github.com`, any non-github/gitlab.com host in `url.*`), or the real list in an untracked file that only runs locally.

**4.7 Stricter shellcheck and shfmt.**
- Seen: felipecrs's [.shellcheckrc](https://github.com/felipecrs/dotfiles/blob/master/.shellcheckrc) (`external-sources=true`, `require-variable-braces`, `check-set-e-suppressed`, `check-extra-masked-returns`, `deprecate-which`, …); weikinhuang's [.shellcheckrc](https://github.com/weikinhuang/dotfiles/blob/master/.shellcheckrc) and `shfmt -i 2`.
- Fit: **yes, trivial.** CI runs `shellcheck -S warning` today; `external-sources` matters because `install.sh` sources `setup/*.sh`.

**4.8 Config syntax checks beyond shell.** Parse every TOML with `tomllib`, `git config -f <file> --list`, `dash -n` on a POSIX bootstrap.
- Seen: console's [ci.yml](https://github.com/morandeirachema/console/blob/main/.github/workflows/ci.yml).
- Fit: **yes, small.** `atuin/config.toml`, `starship.toml` and the git config aren't parsed by the lint job today (starship only indirectly, after the install).

**4.9 Scheduled CI.** No surveyed repo runs a plain scheduled build; IvanWng97 has a weekly [release-watch](https://github.com/IvanWng97/dotfiles/blob/main/.github/workflows/release-watch.yml) that compares upstream versions and has Claude read changelogs against the configs, opening an issue only for changes touching options that are set.
- Fit: **maybe.** A weekly `schedule:` on the existing workflow catches upstream breakage of the `latest` installs (the pin-updates research's option 4). Release-watch is an interesting complement to Renovate but more machinery than this repo needs now.

### 5. Shell, tmux and git conventions

**5.1 Split `.zshrc` into a `conf.d` with OS/WSL/SSH overlays.** Topic files sourced by glob, plus overlay files sourced only when a flag is set.
- Seen: jwnmulder sources `~/.config/zsh/*.zsh` and sets `ZDOTDIR` in `.zshenv` ([.zshrc](https://github.com/jwnmulder/dotfiles/blob/main/home/private_dot_config/zsh/dot_zshrc.tmpl), [.zshenv](https://github.com/jwnmulder/dotfiles/blob/main/home/dot_zshenv)); weikinhuang loads `dotenv/{linux,wsl,wsl2,ssh,tmux}/` overlays after detecting WSL by `uname -r` *and* `wslpath`, so a container on a WSL kernel isn't taken for WSL ([load.sh](https://github.com/weikinhuang/dotfiles/blob/master/dotenv/lib/load.sh), [bashrc.sh](https://github.com/weikinhuang/dotfiles/blob/master/bashrc.sh)); holman's topic glob.
- Fit: **optional.** The 147-line `.zshrc` is still readable; the payoff is a place for `wsl.zsh` and `ssh.zsh` and a natural `local.d/`. Watch stow folding: a new `~/.config/zsh/` directory would be folded into a link into the repo unless `--no-folding` is used (the Claude Code research's point 3).

**5.2 Cache `tool init` output and compinit.** Write `starship init zsh`, `zoxide init`, `atuin init`, `direnv hook` output to a cache file, regenerate when the binary is newer than the cache; run `compinit -C` (or `-i`) and rebuild the dump on install.
- Seen: weikinhuang's `internal::cached-eval` (binary `-nt` cache, atomic write) in [utils.sh](https://github.com/weikinhuang/dotfiles/blob/master/dotenv/lib/utils.sh); jwnmulder's `evalcache` plugin and a [script that deletes `.zcompdump*`](https://github.com/jwnmulder/dotfiles/blob/main/home/.chezmoiscripts/linux/run_onchange_after_50_reset_shell_completion_cache.sh.tmpl) when completions change; console's single compinit via zinit `zicompinit; zicdreplay` with `-i`, not `-C`, and a `.clone-failed` marker so a failed zinit clone isn't retried on every shell ([.zshrc](https://github.com/morandeirachema/console/blob/main/zsh/.zshrc)); rwxrob generates completions at install time.
- Fit: **likely**, but measure first: that's [Measure zsh startup time and what dominates it](https://github.com/richardoberkofler/dotfiles/issues/36), feeding [What makes the shell start fast?](https://github.com/richardoberkofler/dotfiles/issues/45). Note that `.zshrc` calls `compinit` *and* loads zsh-completions via `zinit light` before it, so a zinit-managed single compinit is a natural fit.

**5.3 Under WSL2, drop `/mnt/c` from `PATH` and link the few Windows tools wanted.** Command lookup and completion over the Windows path entries is slow.
- Seen: rwxrob's [bashrc](https://github.com/rwxrob/dot/blob/main/config/bash/bashrc) ("Searching the Windows folders that WSL2 adds to PATH is so slow…") plus [config/wsl/setup](https://github.com/rwxrob/dot/blob/main/config/wsl/setup) linking `clip.exe`, `explorer.exe`, `code` into `~/.local/bin`; Alex-D's committed [wsl.conf](https://github.com/Alex-D/dotfiles/blob/main/wsl.conf) with `appendWindowsPath=false`; weikinhuang ships `pbcopy`/`pbpaste`/`open` scripts for WSL.
- Fit: **likely, with care.** This repo relies on Windows tools by name (`ssh.exe`, `op.exe`, `explorer.exe`, `winget.exe`, `code`, `clip.exe` via tmux-yank, and possibly `op-ssh-sign-wsl.exe` from the secrets research), so each would need a link or an absolute path. Belongs with shell startup ([What makes the shell start fast?](https://github.com/richardoberkofler/dotfiles/issues/45)) and the Windows side ([How is the Windows side of WSL set up?](https://github.com/richardoberkofler/dotfiles/issues/46)). Measuring the effect on the work laptop is the first step.

**5.4 Auto-attach tmux over SSH, with an escape hatch.** Interactive SSH logins run `tmux new -A -s main`; `NOTMUX=1` skips it.
- Seen: thiagowfx's [ssh_auto_tmux.sh](https://github.com/thiagowfx/.dotfiles/blob/master/ssh_auto_tmux/.profile.d/ssh_auto_tmux.sh).
- Fit: **maybe**, for the SSH hosts (survives dropped connections). Overlaps with session switching in [How do I jump between projects and sessions?](https://github.com/richardoberkofler/dotfiles/issues/42).

**5.5 git config items not in this repo.** Most of twpayne's and thiagowfx's defaults (`rebase.updateRefs`, `merge.conflictStyle=zdiff3`, histogram + `colorMoved`, `push.autoSetupRemote`, `fetch.prune`, `branch.sort`) are already here. Missing ones seen: `rebase.autoSquash`, `transfer.fsckObjects` (twpayne [config.tmpl](https://github.com/twpayne/dotfiles/blob/master/home/dot_config/git/config.tmpl)), `gh auth git-credential` as the HTTPS credential helper (thiagowfx, twpayne only when `gh` exists), `fetch.pruneTags`, `tag.sort=version:refname`, and `diff.tool = difft` instead of `vimdiff` (thiagowfx).
- Fit: **yes, as part of the cleanup.** The gh credential helper fits HTTPS fetches from 1.1. `diff.tool` resolves one of the map's listed inconsistencies (`vimdiff` without vim). Input for [How should git identities, signing and aliases be set up?](https://github.com/richardoberkofler/dotfiles/issues/41).

### 6. Repo structure, docs and small wins

**6.1 Task runner with named targets.** A Justfile or Makefile (`stow`, `unstow`, `update`, `lint`, `test`, `doctor`).
- Seen: thiagowfx's [Justfile](https://github.com/thiagowfx/.dotfiles/blob/master/Justfile) (stows only packages whose binary is present, warns when the package-to-binary map drifts, `stow-lint` finds broken links into the repo); IvanWng97's Makefile.
- Fit: **maybe.** A `dot` script (1.2) covers the user-facing part without adding `just`. `stow-lint` (find dangling links into `~/dotfiles`) is worth having on its own: renamed or removed stow files leave dead links on existing machines today.

**6.2 Stow conventions.** Per-package `.stow-local-ignore` (gbraad ignores `\.zcompdump`); `--no-folding` (from the Claude Code research).
- Fit: **yes, if stow stays.** `.stowrc` here only ignores tmux plugins.

**6.3 Committed `.example` files for local files.** Show what belongs in the untracked local layer.
- Seen: console's [zshrc.local.example](https://github.com/morandeirachema/console/blob/main/zsh/zshrc.local.example); holman's `gitconfig.local.symlink.example`.
- Fit: **yes**, pairs with 2.1, and the example doubles as documentation of what must never be committed.

**6.4 Docs.** Most repos have thin READMEs (twpayne's is two lines). The useful patterns: weikinhuang's separate [TESTING.md](https://github.com/weikinhuang/dotfiles/blob/master/TESTING.md); rwxrob's [bin/README.md](https://github.com/rwxrob/dot/blob/main/bin/README.md) index of helper scripts, enforced by `check`; console's README restore recipe, executed by CI.
- Fit: **partly.** This README is already better than most. Once the shape settles (the map's README item), a "machine-local files" section and a "testing locally" section are what's missing; having CI execute a README recipe is a neat trick for the restore/migration steps the map requires.

**6.5 Small shell wins seen.** Adaptive `bat`/`fd` aliases (already here); `cdtmp` and `path_munge` (thiagowfx); `typeset -U path fpath` (elithrar; `fpath` isn't deduplicated here); `clone` into `~/repos/github.com/<owner>/<name>` (rwxrob); lazy-loading heavy toolchains behind self-removing aliases (Alex-D's [.zshrc](https://github.com/Alex-D/dotfiles/blob/main/.zshrc)).
- Fit: pick-and-choose; none is a decision.

## Ranked: most worth adopting

Ranked by value across all machines, fit with the map's two conditions (CI proves it, existing machines get a migration path), and cost.

1. **Machine-local layer** (2.1, 2.2, 2.3, 6.3): sourced-if-present `~/.zshrc.local`, `[include]` of `~/.config/git/local`, optional tmux `local.conf`, a per-machine `host.env`, committed `.example` files. Unblocks the identity split the map forbids committing, and the no-sudo mode. Every surveyed repo except Alex-D has some form of it (local files, a profile, or both).
2. **Install twice in CI, plus an Arch job** (4.1, 4.2): proves the "rerun `install.sh`" migration path that every hand-off relies on, and closes the map's "Arch in CI" item.
3. **HTTPS clone, SSH push** (1.1): removes the key-first step from the README, fixes bootstrap on fresh and no-sudo hosts, and lets CI drop its git-config workaround. Seen in 5 repos; already recommended by the secrets research.
4. **Packages as data with a sudo/user split, versions in one file** (3.1, 3.2, 3.4): the no-sudo configs-only install falls out of it, and the versions file is what Renovate updates.
5. **`dot update` with guards, converging installers, and `--doctor`** (1.2, 1.3): gives existing machines a single command to catch up with merged changes; the doctor becomes the shared check for CI and real machines.
6. **Forbidden-identifiers check and pre-commit as the single lint entry** (4.6, 4.5, 4.7, 4.8): enforces the public-repo rule mechanically rather than by review.
7. **Simulated-WSL CI job** (4.3): the WSL code paths are the work laptop's daily path and run nowhere in CI today.
8. **Shell startup: cached inits, one compinit, WSL2 PATH trim** (5.2, 5.3): only after the startup measurement says these matter.
9. **Dated backups, run log, removed-packages list, keep-going-on-failure** (1.5, 1.6, 1.7): small robustness wins for re-runs and no-sudo hosts.
10. **Small wins**: `stow-lint` for dangling links, auto-tmux over SSH, the missing git defaults (6.1, 5.4, 5.5).

## Not covered / open

- No surveyed repo was run; findings come from reading files. Claims were spot-checked against the source for felipecrs (`full-upgrade` guards), jwnmulder (`packages_elevated`), thiagowfx (`pushInsteadOf`, `.gitconfig_corp` include), console (`--doctor`, `--dry-run`, dated backup dir, SHA-256 checks), rwxrob (`/mnt` PATH filter, `forbid`) and weikinhuang (`cached-eval`).
- console is a young single-author repo (created 2026-07, no stars); its practices are cited because it matches the stack exactly, not as evidence of wide adoption.
- Not opened: yutkat/dotfiles (Arch/Ubuntu/Fedora CI with startup-time measurement, per awesome-dotfiles), which would be the next repo to read for the CI items.
- Whether trimming `/mnt/c` from `PATH` measurably speeds up the work laptop's shell is untested.
