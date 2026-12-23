# dotfiles

My shell, git, tmux, editor and Claude Code setup for Arch Linux and Ubuntu, natively or under WSL. One script installs the tools and links the configs into place with [GNU Stow](https://www.gnu.org/software/stow/).

## Setting up a new machine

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

Under WSL, keep the keys in 1Password on Windows instead. Turn on its SSH agent (Settings > Developer), add the public key to GitHub, and check in WSL with `ssh.exe -T git@github.com`. That first run also asks you to trust GitHub's host key.

**3. Run the installer**

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/richardoberkofler/dotfiles/main/install.sh)"
```

It clones the repo to `~/dotfiles`, asks what this machine should get, installs the packages for your distro (`setup/`), makes zsh the default shell, and installs the shell and tmux plugins, and links the configs into `$HOME`. Then open a new terminal.

### Day to day

| Command | What it does |
| --- | --- |
| `dotfiles update` | pulls, installs whatever is missing, moves tools and plugins to their pinned versions, and relinks. The same as rerunning `~/dotfiles/install.sh`; safe at any time |
| `dotfiles configure` | the same, but first asks again which parts this machine gets |
| `dotfiles doctor` | checks links, versions, commit signing, logins and the Claude Code sandbox, and says how to fix what's wrong. Changes nothing |

### Choosing parts

On the first run the installer asks about each part: `zshrc`, `git`, `tmux`, `starship`, `atuin`, `lazygit`, `vscode`, `claude` and `dotnet`. Leaving one out skips its config and its tools. Without `claude`, for example, there is no Claude Code, Bun, ccusage or sandbox packages. A few general tools (ripgrep, bat, gh, glab, uv, …) are always installed.

The answers are saved in `~/.config/dotfiles/parts` and reused, so later runs only ask about parts that are new. To change them, run `dotfiles configure`. Deselecting a part unlinks its config, but doesn't uninstall anything. Tools that mise installed drop off `PATH` in new shells. To choose without questions, set `DOTFILES_PARTS="zshrc git tmux"`. Without a terminal and without saved answers, everything except the `windows` and `1password` parts is installed.

With the `git` part, it also asks whether this is a work or personal machine and writes the [machine-local git config](#machine-local-git-config).

## What's inside

Each top-level folder is a stow package whose contents mirror `$HOME`:

| Package | Configures |
| --- | --- |
| `zshrc` | zsh: zinit plugins, PATH, aliases, starship prompt, zoxide, atuin history, direnv |
| `git` | git config (delta as pager, SSH signing), global ignore, GitHub identity (`~/.config/git/github`) |
| `tmux` | tmux and its plugins |
| `atuin`, `lazygit`, `starship` | those tools |
| `mise` | versions of the tools every machine gets (always linked) |
| `dotfiles` | the `dotfiles` command (always linked) |
| `dotnet` | version of the .NET SDK |
| `vscode` | VS Code user settings (Linux; under WSL, VS Code reads its settings on Windows: use the `windows` part) |
| `1password` | git over SSH and commit signing with 1Password on Windows (WSL only) |
| `claude` | Claude Code settings and the global `CLAUDE.md` |

Not linked: `windows_terminal/` is merged into the settings on Windows, see below.

## The Windows side of WSL

Under WSL the installer also offers the `windows` part. It has to be chosen: it's off when the installer runs without questions. On every run it:

- merges `windows_terminal/settings.json` into Windows Terminal's settings and the VS Code settings from `vscode/` into VS Code's on Windows. Settings in the repo win, everything else there stays, such as your own profiles or interpreter paths. A dated `.bak` is kept whenever a file changes. Comments in these files are lost, but the `.bak` has them.
- creates `.wslconfig` if you name a folder such as `D:\WSL`, so new distros and the swap file go there. An existing `.wslconfig` is never changed. Distros you already have stay where they are.

To change a setting that's in the repo, change it there and run `dotfiles update`, or the next run sets it back. The font, [JetBrainsMono Nerd Font](https://github.com/ryanoasis/nerd-fonts/releases), has to be installed on Windows by hand.

## Everyday use

- **Edit configs in the repo.** They're linked, so changes apply right away. After adding a *new* file to a package, link it with `stow -R <package>`.
- **Python venvs** activate through direnv, only in folders you've allowed:
  `echo 'source .venv/bin/activate' > .envrc && direnv allow`
- **On Ubuntu**, `bat` and `fd` are aliases for Debian's `batcat` and `fdfind`.

## Machine-local git config

This repo is public, so it holds no work hosts, work email addresses or private IPs. Settings that belong to one machine go in `~/.config/git/local`, which git reads last if it exists and this repo ignores. The installer writes it if there is none yet, and never changes an existing one. Without it, git uses the public GitHub identity from the repo.

Every commit is signed, so each machine needs at least its signing key there:

```ini
[user]
	signingkey = ~/.ssh/id_ed25519.pub
```

A work machine uses the work profile, except in repos with a GitHub remote:

```ini
# ~/.config/git/local
[user]
	email = you@work.example
	signingkey = ~/.ssh/work.pub
[url "git@gitlab.work.example:"]
	insteadOf = https://gitlab.work.example/
[includeIf "hasconfig:remote.*.url:git@github.com:*/**"]
	path = github.local
[includeIf "hasconfig:remote.*.url:ssh://git@github.com/**"]
	path = github.local
[includeIf "hasconfig:remote.*.url:https://github.com/**"]
	path = github.local
```

```ini
# ~/.config/git/github.local
[include]
	path = github
[user]
	signingkey = ~/.ssh/personal.pub
