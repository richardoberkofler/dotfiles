# tmux project/session switching and Claude Code notifications

Research for the ticket "How do others switch tmux projects and sessions, and get notified by Claude Code?" (map: "Improve the dotfiles across every daily workflow"). Checked 2026-12-02 against project READMEs and source, the tmux man page at each release tag, the Claude Code docs, and the Windows Terminal docs and release notes.

## Short answer

- **Switching:** most maintained setups use a picker over three sources: live tmux sessions, zoxide's frecent directories, and a few configured projects. The picker opens in a tmux popup and runs `switch-client`, or `new-session` first. **sesh** is the most active and complete tool for this. It's a single Go binary that reads zoxide, so it fits this repo's `zoxide init zsh --cmd cd` and installs without sudo. **tmux-sessionx** is the TPM-plugin version of the same idea. ThePrimeagen's **tmux-sessionizer** is a ~150-line script for people who want no dependencies beyond fzf. **t-smart-tmux-session-manager** is unmaintained, and its author points to sesh instead.
- **Notifications:** the BEL character is the one signal that works the same way on Arch, Ubuntu, WSL, over SSH, and through nested tmux. Claude Code can send it (`preferredNotifChannel: "terminal_bell"`, or a hook returning `terminalSequence`). tmux flags the window, and catppuccin already colours bell windows yellow. tmux then passes the bell on to the outer terminal, which can flash the taskbar or show a toast. Richer desktop toasts are an optional extra per machine: `notify-send` on Linux desktops, and on WSL either OSC 777 to Windows Terminal (Preview 1.26+, opt-in) or a Windows-side helper. All of these need a Notification hook, and hooks run outside the Claude Code sandbox.

## What the repo has today

- `tmux/.config/tmux/tmux.conf`:
  - TPM plugins: tmux-sensible, tmux-yank, tmux-resurrect + continuum (restore on, boot on), catppuccin v2.1.3 (basic window style), tmux-fzf-url.
  - `detach-on-destroy off`, `focus-events on`, `mouse on`.
  - No session picker. `prefix S` prompts for a new session name and `prefix X` kills a session.
  - `prefix L` is rebound to `resize-pane -R`. This hides tmux's default `L` = `switch-client -l` (last session).
  - The built-in `prefix s` (`choose-tree -Zs`) is still the only switcher.
  - No `allow-passthrough`, and no bell or monitor settings, so the tmux defaults apply.
