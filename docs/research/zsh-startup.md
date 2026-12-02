# zsh startup: how long it takes and what dominates it

Measured on 2026-12-02 for [Measure zsh startup time and what dominates it](https://github.com/richardoberkofler/dotfiles/issues/36). The machine runs native Ubuntu 26.04 on an Intel Core Ultra 7 255U laptop, **on battery**. Arch and WSL were not measured.

## How to rerun and compare

```sh
git show origin/research/zsh-startup:docs/research/zsh-startup/measure.zsh > .scratch/measure.zsh
# outside Claude Code's sandbox, from the dotfiles clone (in Claude Code: prefix with "! "):
zsh .scratch/measure.zsh            # -n N runs per row (default 20), --no-zsh-bench to skip zsh-bench
```

The script writes `.scratch/zsh-startup/results.md`. It changes no config; the only file under `~` it writes is `~/.zcompdump`, which every shell start rewrites anyway. It takes about 10 minutes while startup is slow. What it measures, outside and inside tmux:

- **`zsh -i -c exit`:** timed with `$EPOCHREALTIME` around each process, medians over 20 runs after warm-up.
- **Per section:** an instrumented copy of the zshrc logs a timestamp at every `# --- Section ---` header. After the zshrc it runs what zsh does before the first prompt: the `precmd` hooks, then expanding `PS1` and `RPS1`.
- **[zsh-bench](https://github.com/romkatv/zsh-bench) at `28b1b1b`:** drives a real login shell in a pty inside a temporary git repo of 1000 files, and reports first prompt, first command, per-command and per-keystroke lag.
- **"Inside tmux":** a separate tmux server on a private socket with a one-line config (`default-terminal tmux-256color`), so tmux-resurrect and tmux-continuum never run.

It also times each external command the zshrc runs, `compinit` on its own (fresh dump, existing dump, and `-C`), and a zprof profile.

**Numbers to compare:** zsh-bench `first_prompt_lag_ms` and `command_lag_ms`, and the "total to first prompt" row. For scale, zsh-bench's author can't tell these from zero: first prompt 50 ms, first command 150 ms, command 10 ms, input 20 ms.

These results come from the version of the script in `.scratch/`, before it was moved. The measurement code is identical.

## Findings

All figures are medians, outside tmux.

1. **The first prompt takes about 1.7 s** (zsh-bench 1726 ms; instrumented 1694 ms). The first command waits 1.75 s, every Enter 290–330 ms, and a keystroke 11 ms.
2. **tmux changes nothing measurable.** Inside tmux, zsh-bench gives 1680 ms and the instrumented run 1557 ms, within the noise of the run outside. No zshrc code branches on `$TMUX` at startup.
3. **Rebuilding the completion dump twice costs about 1.33 s, 79% of startup.**
   - Ubuntu's `/etc/zsh/zshrc` runs `compinit` before `~/.zshrc`, unless `skip_global_compinit` is set (its condition matches `ubuntu` in `/etc/os-release`). This machine has no `~/.zshenv`.
   - That first `compinit` runs before zinit adds zsh-completions to `fpath`. The zshrc's `compinit -d ~/.zcompdump` then writes the same file with a different `fpath`, so the file count in the header never matches. Each `compinit` rebuilds the dump on every start.
   - Cost: 715 ms before `.zshrc` plus 648 ms in "Completion System". With `skip_global_compinit=1` these drop to 10 ms and 63 ms, and **the total drops to 364 ms** (`zsh -i -c exit`: 1595 → 189 ms).
   - zprof: `compdump` 593 ms over 2 calls, `compdef` 383 ms over 1859 calls.
4. **What's left (364 ms), largest first:**

   | part | ms | notes |
   |---|---:|---|
   | first prompt: expand `PS1` + `RPS1` | 109 | two `starship prompt` processes: 87 ms left, 9 ms right |
   | first prompt: `precmd` hooks | 82 | zprof: `_atuin_precmd` 40 ms (includes the 17 ms `atuin init zsh` process), `@zinit-scheduler` 12 ms |
   | `compinit` (existing dump, with compaudit) | 63 | standalone: 74 ms with the check, 41 ms with `-C`, 831 ms with no dump |
   | zinit + eager plugins | 39 | zsh-autosuggestions binding its widgets ≈ 28 ms |
   | starship init | 24 | `starship init zsh` 7 ms + `starship prompt --continuation` for `PROMPT2` 10 ms |
   | `dircolors -b` | 14 | 10 ms of it is the process; its output never changes on a machine |
   | zoxide init | 12 | `zoxide init zsh --cmd cd` 7 ms process |
   | everything else | < 3 each | editor, history, keys, aliases, PATH, atuin and direnv stubs |

5. **Starship's `os` module is the main suspect for the 87 ms prompt.** `starship timings` with the repo's config (one run, in the sandbox) shows `os` at 180–240 ms and slowest by far, ahead of `netns` (19–43 ms) and `sudo` (16–32 ms). Modules run in parallel, so the slowest one sets the wall time. On Ubuntu, `os` calls `lsb_release`, which takes 164 ms here. Not yet confirmed by disabling it.
6. **The 290–330 ms per command is not broken down further.** Starship accounts for about 100 ms per prompt (with `os` as the suspect). The rest falls among atuin's hooks, fast-syntax-highlighting and zsh-bench's 1000-file git repo.
7. **direnv isn't installed on this machine.** Its zshrc line costs 0.2 ms.

## Raw results (2026-12-02, 20 runs per row)

### Machine

- OS: Ubuntu 26.04.1 LTS, kernel 7.0.0-44-generic
- CPU: Intel(R) Core(TM) Ultra 7 255U, 4 threads; on AC power: no
- zsh: zsh 5.9 (x86_64-ubuntu-linux-gnu); tmux: tmux 3.6; starship: starship 1.27.0; zoxide: zoxide 0.9.8; atuin: atuin 18.25.1 (a4c2ee46b4341872e7b74688b604cb065da91e40); direnv: not installed; fzf: 0.67.0 (debian)
- ~/.zshrc resolves to the repo's zshrc/.zshrc: yes
- ~/.zshenv: none
- /etc/zsh/zshrc runs its own compinit: yes (Ubuntu/Debian; skipped if skip_global_compinit is set)
- zinit plugins: Aloxaf/fzf-tab joshskidmore/zsh-fzf-history-search _local/zinit zdharma-continuum/fast-syntax-highlighting zsh-users/zsh-autosuggestions zsh-users/zsh-completions
- completion functions on fpath: 1392

### Outside tmux (TERM=xterm-256color)

| measurement | median | mean | min | p90 |
|---|---:|---:|---:|---:|
| `zsh -i -c exit` (whole rc, no prompt drawn) | 1594.6 | 1543.1 | 1339.4 | 1679.5 |
| `skip_global_compinit=1 zsh -i -c exit` (via `env`) | 188.5 | 192.9 | 167.1 | 214.1 |

Per section of the zshrc, plus the first prompt (20 runs, ms):

| section | median | mean | min | p90 | share of total (median) |
|---|---:|---:|---:|---:|---:|
| before .zshrc: process start, zshenv, /etc/zsh/zshrc | 714.8 | 709.8 | 560.0 | 782.8 | 42% |
| .zshrc: Appearance | 10.5 | 13.6 | 7.2 | 23.1 | 0% |
| .zshrc: Editor | 0.1 | 0.2 | 0.1 | 0.3 | 0% |
| .zshrc: History Settings | 0.1 | 0.1 | 0.1 | 0.3 | 0% |
| .zshrc: Key Bindings | 0.1 | 0.2 | 0.1 | 0.3 | 0% |
| .zshrc: Zinit Plugin Manager (load early for plugin lazy loading) | 25.7 | 25.9 | 17.9 | 30.8 | 1% |
| .zshrc: Plugins (lazy load where possible) | 19.1 | 18.8 | 10.5 | 21.4 | 1% |
| .zshrc: Completion System | 648.3 | 655.4 | 514.2 | 736.9 | 38% |
| .zshrc: Completion Styles & FZF-Tab | 2.4 | 2.5 | 1.7 | 3.0 | 0% |
| .zshrc: Better History Search (arrow keys) | 0.2 | 0.2 | 0.1 | 0.2 | 0% |
| .zshrc: Aliases | 0.2 | 0.2 | 0.1 | 0.2 | 0% |
| .zshrc: PATH | 0.5 | 0.5 | 0.3 | 0.7 | 0% |
| .zshrc: Starship Prompt | 23.0 | 24.6 | 16.7 | 29.6 | 1% |
| .zshrc: Zoxide | 12.4 | 12.8 | 9.4 | 15.1 | 0% |
| .zshrc: Atuin (better shell history) | 0.1 | 0.1 | 0.1 | 0.1 | 0% |
| .zshrc: direnv (per-directory environments, e.g. Python venvs) | 0.2 | 0.3 | 0.2 | 0.5 | 0% |
| first prompt: precmd hooks | 85.6 | 90.3 | 71.0 | 116.4 | 5% |
| first prompt: expand PS1 + RPS1 (2x starship prompt) | 120.2 | 131.6 | 97.5 | 163.8 | 7% |
| total to first prompt (turbo plugins load after it) | 1694.1 | 1687.1 | 1396.9 | 1810.2 | 100% |

zsh-bench:

```
creates_tty=0
has_compsys=1
has_syntax_highlighting=0
has_autosuggestions=1
has_git_prompt=1
first_prompt_lag_ms=1725.590
first_command_lag_ms=1752.518
command_lag_ms=291.721
input_lag_ms=11.236
exit_time_ms=1380.934
```

(`has_syntax_highlighting=0` only because zsh-bench looks for zsh-syntax-highlighting, not fast-syntax-highlighting.)

### Inside tmux (TERM=tmux-256color, $TMUX set, tmux 3.6)

| measurement | median | mean | min | p90 |
|---|---:|---:|---:|---:|
| `zsh -i -c exit` (whole rc, no prompt drawn) | 1415.7 | 1368.8 | 1054.5 | 1528.4 |
| `skip_global_compinit=1 zsh -i -c exit` (via `env`) | 183.8 | 186.8 | 168.6 | 197.3 |

| section | median | mean | min | p90 | share of total (median) |
|---|---:|---:|---:|---:|---:|
| before .zshrc: process start, zshenv, /etc/zsh/zshrc | 629.6 | 629.8 | 519.3 | 685.4 | 40% |
| .zshrc: Appearance | 9.6 | 9.8 | 6.5 | 11.2 | 0% |
| .zshrc: Editor | 0.1 | 0.1 | 0.1 | 0.1 | 0% |
| .zshrc: History Settings | 0.1 | 0.1 | 0.1 | 0.1 | 0% |
| .zshrc: Key Bindings | 0.1 | 0.1 | 0.1 | 0.2 | 0% |
| .zshrc: Zinit Plugin Manager (load early for plugin lazy loading) | 25.5 | 24.7 | 15.2 | 27.9 | 1% |
| .zshrc: Plugins (lazy load where possible) | 20.9 | 20.1 | 12.1 | 23.4 | 1% |
| .zshrc: Completion System | 640.4 | 645.0 | 592.9 | 676.1 | 41% |
| .zshrc: Completion Styles & FZF-Tab | 2.2 | 2.3 | 1.4 | 2.8 | 0% |
| .zshrc: Better History Search (arrow keys) | 0.1 | 0.2 | 0.1 | 0.2 | 0% |
| .zshrc: Aliases | 0.2 | 0.2 | 0.1 | 0.2 | 0% |
| .zshrc: PATH | 0.5 | 0.5 | 0.3 | 0.8 | 0% |
| .zshrc: Starship Prompt | 21.4 | 22.5 | 15.9 | 28.4 | 1% |
| .zshrc: Zoxide | 12.6 | 12.9 | 8.8 | 14.6 | 0% |
| .zshrc: Atuin (better shell history) | 0.1 | 0.1 | 0.1 | 0.3 | 0% |
| .zshrc: direnv (per-directory environments, e.g. Python venvs) | 0.2 | 0.3 | 0.2 | 0.4 | 0% |
| first prompt: precmd hooks | 82.6 | 83.6 | 69.4 | 93.1 | 5% |
| first prompt: expand PS1 + RPS1 (2x starship prompt) | 112.7 | 111.4 | 99.8 | 120.0 | 7% |
| total to first prompt (turbo plugins load after it) | 1556.7 | 1563.8 | 1432.0 | 1633.4 | 100% |

zsh-bench:

```
first_prompt_lag_ms=1679.532
first_command_lag_ms=1781.362
command_lag_ms=330.241
input_lag_ms=11.371
exit_time_ms=1201.737
```

### With `skip_global_compinit=1` (outside tmux)

| section | median | mean | min | p90 | share of total (median) |
|---|---:|---:|---:|---:|---:|
| before .zshrc: process start, zshenv, /etc/zsh/zshrc | 9.7 | 10.1 | 8.3 | 11.6 | 2% |
| .zshrc: Appearance | 13.6 | 14.5 | 12.4 | 16.9 | 3% |
| .zshrc: Editor | 0.1 | 0.1 | 0.1 | 0.2 | 0% |
| .zshrc: History Settings | 0.1 | 0.1 | 0.1 | 0.1 | 0% |
| .zshrc: Key Bindings | 0.1 | 0.1 | 0.1 | 0.1 | 0% |
| .zshrc: Zinit Plugin Manager (load early for plugin lazy loading) | 23.8 | 25.1 | 21.5 | 28.4 | 6% |
| .zshrc: Plugins (lazy load where possible) | 14.8 | 14.6 | 10.1 | 17.0 | 4% |
| .zshrc: Completion System | 63.3 | 64.8 | 48.2 | 72.0 | 17% |
| .zshrc: Completion Styles & FZF-Tab | 3.0 | 3.1 | 1.6 | 3.8 | 0% |
| .zshrc: Better History Search (arrow keys) | 0.1 | 0.2 | 0.1 | 0.5 | 0% |
| .zshrc: Aliases | 0.2 | 0.3 | 0.1 | 0.5 | 0% |
| .zshrc: PATH | 0.4 | 0.5 | 0.3 | 0.7 | 0% |
| .zshrc: Starship Prompt | 23.9 | 26.8 | 17.1 | 36.2 | 6% |
| .zshrc: Zoxide | 12.0 | 13.8 | 10.0 | 17.2 | 3% |
| .zshrc: Atuin (better shell history) | 0.1 | 0.1 | 0.1 | 0.3 | 0% |
| .zshrc: direnv (per-directory environments, e.g. Python venvs) | 0.2 | 0.3 | 0.2 | 0.4 | 0% |
| first prompt: precmd hooks | 81.7 | 82.1 | 64.0 | 90.6 | 22% |
| first prompt: expand PS1 + RPS1 (2x starship prompt) | 108.7 | 108.8 | 88.4 | 117.9 | 29% |
| total to first prompt (turbo plugins load after it) | 363.8 | 365.5 | 327.2 | 384.3 | 100% |

### External commands (ms)

| command | median | mean | min | p90 |
|---|---:|---:|---:|---:|
| process baseline: `zsh -f -c :` | 7.3 | 7.7 | 6.4 | 8.5 |
| `dircolors -b` | 10.3 | 10.3 | 8.0 | 11.5 |
| `starship init zsh` | 7.3 | 7.9 | 5.2 | 10.0 |
| `starship prompt --continuation` (PROMPT2, set at init) | 9.7 | 9.8 | 7.7 | 11.0 |
| `zoxide init zsh --cmd cd` | 7.1 | 7.4 | 6.1 | 8.6 |
| `atuin init zsh` (first precmd) | 16.6 | 16.8 | 15.2 | 17.6 |
| `starship prompt` in ~ (every prompt) | 86.9 | 101.7 | 75.7 | 124.0 |
| `starship prompt --right` in ~ (every prompt) | 8.7 | 8.7 | 6.4 | 10.6 |
| `starship prompt` in this repo (every prompt) | 83.5 | 89.7 | 68.3 | 109.5 |

### compinit alone (`zsh -f` with the interactive fpath, ms)

| variant | median | mean | min | p90 |
|---|---:|---:|---:|---:|
| cold: dump rebuilt every run (includes one `rm`) | 831.0 | 816.6 | 647.8 | 913.8 |
| warm: valid dump, with compaudit security check | 73.8 | 76.8 | 59.0 | 87.4 |
| warm, `compinit -C`: valid dump, no check | 41.4 | 46.9 | 32.0 | 63.5 |

### zprof (one warm run, including /etc/zsh/zshrc and the first precmd; top 12)

```
num  calls                time                       self            name
-----------------------------------------------------------------------------------
 1)    2         593.09   296.55   42.11%    593.09   296.55   42.11%  compdump
 2) 1859         382.86     0.21   27.18%    382.86     0.21   27.18%  compdef
 3)    2        1300.46   650.23   92.33%    277.39   138.70   19.70%  compinit
 4)    4          47.27    11.82    3.36%     47.27    11.82    3.36%  compaudit
 5)    1          40.13    40.13    2.85%     39.83    39.83    2.83%  _atuin_precmd
 6)  194          17.93     0.09    1.27%     14.74     0.08    1.05%  _zsh_autosuggest_bind_widget
 7)    1          11.81    11.81    0.84%     11.54    11.54    0.82%  @zinit-scheduler
 8)    1          27.57    27.57    1.96%      9.63     9.63    0.68%  _zsh_autosuggest_bind_widgets
 9)    7          22.30     3.19    1.58%      3.77     0.54    0.27%  zinit
10)  194           3.19     0.02    0.23%      3.19     0.02    0.23%  _zsh_autosuggest_incr_bind_count
11)    4           2.82     0.71    0.20%      2.82     0.71    0.20%  .zinit-diff-functions
12)    4           2.10     0.53    0.15%      2.10     0.53    0.15%  .zinit-diff-parameter
```
