# dotfiles

My shell, git, tmux, editor and Claude Code setup for Arch Linux and Ubuntu, natively or under WSL, and for native Windows. An installer sets up the tools and applies the configs with [chezmoi](https://www.chezmoi.io/).

## Setting up Linux or WSL

**1. Install the basics**

```bash
sudo apt-get install -y git openssh-client   # Ubuntu
pacman -Syu --noconfirm sudo git openssh     # Arch Linux (as root)
```

**2. Give the machine SSH access to GitHub.** The repo is cloned over SSH, and the installer stops early without it.

```bash
ssh-keygen -t ed25519 -C "$(whoami)@$(hostname)"
cat ~/.ssh/id_ed25519.pub   # add at https://github.com/settings/keys
ssh -T git@github.com       # should greet you by username
```

**3. Run the installer**

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/richardoberkofler/dotfiles/main/install.sh)"
```

It clones the repo to `~/dotfiles`, installs the packages for your distro (`setup/`), makes zsh the default shell, and links every config into `$HOME`. Then open a new terminal, and in tmux press prefix + `I` once to install its plugins.

Rerunning `~/dotfiles/install.sh` is safe: it pulls, installs whatever is missing, and relinks. `--no-pull` skips the pull.

### Machines set up with stow

This repo used GNU Stow before chezmoi. On such a machine, update once with:

```bash
cd ~/dotfiles && git pull && ./install.sh --no-pull
```

This removes the old links, moves files that apps had written into the repo back to `$HOME`, and links the configs again. Afterwards a plain `./install.sh` works as before.

## Setting up Windows

In PowerShell, without admin rights:

```powershell
winget install Git.Git   # then open a new terminal
git clone https://github.com/richardoberkofler/dotfiles "$HOME\dotfiles"
powershell -ExecutionPolicy Bypass -File "$HOME\dotfiles\install.ps1"
```

To load the profile in PowerShell 7 too, run `install.ps1` once more from `pwsh`. `-SkipPackages` applies only the configs. The first run keeps every file it replaces as `<file>.bak`.

If the machine also has WSL, that's a separate machine to this repo: set it up as Linux, inside the distro.

## What's inside

`home/` mirrors `$HOME`, with chezmoi's names: `dot_config` is `.config`, and a `.tmpl` file is a template.

| Config | Linux, WSL | Windows |
| --- | --- | --- |
| zsh: zinit plugins, aliases, starship, zoxide, atuin, direnv | yes | |
| PowerShell profile: starship, zoxide, aliases | | yes |
| git: delta as pager, SSH signing, global ignore, GitHub identity | yes | yes |
| tmux and its plugins | yes | |
| lazygit, starship, atuin | yes | yes (atuin itself isn't installed) |
| VS Code user settings (under WSL, VS Code reads the Windows ones) | yes | yes |
| Windows Terminal | | yes |
| Claude Code settings and global `CLAUDE.md` | yes | |

`home/.chezmoiignore` decides what goes where. The Claude Code settings stay off Windows because they require the sandbox, which only exists in WSL2 there: Claude Code would exit at startup.

## Everyday use

- **On Linux, edit configs in the repo.** They're linked, so changes apply right away. After adding a *new* file under `home/`, run `chezmoi apply`.
- **On Windows, configs are copies**, because links need Developer Mode there. After a change in the repo, run `chezmoi apply`. After a change in an app's own settings, `chezmoi re-add` copies it into the repo. VS Code's and lazygit's files are templates on Windows, so change those in the repo. `chezmoi diff` shows what differs.
- **Python venvs** activate through direnv, only in folders you've allowed:
  `echo 'source .venv/bin/activate' > .envrc && direnv allow`
- **On Ubuntu**, `bat` and `fd` are aliases for Debian's `batcat` and `fdfind`.

## Machine-local git config

This repo is public, so it holds no work hosts, work email addresses or private IPs. Settings that belong to one machine go in `~/.config/git/local`, which git reads last if it exists. For example:

```ini
[user]
	email = you@work.example
[url "git@gitlab.work.example:"]
	insteadOf = https://gitlab.work.example/
```

These values override everything in the tracked config, including the GitHub identity, so a work email set here also applies in GitHub repos. To keep the public identity there, add this below it:

```ini
[includeIf "hasconfig:remote.*.url:git@github.com:*/**"]
	path = github
[includeIf "hasconfig:remote.*.url:ssh://git@github.com/**"]
	path = github
[includeIf "hasconfig:remote.*.url:https://github.com/**"]
	path = github
```

## Updating plugins

Everything that runs on every shell start is pinned, so updates are deliberate:

| What | Pinned in | To update |
| --- | --- | --- |
| zinit and zsh plugins | `ver'<commit>'` in `home/dot_zshrc` | change the hash, then `zinit update <plugin>` |
| tmux plugins | `#<tag>` in `home/dot_config/tmux/tmux.conf` | change the tag, then prefix + `U` |
| TPM | commit in `setup/common.sh` | change the hash, then check it out in `~/.tmux/plugins/tpm` |
| chezmoi (Ubuntu) | version and checksums in `setup/ubuntu.sh` | change them, delete `~/.local/bin/chezmoi`, then rerun `install.sh` |
| ccusage | version in `setup/common.sh` | change it, then `bun add -g ccusage@<version>` |

`tmux-fzf-url` has no release tags, so it follows its default branch. lazygit and starship come from their official releases rather than apt, because the configs use options apt's older versions don't know.

## Claude Code

`home/dot_claude/settings.json` runs Claude's shell commands in a sandbox: writes stay in the working directory, network goes to an allowlist of domains, and credential files and session sockets are hidden. git, gh and glab need SSH keys, signing and their logins, so they run outside the sandbox when called on their own and are governed by permission rules instead: reads are allowed, commits and pushes ask, force-pushes are denied. `home/dot_claude/CLAUDE.md` tells Claude how to work within this.

A few consequences worth knowing:

- Claude can't edit its own settings file. Change it yourself, e.g. by copying a proposal over it.
- Claude works in its built-in worktrees under `.claude/worktrees/`: in a subagent started with worktree isolation, or in a session you start with `claude -w <name>`. The settings deny `git worktree add`, `move` and `remove`, so worktrees in other places are made in a normal terminal.
- The sandbox hides sockets under `/run/user/1000`. If your uid isn't 1000, `install.sh` warns; adjust those paths in the settings.

## Testing

Every push runs [CI](.github/workflows/ci.yml):

- **lint**: gitleaks scans the whole history for secrets (known false positives in `.gitleaksignore`), plus shellcheck and syntax checks.
- **install-ubuntu**: runs `install.sh` on a fresh Ubuntu container, then [checks](.github/ci/check-install.sh) the result: default shell, links, tools, plugin pins, starship config, and that no installer edited the repo.
- **install-windows**: runs `install.ps1` without the WinGet packages on native Windows, then [checks](.github/ci/check-install.ps1) the configs.