```

Under WSL, the `1password` part makes git connect with Windows' `ssh.exe` and sign with 1Password, and the installer lets you pick the signing keys from the ones in 1Password. Set per-host SSH options in `%USERPROFILE%\.ssh\config` on Windows, not in WSL.

A new repo without a remote counts as work, so add the GitHub remote before the first commit.

## VS Code extensions

`install.sh` installs the extensions in `setup/vscode-extensions.txt` that are missing, on native Linux with the `vscode` part and on Windows with the `windows` part. VS Code itself must be installed already. Under WSL, VS Code adds the ones marked `wsl` inside the distro when it connects. Extensions you install yourself stay; nothing is uninstalled.

## Projects and sessions

Each project gets its own tmux session:

| Keys | What |
| --- | --- |
| prefix + `o` | pick a running session or a folder ([sesh](https://github.com/joshmedeski/sesh)); a folder gets a new session. Folders come from zoxide, so `cd` into a project once first |
| prefix + `Tab` | back to the previous session |

Claude Code rings the terminal bell when it finishes or needs an answer and you seem to be away. You hear it from any session, and the status bar shows a red bell with that session's name until you visit it.

## Pinned tools

[mise](https://mise.jdx.dev) installs atuin, glab, lazygit, sesh, starship and the .NET SDK, at the same versions on Arch and Ubuntu. Each part lists its own tool in `<part>/.config/mise/conf.d/`, so a machine only gets the tools of its parts. To update one, change its version there and run `dotfiles update`. A new tool needs a `# renovate:` comment above it, like the others have.

On a machine set up before mise, the older copies stay installed, but the shell uses mise's.

For C#, the SDK builds .NET 10 projects. If a project's `global.json` asks for another one, run `mise install dotnet@<version>`; SDKs install side by side.

## Updating pinned versions

Once a month [Renovate](https://docs.renovatebot.com) opens one pull request with all minor updates, and separate ones for major versions (`.github/renovate.json5`). Releases must be a week old; plugins pinned to a commit have no such delay, so look at their changes before merging. Nothing merges by itself. The "Dependency Dashboard" issue lists what is pending and can start an update early. This needs the [Renovate app](https://github.com/apps/renovate) on the repo.

Merging only changes the pin. Run `dotfiles update` on each machine to apply it. To update something by hand, change its pin and do the same:

| What | Pinned in |
| --- | --- |
| mise tools | `<part>/.config/mise/conf.d/` and `mise/.config/mise/config.toml` |
| mise | `MISE_PIN` in `setup/mise.sh` |
| zinit and zsh plugins | `ver'<commit>'` in `zshrc/.zshrc` (zinit: the commit after `checkout`) |
| tmux plugins | `#<tag>` in `tmux/.config/tmux/tmux.conf` |
| TPM, ccusage | `setup/plugins.sh` |
| JetBrainsMono Nerd Font (Ubuntu) | `setup/ubuntu.sh`; only installed if missing, so delete `~/.local/share/fonts/JetBrainsMono` first |

`tmux-fzf-url` has no release tags, so it follows its default branch.

## Claude Code

`claude/.claude/settings.json` runs Claude's shell commands in a sandbox: writes stay in the working directory, network goes to an allowlist of domains, and credential files and session sockets are hidden. gh, glab and the git commands that need SSH keys or signing (`commit`, `merge`, `rebase`, `cherry-pick`, `revert`, `am`, `push`, `fetch`, `pull`, `ls-remote`) run outside the sandbox when called on their own and are governed by permission rules instead: reads are allowed, commits and pushes ask, force-pushes are denied. A repo's git hooks, and commands given to `git rebase --exec`, therefore run outside the sandbox too. `claude/.claude/CLAUDE.md` tells Claude how to work within this.

A few consequences worth knowing:

- Claude can't edit its own settings file. Change it yourself, e.g. by copying a proposal over it.
- Claude works in its built-in worktrees under `.claude/worktrees/`: in a subagent started with worktree isolation, or in a session you start with `claude -w <name>`. The settings deny `git worktree add`, `move` and `remove`, so worktrees in other places are made in a normal terminal.
- uv and .NET run inside the sandbox. Their caches are writable, but the Pythons, the SDK and `NuGet.Config` are read-only, so install a missing Python or SDK yourself. If a private feed's password is in `~/.nuget/NuGet/NuGet.Config`, sandboxed commands can read it.
- Scripts that call gh or glab run inside the sandbox and fail there, because the login is hidden. Have Claude run gh or glab itself and give the script the result.
- Large command output is saved under `~/.claude/projects/<project>/<session>/tool-results`. Sandboxed commands can read those folders, for all projects, so Claude can filter the output. The session transcripts next to them stay hidden.
- The sandbox hides sockets under `/run/user/1000`. If your uid isn't 1000, `install.sh` warns; adjust those paths in the settings.

## Testing

Every push runs [CI](.github/workflows/ci.yml):

- **lint**: gitleaks scans the whole history for secrets (known false positives in `.gitleaksignore`), plus shellcheck, syntax checks, tests of the [parts selection and git identity](.github/ci/test-select.sh) and the [Windows side](.github/ci/test-windows.sh), and a stow dry run.
- **install-ubuntu**: runs `install.sh` on a fresh Ubuntu container, then [checks](.github/ci/check-install.sh) the result: default shell, links, tools, plugin and tool versions, `dotfiles doctor`, a C# build, starship config, and that no installer edited the repo. Then it reruns the installer with only some parts and checks that the rest is unlinked.
- **install-ubuntu-parts**: installs only some parts on a fresh Ubuntu and checks that the other tools stay out.