- `zshrc/.zshrc`: zoxide is initialised as `cd` (skipped inside Claude Code). fzf-tab uses `ftb-tmux-popup`, so tmux popups are already in daily use.
- `claude/.claude/settings.json`: no `hooks`, no `preferredNotifChannel` (so the default `"auto"` applies, which does nothing in Windows Terminal, Ptyxis or most Linux terminals). The sandbox is on.
- `setup/*.sh`: tmux, fzf and zoxide come from distro packages. Arch ships tmux 3.8 / fzf 0.75. Ubuntu 24.04 (the WSL laptop) ships tmux 3.4 / fzf 0.44.1, and Ubuntu 26.04 ships tmux 3.6a / fzf 0.67 ([Arch packages](https://archlinux.org/packages/extra/x86_64/tmux/), [Launchpad tmux](https://launchpad.net/ubuntu/+source/tmux), [Launchpad fzf](https://launchpad.net/ubuntu/+source/fzf)).

## Part 1: switching projects and sessions

### Options compared

| | sesh | tmux-sessionx | tmux-sessionizer (ThePrimeagen) | t-smart-tmux-session-manager | built-in `choose-tree` |
|---|---|---|---|---|---|
| What it is | Go CLI: `sesh list` / `sesh connect` / `sesh picker` | TPM plugin: fzf popup with a live pane preview | Bash script + fzf over `find` results | TPM plugin (bash), predecessor of sesh | tmux's own tree picker (`prefix s` / `w`) |
| Sources listed | tmux sessions, `sesh.toml` sessions, zoxide, tmuxinator | tmux sessions; zoxide (`@sessionx-zoxide-mode`), custom paths, tmuxinator, fzf-marks | `TS_SEARCH_PATHS` dirs (depth `TS_MAX_DEPTH`) + running sessions | tmux sessions, zoxide, `find` | tmux sessions/windows/panes only |
| Picker | built-in TUI, or fzf / fzf-tmux / gum / television | fzf-tmux (or `fzf --tmux` with fzf >= 0.53) | fzf | fzf-tmux | built-in |
| Per-project setup | `startup_command`, `[[window]]` / `[[pane]]` with `layout`, wildcards, `[default_session]`; tmuxinator/tmuxp | via tmuxinator only | hydrate: sources `<project>/.tmux-sessionizer` or `~/.tmux-sessionizer`; `TS_SESSION_COMMANDS` windows | `.t` script per project | none |
| Extras | `sesh last`, `sesh connect --root` (git root), `sesh clone`, `sesh mkdir`, `sesh window`, worktree roots, `--json` | rename/kill in picker, window mode, tree mode | `-s N` long-running command windows | `t -r` clone | preview, kill, rename, shows `!`/`#` alert flags |
| Deps | tmux; zoxide ("set up zoxide first"); picker optional | tpm, fzf + fzf-tmux, bat (README), zoxide optional | bash, fzf, find, tmux | tmux >= 3.2, tpm, zoxide, fzf >= 0.35 | none |
| Install, no sudo | release tarball `sesh_Linux_x86_64.tar.gz` -> `~/.local/bin`; or `go install github.com/joshmedeski/sesh/v2@latest` | TPM clone into `~/.tmux/plugins` | copy script to `~/.local/bin` | TPM | built in |
| Install, packaged | AUR `sesh-bin` (2.34.0, not in Arch's official repos); `.deb`/`.rpm` on releases | none (Nixpkgs only) | none | none | n/a |
| Maintenance | very active: v2.34.0 on 2026-10-25, last push 2026-12-01, ~2.9k stars, MIT | active: last push 2026-10-21, ~1.4k stars, GPL-3.0, **no tags/releases** | last push 2025-06-19, no licence file | **unmaintained**: README says "I'm no longer maintaining this project" and points to sesh; last push 2024-01 | ships with tmux |
| Fit with this repo | good: reads the same zoxide db that `cd` fills; tmux binding is one `display-popup`/`run-shell` line; one pinned binary like ccusage | good: TPM like the other plugins, but it can only follow the default branch (no tags), unlike the pinned plugins | works but ignores zoxide; search paths must be listed | don't adopt | baseline, already there |

Sources: [sesh README](https://github.com/joshmedeski/sesh/blob/main/README.md) and [releases](https://github.com/joshmedeski/sesh/releases); [AUR sesh-bin](https://aur.archlinux.org/packages/sesh-bin); [tmux-sessionx README](https://github.com/omerxx/tmux-sessionx), [sessionx.tmux](https://github.com/omerxx/tmux-sessionx/blob/main/sessionx.tmux), [scripts/sessionx.sh](https://github.com/omerxx/tmux-sessionx/blob/main/scripts/sessionx.sh); [tmux-sessionizer README](https://github.com/ThePrimeagen/tmux-sessionizer) and [script](https://github.com/ThePrimeagen/tmux-sessionizer/blob/master/tmux-sessionizer); [t-smart README](https://github.com/joshmedeski/t-smart-tmux-session-manager). Repo metadata (stars, pushes, archive state) came from the GitHub API on 2026-12-02.

### Notes per option

**sesh**
- Example bindings from the README:
  - `bind-key "K" display-popup -h 90% -w 50% -E "sesh picker -i"` (built-in picker, no fzf needed)
  - an fzf-tmux variant with `ctrl-t`/`ctrl-x`/`ctrl-g` reloads between tmux, zoxide and config sources
  - `bind -N "last-session (via sesh)" L run-shell "sesh last"`
- `sesh last` is meant for `detach-on-destroy off`, which this repo already sets. `prefix L` would need to move off `resize-pane -R` (or use another key).
- Default sort order is tmux, config, tmuxinator, then zoxide.
- Config lives in `$XDG_CONFIG_HOME/sesh/sesh.toml`, which suits a stow package `sesh/.config/sesh/sesh.toml`.
- sesh also ships an "agent skill" that teaches coding agents to open sessions and windows through sesh rather than raw `tmux new-session`. That's optional, but relevant when Claude Code starts work in new tmux windows.

**tmux-sessionx**
- Default key is `prefix O`.
- Options that matter here: `@sessionx-zoxide-mode on`, `@sessionx-custom-paths`, `@sessionx-window-mode`, `@sessionx-tree-mode`.
- With fzf < 0.53 (Ubuntu 24.04) it falls back to `fzf-tmux -p`. The `fzf-tmux` script ships in the Debian/Ubuntu `fzf` package ([Debian filelist](https://packages.debian.org/trixie/amd64/fzf/filelist)).
- Its non-legacy mode uses `transform-preview-label`, which needs fzf >= 0.37 ([fzf CHANGELOG](https://github.com/junegunn/fzf/blob/master/CHANGELOG.md)). Ubuntu 24.04's 0.44 is fine.
- No tags, so it can't be pinned the way `tmux.conf` pins the other plugins.

**tmux-sessionizer**
- Config is `~/.config/tmux-sessionizer/tmux-sessionizer.conf`, with `TS_SEARCH_PATHS`, `TS_EXTRA_SEARCH_PATHS` and `TS_MAX_DEPTH`. A path can set its own depth, like `~/ghq:3`.
- Session name is `basename | tr . _`.
- It uses `find`, not zoxide. Many dotfile repos fork it and swap in `zoxide query -l` or `fd`; these "sessionizer variants" are each just a script in the user's repo.

### Per-project layouts

There are three styles:
1. Declarative inside the switcher: sesh `[[session]]` with `startup_command`, plus `[[window]]` / `[[pane]]` with `layout = "main-vertical"`.
2. A per-repo script sourced on creation: sessionizer's `.tmux-sessionizer`, t-smart's `.t`.
3. A separate layout tool: tmuxinator (Ruby) or tmuxp (Python). sesh and sessionx can both launch these.

For this repo, style 1 keeps everything in one stowed file. Note that tmux-resurrect restores sessions with their panes and saved processes, so a startup command only matters the first time a session is created. That's an inference from how the two work, not something either README states.

### Platform notes (switching)

- **Arch:** everything works. sesh via AUR `sesh-bin` (yay is already installed by `setup/arch.sh`) or the tarball.
- **Ubuntu / WSL (24.04):**
  - sesh via the release `.deb` (needs sudo) or the tarball into `~/.local/bin`.
  - tmux 3.4 has `display-popup` (added in 3.2).
  - fzf 0.44 means no `fzf --tmux`, so use `fzf-tmux -p` or sesh's own picker.
- **SSH hosts without sudo:**
  - sesh is one static binary (tarball) and zoxide has a no-sudo installer, so both can live in `~/.local/bin`.
  - tmux-sessionx needs fzf, fzf-tmux and tmux >= 3.2 on the host.
  - The sessionizer script needs only bash, fzf and find.
  - If the host's tmux is older than 3.2 there are no popups. Fall back to `choose-tree` or run the picker in a plain window.

## Part 2: getting notified when a Claude Code session needs you

### What Claude Code provides

- **Notification events.** Claude Code fires a `Notification` hook. Matchers include `permission_prompt` (a prompt has waited about 6 s with no typing), `idle_prompt` (about 60 s after Claude finished, with no typing since), `elicitation_dialog`, and `agent_needs_input` / `agent_completed` (only while `claude agents` is open).
  - The input has `message`, optional `title`, `notification_type`, `session_id` and `cwd`.
  - Hooks fire even with `preferredNotifChannel: "notifications_disabled"`.
  - For an immediate signal use `PermissionRequest` (permission asked) or `Stop` (turn finished, every time).
  - Sources: [hooks reference: Notification](https://code.claude.com/docs/en/hooks#notification), [hooks guide](https://code.claude.com/docs/en/hooks-guide#get-notified-when-claude-needs-input).
- **Built-in channel `preferredNotifChannel`.** Values: `auto` (default), `terminal_bell`, `iterm2`, `iterm2_with_bell`, `kitty`, `ghostty`, `notifications_disabled`. `auto` only sends desktop notifications in iTerm2, Ghostty and Kitty, and "does nothing elsewhere". That covers Windows Terminal, Ptyxis and plain tmux. `terminal_bell` "rings the bell character in any terminal" ([settings reference](https://code.claude.com/docs/en/settings-reference#preferrednotifchannel), [terminal config](https://code.claude.com/docs/en/terminal-config#get-a-terminal-bell-or-notification)).
- **`terminalSequence` hook output.** Hooks have no controlling tty, so writing to `/dev/tty` fails. A hook can print `{"terminalSequence": "..."}` and Claude Code emits it.
  - Allowed: OSC 0/1/2 (titles), OSC 9 (iTerm2, ConEmu, Windows Terminal, WezTerm), OSC 99 (Kitty), OSC 777 (urxvt, Ghostty, Warp), and bare BEL. Anything else is ignored.
  - It works only in interactive sessions, and only from non-async hooks.
  - Inside tmux it needs tmux >= 3.3 with `allow-passthrough on` (visible panes only), or `all` on tmux >= 3.4 to include panes you aren't looking at.
  - Source: [hooks reference: Emit terminal notifications](https://code.claude.com/docs/en/hooks#emit-terminal-notifications).
- **Hooks run outside the sandbox.** "The sandbox covers shell commands only. Claude's file tools, MCP servers, and hooks run outside it" ([sandboxing](https://code.claude.com/docs/en/sandboxing)). So a hook can call `tmux`, `notify-send` or `powershell.exe` even though the repo's sandbox denies `/run/user/1000`, the D-Bus socket and `/mnt`.
- **Terminal title and status.**
  - Claude Code sets the terminal title from the conversation. In terminals that don't implement the OSC 7501 status protocol, it puts a status glyph in front of the title. Inside tmux, Claude Code asks tmux about the protocol rather than the outer terminal ([terminal config: session status](https://code.claude.com/docs/en/terminal-config#see-session-status-in-your-terminal)).
  - tmux's `allow-set-title` (default on) stores the title as `pane_title` (`#T`). catppuccin's default window text is `" #T"`, so the window list already shows Claude's title.
  - The glyph set itself isn't documented, so status-bar logic that matches on specific glyphs would be fragile.
- **Agent view (`claude agents`).** A Claude-native alternative to juggling many tmux panes. One screen lists background sessions grouped as Needs input / Working / Completed. While it's open, it notifies through `preferredNotifChannel` and fires `agent_needs_input` / `agent_completed`. It's a research preview ([agent view](https://code.claude.com/docs/en/agent-view)).

### What tmux provides

From the man page and `options-table.c` at the release tags:

- `monitor-bell` defaults to **on**, `bell-action` to **any**, and `visual-bell` to **off**. So a BEL in any window of an attached session marks that window with `!` / `window_bell_flag`. It is also passed on to the outer terminal, whichever window you're looking at.
  - `prefix M-n` / `M-p` jump to the next or previous window with an alert.
  - `choose-tree` shows the flags.
  - catppuccin v2.1.3 sets `window-status-bell-style "bg=#{@thm_yellow},fg=#{@thm_crust}"`, so bell windows are already highlighted. `@catppuccin_window_flags "icon"` adds a bell icon.
- `monitor-activity` (default off) is useless for Claude: its output is constant while it works. `monitor-silence N` can flag a window that has gone quiet, but that's a crude "probably done" signal.
- `session_bell_flag` (any window in the session has a bell) exists from **tmux 3.6**. It allows a "which session needs me" marker in a session list or status line.
- `alert-bell` hook (all versions) and `pane-bell` hook (new in **3.8**) can run a command when a bell arrives, such as `display-message` or a desktop notifier.
- `allow-passthrough`: added in 3.3; the `all` value arrived in 3.4.
- Sources: [tmux.1 at 3.4](https://github.com/tmux/tmux/blob/3.4/tmux.1), [3.6](https://github.com/tmux/tmux/blob/3.6/tmux.1), [3.8](https://github.com/tmux/tmux/blob/3.8/tmux.1), [options-table.c at 3.6](https://github.com/tmux/tmux/blob/3.6/options-table.c), [catppuccin_tmux.conf v2.1.3](https://github.com/catppuccin/tmux/blob/v2.1.3/catppuccin_tmux.conf).

### Notification patterns, from simplest to richest

1. **Bell only.** Set `"preferredNotifChannel": "terminal_bell"`, or add a `Stop`/`Notification` hook that returns `{"terminalSequence":"\u0007"}` if you want it immediately at every turn end.
   - No tmux changes are needed: defaults plus catppuccin already flag the window.
   - The outer terminal decides what a bell does.
   - Works on every machine and over SSH, because BEL is plain output and survives ssh and nested tmux.
2. **Bell + tmux marker per session.**
   - A `Notification` hook runs `tmux set -p -t "$TMUX_PANE" @claude_waiting 1`, and `UserPromptSubmit` (or `Stop`) clears it.
   - The window format or a sesh/choose-tree format shows the marker.
   - On tmux >= 3.6, `#{session_bell_flag}` in a session list does much the same with no hook.
   - This relies on the hook inheriting `TMUX`/`TMUX_PANE` from the pane's environment. Hooks are child processes of Claude Code, but the docs don't state this, so verify it during implementation.
3. **Desktop toast from a hook (per machine).**
   - **Linux desktop (Arch, Ubuntu):** `notify-send 'Claude Code' "$message"`. Needs libnotify (`libnotify-bin` on Ubuntu, `libnotify` on Arch) and a running notification daemon. Claude's docs warn that "headless servers, SSH sessions, and most containers don't have" one.
   - **Terminal-native toast via `terminalSequence`:**
     - OSC 777 for Ghostty/Warp/urxvt, OSC 9 for WezTerm/iTerm2/Windows Terminal, OSC 99 for Kitty.
     - Inside tmux it needs `set -g allow-passthrough all` (tmux >= 3.4) to reach you from a pane you aren't viewing. That option also lets every program in every pane bypass tmux, which is a broader change than "notifications".
     - Nested tmux (local + remote) needs passthrough on both, so it's fragile.
   - **WSL:** see below.
4. **tmux-side forwarding.** `set-hook -g alert-bell 'run-shell "notify-send ..."'` (or `pane-bell` on 3.8) turns any bell, from Claude or anything else, into a desktop toast on the machine running the tmux client. It needs no Claude hook, and also catches bells that arrive from remote sessions over SSH.

### Platform notes (notifications)

- **Arch (desktop):** patterns 1–4 all work. Whether OSC 9/777/99 does anything depends on the terminal emulator, which isn't configured in this repo.
- **Ubuntu desktop:** the same. Ptyxis is the default terminal (`setup/ubuntu.sh` configures its font). I found no primary source on whether Ptyxis shows OSC 777/9 notifications (unverified), so `notify-send` from a hook is the safe choice.
- **WSL (Windows Terminal):**
  - Without changes, a bell reaching Windows Terminal follows the profile's `bellStyle`: `all`, `audible` (default), `window`, `taskbar` or `none`. With `all`, an unfocused window "only the taskbar icon will flash" ([WT advanced profile settings](https://learn.microsoft.com/en-us/windows/terminal/customize-settings/profile-advanced)). So pattern 1 plus `"bellStyle": ["window", "taskbar"]` or `"all"` in `windows_terminal/settings.json` already gives a visible signal on stable WT. The repo's WT settings don't set `bellStyle` today.
  - **Windows Terminal Preview 1.26** (2026-10-02) adds, both off by default: OSC 777 desktop notifications via `$profile.compatibility.allowOSC777`, and a `bellStyle` value `notification` that shows a toast on bell. Stable is 1.25.3131 (2026-11-11) ([v1.26.2734.0 release notes](https://github.com/microsoft/terminal/releases/tag/v1.26.2734.0)). Once 1.26 is stable, `bellStyle: "notification"` + pattern 1 gives real Windows toasts with nothing installed in WSL.
  - **Hook calling Windows directly:**
    - Claude's docs show a `powershell.exe` MessageBox example and note that under WSL `powershell.exe` must be on `PATH` via interop ([hooks guide](https://code.claude.com/docs/en/hooks-guide#get-notified-when-claude-needs-input)). A dialog box is intrusive; a toast is nicer.
    - [wsl-notify-send](https://github.com/stuartleeks/wsl-notify-send) is a Windows exe that stands in for `notify-send` (MIT, last push 2024-07).
    - [BurntToast](https://github.com/Windos/BurntToast) (the PowerShell toast module) was **archived on 2026-09-25** ("no longer maintained"), so don't build on it.
  - WSL with tmux 3.4 supports `allow-passthrough all` for the OSC 777 route.
- **SSH hosts (no sudo):**
  - The remote has no notification daemon and can't reach your desktop, so `notify-send` and OSC routes that need a host-side helper are out.
  - BEL works end to end. Claude on the remote rings the bell, remote tmux (if any) flags and forwards it, and the local tmux/terminal shows it. With pattern 4 on the local machine, it becomes a local toast.
  - Old tmux on the host (< 3.3) has no `allow-passthrough` at all, which is another reason to rely on BEL.
  - The Claude docs mention that Ghostty/Kitty/iTerm2 desktop notifications work over SSH *outside* tmux with `auto`, which doesn't apply to this setup.

## Implications for a hand-off (not decided here)

- A switcher choice:
  - sesh (binary pinned like ccusage, `sesh.toml` stowed, popup binding, `sesh last`), or
  - tmux-sessionx (TPM, unpinnable), or
  - a small in-repo sessionizer script over `zoxide query -l`.
  - Any of them needs to resolve the `prefix L` clash, and say how CI proves the binding loads (e.g. `tmux -f tmux.conf start-server \; list-keys`).
- A notification baseline that works on every machine:
  - `preferredNotifChannel: "terminal_bell"` (or a `Stop`/`Notification` hook returning BEL)
  - catppuccin `@catppuccin_window_flags "icon"`
  - optionally `session_bell_flag` in the picker on tmux >= 3.6
  - `bellStyle` in the Windows Terminal settings
  - Per-machine extras (notify-send hook, `alert-bell` forwarding, WT 1.26 `notification`) depend on the machine-local config decision.
- Editing `claude/.claude/settings.json` (hooks, `preferredNotifChannel`) is the human's call: the file is write-protected for agents in this setup.
