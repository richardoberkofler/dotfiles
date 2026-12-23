#!/bin/sh
# Rings the bell in terminals that show another session than $1. tmux.conf runs it when a bell
# rings in session $1, because tmux itself only passes it on to terminals showing that session.
tmux list-clients -F '#{client_tty} #{client_session}' | while read -r tty session; do
  [ "$session" = "$1" ] || printf '\a' > "$tty"
done
