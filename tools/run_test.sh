#!/bin/sh
# Aufruf: sh tools/run_test.sh <test> <ausgabeordner-name>
# Läuft im Hintergrund; schreibt Protokoll nach /tmp/rt_<name>.log und "FERTIG" am Ende.
cd "$HOME/Documents/RollhockeyArena" || exit 1
T="$1"; N="$2"
D="$HOME/Documents/RollhockeyArena/_to_delete/shots/$N"
mkdir -p "$D"
LOG="/tmp/rt_$N.log"
: > "$LOG"
pkill -f 'Godot.app/Contents/MacOS/Godot --path . --resolution' 2>/dev/null
rm -f /tmp/p*.png
caffeinate -u -t 2
caffeinate -dimsu ./Godot.app/Contents/MacOS/Godot --path . --resolution 1280x720 -s "tests/$T.gd" -- "$D" >> "$LOG" 2>&1
cp /tmp/p*.png "$D/" 2>/dev/null
echo FERTIG >> "$LOG"
