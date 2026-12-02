#!/usr/bin/env zsh
# Measure how long an interactive zsh takes to start, and what dominates it.
#
# Run it from the dotfiles clone, outside Claude Code's sandbox (which hides ~).
# In Claude Code:  ! zsh docs/research/zsh-startup/measure.zsh
# Writes .scratch/zsh-startup/results.md and prints it. Takes about 10 minutes
# while the startup is slow (each run is a full shell start).
#
# Read-only towards your config. The only file under ~ it writes is the cache
# ~/.zcompdump, which every interactive zsh start rewrites anyway (via the plain
# `zsh -i -c exit` runs). Scratch files go to .scratch/zsh-startup/run/, and
# zsh-bench is cloned (pinned) to .scratch/zsh-startup/zsh-bench on first use.
# The "inside tmux" numbers come from a second tmux server on a private socket
# (-L zsbench) with a one-line config, not your tmux.conf, so resurrect/continuum
# never run there; it is killed at the end.
#
# Options:
#   -n N            runs per measurement (default 20)
#   --no-zsh-bench  skip zsh-bench (first prompt / first command lag in a real pty)

emulate zsh
setopt extended_glob pipe_fail
zmodload zsh/datetime

typeset -g self=${0:A}
typeset -g repo=$(git -C ${self:h} rev-parse --show-toplevel 2>/dev/null)
[[ -n $repo ]] || { print -ru2 -- "run this from inside the dotfiles clone"; exit 1 }
typeset -g here=$repo/.scratch/zsh-startup
typeset -g work=$here/run
typeset -g zb_commit=28b1b1bc888159f0a2cf50f9d29381758341aba1
typeset -gi N=20 with_zb=1
typeset -g inner=

while (( $# )); do
  case $1 in
    -n) N=$2; shift 2 ;;
    --no-zsh-bench) with_zb=0; shift ;;
    --inner) inner=$2; shift 2 ;;
    *) print -ru2 -- "unknown option: $1"; exit 2 ;;
  esac
done

# --- helpers -----------------------------------------------------------------

# time_runs N cmd... : run cmd N times, durations in integer µs in $reply
time_runs() {
  local -i n=$1 i us; shift
  local t0 t1
  reply=()
  for (( i = 0; i < n; i++ )); do
    t0=$EPOCHREALTIME
    "$@" </dev/null >/dev/null 2>&1
    t1=$EPOCHREALTIME
    (( us = (t1 - t0) * 1000000 ))
    reply+=($us)
  done
}

# stats µs... : "median | mean | min | p90" in ms
stats() {
  local LC_NUMERIC=C
  local -a s=(${(on)@})
  local -i n=$#s sum=0 x
  (( n )) || { print -rn -- '– | – | – | –'; return }
  for x in $s; do (( sum += x )); done
  printf '%.1f | %.1f | %.1f | %.1f' \
    $(( s[(n+1)/2] / 1000. )) $(( sum / 1000. / n )) $(( s[1] / 1000. )) $(( s[(9*n+9)/10] / 1000. ))
}

