# Managing the Windows side of a WSL setup

Research for [#35](https://github.com/richardoberkofler/dotfiles/issues/35), part of the map [#28 Improve the dotfiles across every daily workflow](https://github.com/richardoberkofler/dotfiles/issues/28). Feeds the decision [#46 How is the Windows side of WSL set up?](https://github.com/richardoberkofler/dotfiles/issues/46).

Question: how can a dotfiles repo that lives inside WSL manage the Windows-side config: Windows Terminal settings, VS Code settings on Windows (VS Code reads them there even when it edits files in WSL), `.wslconfig`, winget package lists and the 1Password SSH agent bridge? Options compared: linking or copying from WSL into `%USERPROFILE%`, running a Windows-side installer from WSL, and what other repos do.

Researched on 2026-12-02 against Microsoft Learn (WSL, Windows Terminal, WinGet, PowerShell), the VS Code docs, the 1Password developer docs, issues in the upstream GitHub repos, and the install scripts of public dotfile repos.

Source labels:

- **[ms: page]**: learn.microsoft.com. Pages: `wsl-config`, `filesystems`, `file-permissions`, `wsl-interop` (windows/dev-environment), `wsl-release-notes`, `wt-install`, `wt-fragments`, `winget-export`, `winget-import`, `winget-configure`, `winget-config` (configuration overview), `winget-config-create`, `ps-execution-policy`, `developer-mode`
- **[vscode: page]**: code.visualstudio.com/docs. Pages: `remote/wsl`, `configure/settings`, `configure/settings-sync`
- **[1p: page]**: 1Password developer docs (developer.1password.com, now redirecting to 1password.dev). Pages: `ssh/integrations/wsl`, `ssh/get-started`, `ssh/agent/config`
- **[gh: repo#n]**: a GitHub issue in that repo
- **[repo: owner/name]**: a public dotfiles repo's install code, read on 2026-12-02
- **[repo-local]**: this repo, at commit `cfb05df`
- **[inference]**: my reasoning from the sources, not stated by any of them
- **[unverified]**: plausible but not tested; listed at the end

## Short answer

1. **Copy, don't link.** The tools in question rewrite their own files. Windows Terminal rewrites `settings.json` when you save in its Settings UI and breaks or ignores a symlink ([gh: microsoft/terminal#10787], [#17282], [#14730]). The WSL Settings app writes `.wslconfig` [ms: wsl-config]. A Linux `ln -s` into `/mnt/c` that points at `~/dotfiles` doesn't produce a link Windows apps can follow at all: DrvFs only creates real NT symlinks when the target is relative, doesn't cross a mount point and exists. A link into the ext4 VHD crosses a mount point, so it becomes a WSL-only symlink [ms: wsl-release-notes build 17046]. A Windows-side symlink that points into `\\wsl.localhost\…` works for some apps, but it needs Developer Mode or admin rights, works only while the distro can start, and is circular for `.wslconfig` [inference]. The dotfile repos that do this all **copy** from WSL into `%USERPROFILE%` with `cp` or `rsync`, or merge JSON into the live file (section 8).
2. **Windows Terminal: put repo-owned settings in a fragment, keep the global keys merged.** A JSON fragment in `%LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\<app>\*.json` can add profiles and color schemes and **modify existing profiles** (including the WSL ones) by GUID. Terminal never writes to it [ms: wt-fragments]. Fragments can't hold global settings, and can't bind keys [gh: microsoft/terminal#17240], so `keybindings`, `defaultProfile`, `copyOnSelect` and the like still have to go into `settings.json`. A jq/python merge of a few keys is idempotent and survives UI edits. Copying the whole file over wipes them.
3. **VS Code: the Windows side is the only one that matters for UI settings.** Under Remote-WSL VS Code uses the **Windows** user settings (`%APPDATA%\Code\User\settings.json`), and the remote settings in WSL override them [vscode: remote/wsl; configure/settings]. The `vscode` stow package links `~/.config/Code/User/settings.json`, which VS Code on WSL never reads [inference from the same sources]. Options: copy the file to the Windows path from the installer; use **Settings Sync**, which works across native Linux and Windows and skips `machine`-scoped settings [vscode: configure/settings-sync]; or a Windows symlink into `\\wsl.localhost`. A user reports the symlink works for `settings.json`, but VS Code replaces a symlinked `keybindings.json` [gh: microsoft/vscode#187406].
4. **`.wslconfig`: copy it, never link it.** WSL reads it from `%UserProfile%` before the VM starts, so it can't live inside the VM. A malformed or missing file is silently ignored, and changes need `wsl --shutdown` (the "8 second rule") [ms: wsl-config]. Memory and CPU values depend on the hardware, so the repo should hold a template or only the keys that don't vary (for example `networkingMode=mirrored`). nickjj says the same in his README [repo: nickjj/dotfiles].
5. **winget: a curated list, applied from Windows or via `winget.exe` from WSL.** Two formats: `winget export`/`winget import` JSON (a flat package list) [ms: winget-export; winget-import], or a declarative **WinGet Configuration** file (`.config/configuration.winget`, YAML, DSC resources such as `Microsoft.WinGet.DSC/WinGetPackage`). The configuration file can also set Developer Mode, and `winget configure test` checks a machine against it [ms: winget-config; winget-config-create; winget-configure]. Both formats can run from WSL through interop. UAC prompts appear on the Windows desktop. An organization can turn off Developer Mode and the WinGet Configuration feature by policy [ms: developer-mode; winget-config].
6. **1Password: the Windows-side pieces are GUI toggles plus one service, not files.** Turn on "Use the SSH Agent" in Settings > Developer, and disable the Windows **OpenSSH Authentication Agent** service so 1Password can take over `\\.\pipe\openssh-ssh-agent` [1p: ssh/get-started]. With the `ssh.exe` route, SSH host config is read from the **Windows** `%USERPROFILE%\.ssh\config`, not the WSL one [1p: ssh/integrations/wsl]. The optional `agent.toml` holds vault and account names in plain text [1p: ssh/agent/config], so it doesn't belong in a public repo. The Linux-side choices (`core.sshCommand`, signer path, relay) were covered by the research for [#34](https://github.com/richardoberkofler/dotfiles/issues/34).
7. **Recommended shape [inference]:** one idempotent `setup/wsl-windows.sh` step that `install.sh` runs only under WSL. It finds the Windows profile via interop and `wslpath`. It copies `.wslconfig` and a Terminal fragment, merges the global Terminal keys and copies the VS Code settings, each with a `.bak` and a diff on rerun. It then prints, rather than runs, the elevated and GUI steps: `winget configure`, Developer Mode, the 1Password toggles and `wsl --shutdown`. CI can run the same script against a fake Windows home on Ubuntu. A full Windows-native installer (PowerShell, or `chezmoi.exe` with the "treat Windows as another machine" approach) is the heavier alternative.

## 1. What the repo does today [repo-local]

| Item | Today | Problem |
| :- | :- | :- |
| Windows Terminal | `windows_terminal/settings.json`, not stowed; README says "copy it there by hand" | Drifts both ways. The file holds Terminal-generated action IDs (`User.copy.644BA8F2` …), so Terminal has already rewritten it at least once [inference]. Every UI change has to be copied back by hand. |
| VS Code | `vscode/.config/Code/User/settings.json` stowed into `~/.config/Code/User/` on every machine, WSL included | On WSL, VS Code reads the Windows file, so the stowed link does nothing there. The file was evidently written on Windows: it has Windows-only keys (`python.defaultInterpreterPath` with a `C:\Users\…` path, `dart.flutterSdkPath`, `terminal.integrated.defaultProfile.windows`) and private-network `remote.SSH.remotePlatform` hosts. Under the map's "no identifiers" rule these are machine-local values. |
| `.wslconfig`, `/etc/wsl.conf` | not managed | — |
| winget | `alias winget='winget.exe'` in `zshrc` only | No package list. |
| 1Password agent | `ssh`, `ssh-add`, `op` aliased to the `.exe` in interactive zsh | Covered by #34: aliases don't reach git, scripts or `install.sh`'s `ssh -T` check. |
| WSL detection | `$WSL_DISTRO_NAME` in zsh and tmux; a `Microsoft` or `WSL` match in `/proc/version` in `setup/*.sh` | Fine. Chezmoi uses the same kernel-release check [chezmoi docs: machines/windows]. |

## 2. Mechanics that apply to every item

### 2.1 Finding the Windows profile from WSL

- Don't hardcode `/mnt/c/Users/<name>`. The mount root is configurable (`[automount] root` in `wsl.conf`) and the Windows username isn't the Linux one. Use `wslpath` for translation [ms: wsl-interop "Common mistakes" #4; ms: wsl-config].
- `wslpath "C:\…"` turns a Windows path into a Linux one. `wslpath -w` goes the other way and returns `\\wsl.localhost\<distro>\…` for Linux paths. `wslpath -m` gives forward slashes (`C:/…`) [ms: wsl-interop].
- Read the Windows variables through interop. Two patterns seen in practice:
  - `cmd.exe /c 'echo %USERPROFILE%'`, run from a directory under `/mnt/c`. cmd warns when its working directory is a UNC path (`\\wsl.localhost\…`), so one repo does `cd /mnt/c &&` first. Strip the trailing `\r` [repo: jeremywrnr/dotfiles].
  - `powershell.exe '$env:UserName'` piped through `tr -d '\r\n'` [repo: nickjj/dotfiles; repo: cjshearer/nixos-config]. This is slower because PowerShell starts.
- Interop can be off (`[interop] enabled=false` in `wsl.conf`, or `echo 0 > /proc/sys/fs/binfmt_misc/WSLInterop` per session). Windows tools must be called with `.exe` [ms: filesystems; ms: wsl-config]. The installer should detect a failed lookup and skip the Windows step with a message, as cjshearer's activation script does [repo: cjshearer/nixos-config].
- Windows executables started from WSL "run as the active Windows user" with "the same permission rights as the WSL process" [ms: filesystems]. They aren't elevated unless the terminal was. Anything that needs admin rights raises a UAC prompt on the desktop, or fails in a headless run.

### 2.2 Four ways to get a repo file into `%USERPROFILE%`

| Method | How | Works? | Notes |
| :- | :- | :- | :- |
| **Linux symlink on DrvFs** | `ln -s ~/dotfiles/x /mnt/c/Users/…/x` | **No** for Windows apps | DrvFs creates an NT symlink only if "the link target must be relative, must not cross any mount points or symlinks, and must exist", and the user holds `SE_CREATE_SYMBOLIC_LINK_PRIVILEGE` or Developer Mode is on. "In all other situations, DrvFs still creates WSL symlinks" [ms: wsl-release-notes 17046; WSL2 equivalent in 18970]. A target in the ext4 VHD crosses a mount point, so the result is a WSL reparse point that Windows apps can't resolve [inference]. |
| **Windows symlink into the distro** | `New-Item -ItemType SymbolicLink -Path $env:APPDATA\Code\User\settings.json -Target \\wsl.localhost\<distro>\home\…` (or `cmd.exe /c mklink`) | Partly | Needs Developer Mode, which needs admin and "may be disabled" on an organization-owned device, or an elevated shell [ms: developer-mode; chezmoi docs: machines/windows]. `\\wsl$` resolves only while the distro runs. `\\wsl.localhost` "can auto-start the distribution on Windows 11" [ms: wsl-interop]. Every read goes over 9P [ms: wsl-interop performance table]. Apps that save by replace-and-rename break the link (Terminal, VS Code's `keybindings.json`). Hard links can't cross from NTFS into the VHD at all [inference]. |
| **Copy from WSL** | `cp`/`rsync`/`install` to the profile path found in 2.1 (`$USERPROFILE` isn't set inside WSL unless shared via `WSLENV`) | Yes | Universal in other repos (section 8). One-way: edits made on Windows don't flow back, so rerunning the installer should diff, back up, then overwrite (or merge). The files are plain NTFS files, so Windows apps behave normally. |
| **Windows-side installer** | A PowerShell script or `winget configure` run on Windows (or from WSL via `powershell.exe -File (wslpath -w …)`), or `chezmoi.exe` run natively on Windows against the same repo | Yes | Can create Windows symlinks to a **Windows-side** clone (no 9P), set registry keys and services, and elevate. Costs: a second clone or a UNC source path, a second language (PowerShell) and no Ubuntu CI coverage. The default execution policy on Windows clients is `RemoteSigned`, and "scripts that are identified by a UNC path might not be permitted to run" under it. `-ExecutionPolicy Bypass` on the command line affects that session only [ms: ps-execution-policy]. Chezmoi's maintainers recommend treating the Windows host and each WSL distro as separate machines that apply the same repo [gh: twpayne/chezmoi#3956]. A source directory on `\\wsl.localhost` has crashed `chezmoi.exe diff` [gh: twpayne/chezmoi#4522]. |

## 3. Windows Terminal

Facts:

- `settings.json` location depends on the install: `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json` for the stable release, `…WindowsTerminalPreview_8wekyb3d8bbwe…` for Preview, and `%LOCALAPPDATA%\Microsoft\Windows Terminal\settings.json` when unpackaged (Scoop, Chocolatey) [ms: wt-install]. One repo notes that Terminal creates `settings.json` on first launch, not on install, so its script skips with "open Windows Terminal once, then rerun" [repo: jeremywrnr/dotfiles].
- **Symlinks and hard links are unreliable.**
  - Settings editor erased a symlinked `settings.json` on save: fixed in 2021 [gh: microsoft/terminal#10787].
  - In 2024 (1.19), "Cannot save settings.json from the UI when it is a symbolic link": saving does nothing. Still open [gh: microsoft/terminal#17282].
  - A hard link created while Terminal runs gets replaced by a merged, unlinked file. Still open [gh: microsoft/terminal#14730].
  - Roaming or relocating `settings.json` is an open feature request [gh: microsoft/terminal#2933].
- **Fragments** [ms: wt-fragments]:
  - Per-user location: `%LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\{app-name}\{file-name}.json`. Machine-wide: `C:\ProgramData\Microsoft\Windows Terminal\Fragments\…`. Terminal reads every `.json` in the folder.
  - Contents: a `profiles` list and a `schemes` list. A profile entry with `"updates": "{GUID}"` modifies an existing profile. "You can modify only the default profiles, Command Prompt and PowerShell, as well as dynamic profiles", and WSL profiles are dynamic. New profiles must have a `name`. New schemes must define all 16 colors plus a name.
  - Encoding must be UTF-8. PowerShell's default `>` redirection writes UTF-16LE, which Terminal can't read.
  - Fragments can also carry actions, and since Terminal 1.24 media files next to the JSON. But "Fragments are not allowed to bind keys" [gh: microsoft/terminal#17240, maintainer reply].
  - Global settings (`defaultProfile`, `copyOnSelect`, `initialCols`, `theme`, `newTabMenu`, `keybindings`) aren't part of the fragment format [inference from the documented structure].
- The GUID of a WSL profile is stable. It's derived from the profile name with a fixed namespace (`{2bde4a90-…}` for Terminal-generated profiles), or comes from the fragment WSL itself ships (`"source": "Microsoft.WSL"`). The simplest approach is to copy the GUIDs from the current `settings.json`. They aren't personal identifiers [ms: wt-fragments; repo-local].

Options:

| Option | Repo owns | Survives UI edits | Effort |
| :- | :- | :- | :- |
| A. Copy the whole `settings.json` (today, by hand; nickjj does it with `cp` in his installer) | everything | **No**, the next install overwrites them | lowest |
| B. Windows symlink to the repo file | everything | No: UI save fails or breaks the link (#17282, #10787) | needs Developer Mode |
| C. **Fragment** for profiles and schemes (WSL profile `updates`, color scheme, font, padding, opacity, tab colors) + **merge** a few global keys into `settings.json` (jq/python, back up first, only write when changed) | the parts it lists | Yes: Terminal never writes the fragment, and the merge touches only listed keys | moderate |
| D. Fragment only, globals by hand | profiles and schemes | Yes | low |

jeremywrnr merges a color scheme and the WSL profiles' `colorScheme` into `settings.json` with an inline Python script. It replaces entries in place "so a rerun leaves the order alone" and writes only when something changed [repo: jeremywrnr/dotfiles]. sfabrizio and cjshearer write a fragment so "the user's settings.json is never touched" [repo: sfabrizio/dotfiles; repo: cjshearer/nixos-config].

## 4. VS Code settings

Facts:

- User settings file: Windows `%APPDATA%\Code\User\settings.json`, Linux `$HOME/.config/Code/User/settings.json`. Profiles live under `…/User/profiles/<profile ID>/settings.json` [vscode: configure/settings].
- With Remote-WSL, "VS Code's local user settings are also reused when you have opened a folder in WSL". **Remote settings** (Preferences: Open Remote Settings) "will override any local settings … whenever you open a folder in WSL" [vscode: remote/wsl]. Precedence: user, then remote, then workspace [vscode: configure/settings].
- The remote settings file is `~/.vscode-server/data/Machine/settings.json` inside WSL. Its location isn't configurable, and a server reinstall deletes and recreates `~/.vscode-server` [gh: microsoft/vscode-remote-release#6537]. The official page doesn't name the path. A stow link there would vanish on reinstall until `install.sh` reruns [inference].
- UI-side extensions (themes, snippets) install on Windows. Most others install in WSL [vscode: remote/wsl].
- **Settings Sync** syncs settings, keybindings, snippets, tasks, MCP config, UI state, extensions and profiles via a Microsoft or GitHub account. `machine` and `machine-overridable` scoped settings aren't synced. `settingsSync.ignoredSettings` excludes more. Keybindings sync per platform by default. Extensions are not synced into remote windows [vscode: configure/settings-sync].
- A Windows symlink at `%APPDATA%\Code\User\settings.json` into `\\wsl$\…` was reported to work "like a champ" for `settings.json`. For `keybindings.json`, VS Code wrote a new file next to the link instead. Open bug [gh: microsoft/vscode#187406].

Options:

| Option | Covers | Pros | Cons |
| :- | :- | :- | :- |
| A. Installer **copies** the repo's settings to `%APPDATA%\Code\User\settings.json` under WSL, and stow keeps linking `~/.config/Code` on native Linux | WSL laptop + Arch/Ubuntu | one file in the repo, CI-testable, no account | one-way: UI changes on Windows are lost on the next install unless copied back |
| B. **Settings Sync** owns VS Code entirely; the repo drops the `vscode` package or keeps a seed file | all machines incl. Windows | bidirectional, handles extensions | not in the repo, so CI can't check it; tied to an account; machine-scoped keys need care |
| C. Windows **symlink** into `\\wsl.localhost` | WSL laptop | edits land in the repo | Developer Mode/admin, 9P reads, breaks for `keybindings.json`, fails if the distro can't start |
| D. Stow `~/.vscode-server/data/Machine/settings.json` for WSL-only overrides | remote-scope keys | Linux-side, stow-native | doesn't carry UI settings (theme, font); wiped on server reinstall |

Whichever option wins, the current file has to be split first: shared keys go in the repo, and Windows paths, SDK paths and private hosts go in a machine-local layer (map ticket #38). VS Code has no include mechanism for `settings.json`, so with A the installer would have to merge, or the machine-local keys move to remote or workspace settings [inference].

## 5. `.wslconfig` (and `/etc/wsl.conf`)

Facts [ms: wsl-config]:

- `.wslconfig` lives in `%UserProfile%`, is global to all WSL 2 distros, and doesn't exist by default. "If the file is missing or malformed … WSL will continue to launch as normal without the configuration settings applied."
- Changes apply only after the VM stops: wait about 8 seconds after closing every shell, or run `wsl --shutdown` (which stops all distros).
- Microsoft recommends editing through the **WSL Settings** app, which writes the same file. That makes it another writer next to the repo [inference].
- Path values must be Windows paths with escaped backslashes. Sizes take units (`8GB`). Several keys are Windows 11 only (`networkingMode`, `dnsTunneling`, `autoProxy`, `firewall`, the `[experimental]` ones).
- `/etc/wsl.conf` is per distro, lives inside Linux, and holds `[boot] systemd`, `[automount]`, `[interop] enabled/appendWindowsPath` and `[user] default`. A Linux-side installer can manage it normally (needs sudo). nickjj symlinks it with `sudo ln -fns` [repo: nickjj/dotfiles].

Options:

- **Copy from WSL** (cjshearer generates the file and `rsync`s it into the Windows home on every NixOS activation [repo: cjshearer/nixos-config]). Print "run `wsl.exe --shutdown` to apply" when the content changed [inference].
- **Template plus machine-local values:** commit only the portable keys (`networkingMode=mirrored`, `autoMemoryReclaim`, `sparseVhd`) and leave `memory`, `processors` and `swap` to the machine. nickjj warns readers to "pay very close attention" to his `.wslconfig` because its values must be changed per machine [repo: nickjj/dotfiles].
- **Not a symlink into the distro:** WSL has to read the file before the VM that holds the target exists. The likely result is that the link fails to resolve and WSL "continue[s] to launch as normal without the configuration settings applied" [inference; quoted behaviour from ms: wsl-config].
- The existing `export DISPLAY=:0` in `setup/*.sh` only affects the installer process. WSLg sets `DISPLAY` itself (`guiApplications=true` by default) [ms: wsl-config; inference].

## 6. winget packages

Facts:

- `winget export -o <file> [--source winget] [--include-versions]` writes a JSON list (`Sources` → `Packages` → `PackageIdentifier`, optional `Version`). Installed apps that can't be matched to a source produce a warning and are skipped. The docs suggest editing the file to remove what you don't want [ms: winget-export].
- `winget import -i <file> [--ignore-unavailable] [--ignore-versions] [--no-upgrade] --accept-package-agreements --accept-source-agreements` installs serially and reports already-installed packages [ms: winget-import].
- **WinGet Configuration** (`winget configure -f <file>`, aliases `configuration`/`dsc`, WinGet ≥ 1.6.2631) [ms: winget-configure; winget-config; winget-config-create]:
  - Declarative YAML with `assertions` (OS version, …) and `resources`, for example `Microsoft.WinGet.DSC/WinGetPackage` with `id` and `source`, or `Microsoft.Windows.Settings/WindowsSettings` with `DeveloperMode: true`. Header `# yaml-language-server: $schema=https://aka.ms/configuration-dsc-schema/0.2`, root `properties.configurationVersion`.
  - Naming convention: `./.config/configuration.winget` for git repos.
  - `securityContext: elevated` asks for one UAC approval at the start.
  - `winget configure test` reports whether the machine matches. `validate` checks the file. `export --all` or `--package-id` writes resources for installed packages.
  - The most common failure is a DSC resource that needs admin rights. Organizations can block the feature via the `EnableWindowsPackageManagerConfiguration` Group Policy.
  - Modules are fetched from the PowerShell Gallery, so "review the contents … before running".
- From WSL, `winget.exe` runs through interop like any `.exe` (the repo already aliases it). Arguments are passed through unmodified, so file paths must be Windows paths [ms: filesystems]. `wslpath -w` gives a `\\wsl.localhost\…` path for a file in the repo. Whether `winget` accepts a UNC import or configuration file wasn't tested. Copying the file to `%TEMP%` first avoids the question [unverified].

Options:

| Option | Pros | Cons |
| :- | :- | :- |
| A. Hand-curated `windows/winget.json` + `winget.exe import --no-upgrade …` from the WSL installer | simplest, readable, runs from WSL | flat list only; no Developer Mode or services |
| B. `.config/configuration.winget` (WinGet DSC) | idempotent desired state; can also enable Developer Mode (needed for symlinks) and other Windows settings; `test` gives drift detection | YAML + DSC modules from the Gallery; elevation; may be blocked on a managed work laptop |
| C. Documented manual step (`winget import`/`configure` printed by the installer) | no surprise UAC prompts in a script | not automated |

Public-repo hygiene: package IDs are generic, but a list exported from the work laptop can reveal employer-specific tools. Curate the list by hand instead of committing raw `winget export` output, and keep work-only packages machine-local [inference; map Notes].

## 7. 1Password SSH agent: the Windows side

The Linux-side wiring (`core.sshCommand ssh.exe`, `gpg.ssh.program` → `op-ssh-sign-wsl.exe`, or a `wsl2-ssh-agent`/`npiperelay` relay) is analysed in the research for [#34](https://github.com/richardoberkofler/dotfiles/issues/34). What lives on Windows:

- **Agent on:** 1Password > Settings > Developer > "Use the SSH Agent" (GUI only) [1p: ssh/get-started].
- **Windows OpenSSH agent off:** set the **OpenSSH Authentication Agent** service to Disabled and stop it, so 1Password can listen on `\\.\pipe\openssh-ssh-agent`. This needs admin. It's scriptable (for example `Set-Service ssh-agent -StartupType Disabled` in an elevated PowerShell, or a DSC resource in a WinGet configuration) [1p: ssh/get-started; scripted form unverified].
- **The agent serves only Microsoft OpenSSH clients**, so Git for Windows should use `C:/Windows/System32/OpenSSH/ssh.exe` [1p: ssh/get-started]. From WSL the integration "forwards the SSH request to `ssh.exe`". "SSH configuration changes belong in the Windows file `%USERPROFILE%/.ssh/config`, not the WSL copy" [1p: ssh/integrations/wsl]. On the `ssh.exe` route, then, any SSH host config the repo manages has to be copied to the Windows side, like the other files. On the relay route the Linux `~/.ssh/config` applies [inference].
- **`agent.toml`** (`%LOCALAPPDATA%/1Password/config/ssh/agent.toml`) chooses which keys the agent offers. It's optional, stored unencrypted, and holds item, vault and account names [1p: ssh/agent/config]. Keep it out of the public repo or machine-local.
- **Signer path:** the documented path contains the Windows username (`/mnt/c/Users/<Username>/AppData/Local/Microsoft/WindowsApps/op-ssh-sign-wsl.exe` for 1Password 8.11.18 and later) [1p: ssh/integrations/wsl]. `WindowsApps` is normally on the Windows `PATH`, and WSL appends that to `$PATH` by default (`appendWindowsPath=true`) [ms: wsl-config]. A bare `gpg.ssh.program = op-ssh-sign-wsl.exe` might therefore work without an identifier in the repo, just as 1Password's own `core.sshCommand ssh.exe` relies on `PATH` [unverified].
- Approval is per WSL session or tab [1p: ssh/integrations/wsl].

So the repo can automate only the service change and optional SSH config. The rest are documented manual steps, or `op`/GUI.

## 8. What other repos do

| Repo | Terminal | `.wslconfig` | VS Code | Mechanism |
| :- | :- | :- | :- | :- |
| nickjj/dotfiles ("DotFriedRice") | keeps a mirror tree `mnt/c/Users/<name>/AppData/…/LocalState/settings.json`, installer `cp`s it into `/mnt/c/Users/%WindowsUser/…`, ignoring failure. Theme switching `sed`s `colorScheme` in the live file | in the mirror tree, **copied by hand** after editing machine values | — | Windows user from `powershell.exe '$env:UserName'`; `/etc/wsl.conf` symlinked with sudo [repo: nickjj/dotfiles] |
| jeremywrnr/dotfiles | Python **merge** of a scheme and WSL profile `colorScheme` into the live `settings.json`, `.bak` once, write only on change, skip if Terminal never launched | — | — | `%LOCALAPPDATA%` via `cmd.exe` from `/mnt/c`, then `wslpath -u` [repo: jeremywrnr/dotfiles] |
| cjshearer/nixos-config (NixOS-WSL) | **fragment** `Fragments/WarmBurnout/warm-burnout.json` | generated, `rsync --copy-links --checksum` into the Windows home | — | `windows.files` option + activation script; skips if the Windows user can't be resolved [repo: cjshearer/nixos-config] |
| sfabrizio/dotfiles (Git Bash on Windows) | **fragment**, created once, `settings.json` never touched; installs Terminal with `winget install --id Microsoft.WindowsTerminal -e --source winget --accept-* --disable-interactivity --silent` | — | — | runs natively on Windows [repo: sfabrizio/dotfiles] |
| Many smaller repos (first 20 hits of a GitHub code search for the `LocalState` path in files named `install.sh`) | mostly `cp` or `install` of the whole `settings.json` to `/mnt/c/Users/<name>/…`, often with the username hardcoded | — | — | GitHub code search, 2026-12-02 |
| chezmoi (tool) | — | — | — | Maintainers: treat Windows and each WSL distro as separate machines and apply the same repo on each [gh: twpayne/chezmoi#3956]. WSL detection via `.chezmoi.kernel.osrelease` containing `microsoft`. Symlink mode on Windows needs Developer Mode or `SeCreateSymbolicLinkPrivilege` [chezmoi docs: machines/windows]. |

Nobody in the sample symlinks Terminal settings from WSL. Copy and merge dominate, and fragments are the newer pattern.

## 9. CI and migration

- **CI on Ubuntu** can cover nearly all of it if the Windows step takes its target root from a variable, for example `WIN_HOME`, defaulting to the interop lookup. CI sets `WIN_HOME=$(mktemp -d)` and runs the step. It then checks that the fragment, `.wslconfig` and VS Code file landed, that a rerun is a no-op (idempotent merge) and that a pre-existing `settings.json` got its `.bak` [inference].
- Lint: `jq empty` on the fragment and winget JSON. Keep fragments as strict JSON: Terminal's `settings.json` tolerates comments, but whether fragments do wasn't checked [unverified]. Add shellcheck for the new script. Optionally validate the Terminal JSON against `https://aka.ms/terminal-profiles-schema`.
- A `windows-latest` job could run `winget configure validate` on a configuration file. Whether winget is available on GitHub-hosted Windows images wasn't checked [unverified].
- **Migration for the existing WSL laptop:** rerunning `install.sh` backs up the live Terminal `settings.json`, `.wslconfig` and the VS Code settings to `.bak`, then writes or merges. The stale hand-copied keys in the live Terminal file stay, and only the listed keys change. One-off manual steps the installer prints: `wsl.exe --shutdown` after a `.wslconfig` change, the 1Password toggle and the OpenSSH service, and optionally `winget configure`.

## 10. Pitfalls checklist

- `ln -s` from WSL into `/mnt/c` creates a link only WSL understands (section 2.2).
- `\\wsl$` paths fail when the distro is stopped. `\\wsl.localhost` auto-starts it on Windows 11 [ms: wsl-interop].
- Writing Terminal JSON from PowerShell with `>` produces UTF-16LE, which Terminal can't read [ms: wt-fragments].
- CRLF and `\r`: output from `cmd.exe`/`powershell.exe` ends in `\r`, so strip it before using it as a path [repo: nickjj/dotfiles; repo: jeremywrnr/dotfiles].
- `cmd.exe` launched with a UNC working directory (any directory inside the distro) prints a warning. Run it from `/mnt/c` [repo: jeremywrnr/dotfiles].
- `.wslconfig` changes need a full VM stop. `wsl --shutdown` kills every distro, including the one running the installer [ms: wsl-config].
- Hardware-dependent `.wslconfig` values (`memory`, `processors`, `swap`) must not be shared verbatim between machines [repo: nickjj/dotfiles].
- Developer Mode, the WinGet Configuration feature and service changes can be blocked on an organization-owned laptop [ms: developer-mode; winget-config]. Design the Windows step so that each part can fail on its own without aborting `install.sh`.
- PowerShell scripts on a UNC path can be refused under `RemoteSigned` [ms: ps-execution-policy].
- Identifiers: Windows usernames in paths (`C:\Users\<name>`, the 1Password signer path), private hosts in VS Code's `remote.SSH.*` keys, vault names in `agent.toml`, work-only winget packages. All machine-local per the map's Notes.
- Performance: every Windows-side read of a file in the distro goes over 9P [ms: wsl-interop]. That's fine for a one-off copy, but not for a settings file a Windows app reads constantly through a symlink.

## Not verified

- Whether a Windows symlink at `%UserProfile%\.wslconfig` pointing into `\\wsl.localhost` is ignored or causes errors (inferred to fail).
- Whether Windows Terminal fragments accept comments, and whether `profiles.defaults` in a fragment is honoured (cjshearer's fragment sets it; the docs only describe a `profiles` list and `schemes`).
- Whether `winget import`/`winget configure` accept a `\\wsl.localhost\…` file path.
- Whether a bare `gpg.ssh.program = op-ssh-sign-wsl.exe` resolves via the appended Windows `PATH`.
- `Set-Service ssh-agent -StartupType Disabled` as the scripted form of 1Password's manual service step.
- winget availability on GitHub-hosted Windows runners.
- The current Windows Terminal version's behaviour with a symlinked `settings.json` (latest report: 1.19, 2024).