median_us() { local -a s=(${(on)@}); print -r -- ${s[($#s+1)/2]:-0} }

table_head() {
  print -r -- "| ${1:-measurement} | median | mean | min | p90 |"
  print -r -- '|---|---:|---:|---:|---:|'
}

bench_row() {  # bench_row label cmd...
  local lab=$1; shift
  time_runs $N "$@"
  print -r -- "| $lab | $(stats $reply) |"
}

# Instrumented copy of the zshrc: a timestamp before every "# --- Section ---" header.
# Its compinit dump moves from ~/.zcompdump to $ZDOTDIR/.zcompdump, where /etc/zsh/zshrc's
# compinit also writes when ZDOTDIR is set: both share one dump, as in a real shell start.
mk_instr() {
  local src=$1 dir=$2
  mkdir -p $dir
  print -r -- '[[ -r $HOME/.zshenv ]] && source $HOME/.zshenv' >| $dir/.zshenv
  {
    print -r -- 'zmodload zsh/datetime'
    print -r -- 'typeset -ga _zb_l _zb_t'
    print -r -- '_zb_mark() { _zb_l+=("$1"); _zb_t+=($EPOCHREALTIME) }'
    awk '
      NR == 1 && !/^# --- / { print "_zb_mark \047.zshrc: (top)\047" }
      /^# --- .* ---/ {
        l = $0; sub(/^# --- /, "", l); sub(/ ---.*$/, "", l); gsub(/\047/, "", l)
        print "_zb_mark \047.zshrc: " l "\047"
      }
      { gsub(/~\/\.zcompdump/, "${ZDOTDIR:-$HOME}/.zcompdump"); print }
    ' $src
  } >| $dir/.zshrc
}

# Runs after the instrumented zshrc: what zsh does before drawing the first prompt
# (precmd hooks, then expanding PS1/RPS1), then dump the marks.
typeset -g payload='_zb_mark "first prompt: precmd hooks"
for _zb_f in $precmd_functions; do $_zb_f; done
_zb_mark "first prompt: expand PS1 + RPS1 (2x starship prompt)"
print -rP -- "$PS1" "${RPS1-}" >/dev/null
_zb_mark end
{ print -r -- $ZB_T0; for _zb_i in {1..$#_zb_l}; do print -r -- "$_zb_l[_zb_i]"$'\''\t'\''"$_zb_t[_zb_i]"; done } >| $ZB_OUT
exit'

# sections N [VAR=value...] : per-section table, medians over N runs
sections() {
  local -i n=$1 i; shift
  local f
  rm -f $work/sec.*(N)
  for (( i = -1; i <= n; i++ )); do   # runs -1 and 0 are warm-up
    f=$work/sec.$i
    (
      (( $# )) && export "$@"
      ZDOTDIR=$work/zd-instr ZB_OUT=$f ZB_T0=$EPOCHREALTIME zsh -i -c $payload </dev/null >/dev/null 2>>$work/sections.err
    )
  done
  local -A dur
  local -a order lines
  local line lab t t0 prev_t prevlab
  add() { (( ${+dur[$1]} )) || order+=("$1"); dur[$1]+=" ${2%.*}" }
  for (( i = 1; i <= n; i++ )); do
    f=$work/sec.$i
    [[ -s $f ]] || continue
    lines=("${(@f)$(<$f)}")
    t0=$lines[1]; prev_t=$t0
    prevlab='before .zshrc: process start, zshenv, /etc/zsh/zshrc'
    for line in $lines[2,-1]; do
      lab=${line%%$'\t'*}; t=${line##*$'\t'}
      add $prevlab $(( (t - prev_t) * 1000000 ))
      prevlab=$lab; prev_t=$t
    done
    add 'total to first prompt (turbo plugins load after it)' $(( (prev_t - t0) * 1000000 ))
  done
  local -i total=$(median_us ${=dur[${order[-1]:-x}]:-0})
  print -r -- '| section | median | mean | min | p90 | share of total (median) |'
  print -r -- '|---|---:|---:|---:|---:|---:|'
  for lab in $order; do
    local -i med=$(median_us ${=dur[$lab]})
    print -r -- "| $lab | $(stats ${=dur[$lab]}) | $(( total ? med * 100 / total : 0 ))% |"
  done
}

zsh_bench() {
  print -r -- '```'
  if [[ -x $here/zsh-bench/zsh-bench ]]; then
    $here/zsh-bench/zsh-bench --iters 16 2>&1
  else
    print -r -- "zsh-bench not found at $here/zsh-bench"
  fi
  print -r -- '```'
}

# --- inner: everything that depends on being inside tmux or not ---------------

run_inner() {
  local tag=$1
  {
    if [[ $tag == tmux ]]; then
      print -r -- "### Inside tmux (TERM=$TERM, \$TMUX set, tmux $(tmux -V 2>/dev/null))"
    else
      print -r -- "### Outside tmux (TERM=$TERM)"
    fi
    print
    repeat 3 zsh -i -c exit </dev/null >/dev/null 2>&1
    table_head
    bench_row '`zsh -i -c exit` (whole rc, no prompt drawn)' zsh -i -c exit
    bench_row '`skip_global_compinit=1 zsh -i -c exit` (via `env`)' env skip_global_compinit=1 zsh -i -c exit
    print
    print -r -- "Per section of the zshrc, plus the first prompt ($N runs, ms):"
    print
    sections $N
    print
    if (( with_zb )); then
      print -r -- 'zsh-bench (real pty, login shell, in a temp git repo with 1000 files; first prompt / first command / command / input lag):'
      print
      zsh_bench
      print
    fi
  } >| $work/inner-$tag.md
}

if [[ -n $inner ]]; then
  run_inner $inner
  exit
fi

# --- outer -----------------------------------------------------------------------

# A clean terminal-like environment: not inside Claude Code (its CLAUDECODE skips
# zoxide in the zshrc), not inside tmux.
unset TMUX TMUX_PANE ZDOTDIR
for v in ${(k)parameters[(I)CLAUDE*]}; do unset $v; done
export TERM=xterm-256color

rm -rf $work
mkdir -p $work

if (( with_zb )) && [[ ! -x $here/zsh-bench/zsh-bench ]]; then
  print -ru2 -- "==> cloning zsh-bench at ${zb_commit[1,7]}"
  git clone -q https://github.com/romkatv/zsh-bench $here/zsh-bench &&
    git -C $here/zsh-bench checkout -q $zb_commit || with_zb=0
fi

local zshrc=${${:-$HOME/.zshrc}:A}
if [[ ! -r $zshrc ]]; then
  print -ru2 -- "cannot read ~/.zshrc"; exit 1
fi
mk_instr $zshrc $work/zd-instr

# PATH and fpath as an interactive shell sees them (tools in ~/.local/bin, ~/.atuin/bin, ...)
local ipath=$(zsh -i -c 'print -r -- $PATH' </dev/null 2>/dev/null)
local ifpath=$(zsh -i -c 'print -r -- ${(j.:.)fpath}' </dev/null 2>/dev/null)
[[ -n $ipath ]] && path=(${(s.:.)ipath})
rehash

ver() { (( $+commands[$1] )) && { "$@" 2>&1 | head -n 1 } || print -r -- 'not installed' }
local -a acf=(/sys/class/power_supply/A*/online(N))
local ac='?'
(( $#acf )) && ac=${${:-$(<$acf[1])}/1/yes} && ac=${ac/0/no}

local results=$here/results.md
{
  print -r -- "## zsh startup measurements, $(date +%Y-%m-%d)"
  print
  print -r -- "Method: \`${self#$repo/}\` ($N runs per row after warm-up, wall clock via \`\$EPOCHREALTIME\` around each process; zsh-bench $(git -C $here/zsh-bench rev-parse --short HEAD 2>/dev/null) for pty-level lag). Medians are the number to compare."
  print
  print -r -- '### Machine'
  print
  print -r -- "- OS: $(. /etc/os-release && print -r -- $PRETTY_NAME), kernel $(uname -r)$([[ -r /proc/version && $(</proc/version) == *[Mm]icrosoft* ]] && print -n ' (WSL)')"
  print -r -- "- CPU: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ *//'), $(nproc) threads; on AC power: $ac"
  print -r -- "- zsh: $(zsh --version); tmux: $(ver tmux -V); starship: $(ver starship --version); zoxide: $(ver zoxide --version); atuin: $(ver atuin --version); direnv: $(ver direnv version); fzf: $(ver fzf --version)"
  print -r -- "- ~/.zshrc resolves to the repo's zshrc/.zshrc: $([[ $zshrc == $repo/zshrc/.zshrc ]] && print yes || print "no ($zshrc)")"
  print -r -- "- ~/.zshenv: $([[ -e $HOME/.zshenv ]] && { grep -q skip_global_compinit $HOME/.zshenv && print 'exists, sets skip_global_compinit' || print 'exists, no skip_global_compinit' } || print 'none')"
  print -r -- "- /etc/zsh/zshrc runs its own compinit: $(grep -q 'skip_global_compinit' /etc/zsh/zshrc 2>/dev/null && print 'yes (Ubuntu/Debian; skipped if skip_global_compinit is set)' || print 'no')"
  print -r -- "- zinit plugins: $(print -r -- $HOME/.zinit/plugins/*(N/:t) | sed 's/---/\//g')"
  print -r -- "- completion functions on fpath: $(print -r -- ${^${(s.:.)ifpath}}/_*(N:t) | wc -w)"
  print
} >| $results

print -ru2 -- '==> outside tmux'
run_inner notmux

print -ru2 -- '==> inside tmux'
if (( $+commands[tmux] )); then
  print -r -- 'set -g default-terminal "tmux-256color"' >| $work/tmux.conf
  local -a args=(--inner tmux -n $N)
  (( with_zb )) || args+=(--no-zsh-bench)
  local cmd="zsh ${(q)self} ${(j: :)${(@q)args}} 2>${(q)work}/inner-tmux.err; tmux wait-for -S zsbench-done"
  tmux -L zsbench kill-server 2>/dev/null
  tmux -L zsbench -f $work/tmux.conf new-session -d -x 200 -y 50 $cmd
  tmux -L zsbench wait-for zsbench-done
  tmux -L zsbench kill-server 2>/dev/null
else
  print -r -- '### Inside tmux: tmux not installed' >| $work/inner-tmux.md
fi

print -ru2 -- '==> components'
{
  cat $work/inner-notmux.md $work/inner-tmux.md
  print -r -- '### Effect of the global compinit in /etc/zsh/zshrc (outside tmux, `skip_global_compinit=1` exported)'
  print
  sections $N skip_global_compinit=1
  print
  print -r -- "### External commands the zshrc runs ($N runs each, ms)"
  print
  print -r -- 'Once per shell start (their output is eval'"'"'d):'
  print
  table_head command
  bench_row 'process baseline: `zsh -f -c :`' zsh -f -c :
  bench_row '`dircolors -b`' dircolors -b
  if (( $+commands[starship] )); then
    bench_row '`starship init zsh`' starship init zsh
    bench_row '`starship prompt --continuation` (PROMPT2, set at init)' starship prompt --continuation
  fi
  (( $+commands[zoxide] )) && bench_row '`zoxide init zsh --cmd cd`' zoxide init zsh --cmd cd
  (( $+commands[atuin] )) && bench_row '`atuin init zsh` (first precmd)' atuin init zsh
  (( $+commands[direnv] )) && bench_row '`direnv hook zsh`' direnv hook zsh
  print
  print -r -- 'On every prompt:'
  print
  table_head command
  if (( $+commands[starship] )); then
    pushd -q $HOME
    bench_row '`starship prompt` in ~' starship prompt --terminal-width=200
    bench_row '`starship prompt --right` in ~' starship prompt --right --terminal-width=200
    popd -q
    pushd -q $repo
    bench_row '`starship prompt` in this repo' starship prompt --terminal-width=200
    popd -q
  fi
  if (( $+commands[direnv] )); then
    pushd -q $HOME
    bench_row '`direnv export zsh` in ~' direnv export zsh
    popd -q
  fi
  print
  print -r -- "### compinit alone (\`zsh -f\` with the interactive fpath, $N runs, ms)"
  print
  table_head variant
  local cinit='fpath=(${(s.:.)ZB_FPATH}); autoload -Uz compinit; compinit -d $ZB_DUMP'
  export ZB_FPATH=$ifpath ZB_DUMP=$work/zcompdump
  bench_row 'cold: dump rebuilt every run (includes one `rm`)' zsh -f -c "command rm -f \$ZB_DUMP; $cinit"
  zsh -f -c $cinit
  bench_row 'warm: valid dump, with compaudit security check' zsh -f -c $cinit
  bench_row 'warm, `compinit -C`: valid dump, no check' zsh -f -c "$cinit -C"
  print
  print -r -- '### zprof (outside tmux, one warm run incl. /etc/zsh/zshrc and the first precmd; functions only, not `eval "$(cmd)"`)'
  print
  mkdir -p $work/zd-zprof
  print -r -- 'zmodload zsh/zprof; [[ -r $HOME/.zshenv ]] && source $HOME/.zshenv' >| $work/zd-zprof/.zshenv
  print -r -- "source ${(q)work}/zd-instr/.zshrc" >| $work/zd-zprof/.zshrc
  repeat 2 ZDOTDIR=$work/zd-zprof zsh -i -c exit </dev/null >/dev/null 2>&1
  print -r -- '```'
  LC_NUMERIC=C ZDOTDIR=$work/zd-zprof zsh -i -c 'for _f in $precmd_functions; do $_f; done; print -rP -- "$PS1" >/dev/null; zprof' </dev/null 2>/dev/null \
    | awk '/^-+$/ { if (++d == 2) exit } { print }' | head -n 30
  print -r -- '```'
  for f in $work/sections.err $work/inner-tmux.err; do
    if [[ -s $f ]]; then
      print
      print -r -- "stderr from ${f:t} (first 10 lines):"
      print -r -- '```'
      sort -u $f | head -n 10
      print -r -- '```'
    fi
  done
} >> $results

# Keep the report free of the home path and user name.
sed -i "s|$HOME|~|g; s|\\b$USER\\b|<user>|g" $results
cat $results
