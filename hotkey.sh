#!/bin/bash
# Shows or changes the hot key:
#   ./hotkey.sh              show the current one
#   ./hotkey.sh ctrl+opt+d   change it
set -euo pipefail

LABEL=local.show-desktop
BIN="$HOME/Library/Application Support/show-desktop/show-desktop"
[ -x "$BIN" ] || { echo "Install the program first: ./install.sh" >&2; exit 1; }
old=$(defaults read "$LABEL" hotkey 2>/dev/null || echo opt+cmd+d)

if [ $# = 0 ]; then
    echo "Hot key: $("$BIN" --check "$old")"
    echo "To change it: ./hotkey.sh fn+d   (modifiers: cmd, opt, ctrl, shift, fn; keys: letters, digits, f1-f19, space, esc and others)"
    exit
fi

name=$("$BIN" --check "$1")
defaults write "$LABEL" hotkey "$1"
launchctl kickstart -k "gui/$(id -u)/$LABEL"
sleep 0.5
if ! launchctl print "gui/$(id -u)/$LABEL" | grep -q 'state = running'; then
    defaults write "$LABEL" hotkey "$old"
    launchctl kickstart "gui/$(id -u)/$LABEL"
    echo "$name is taken by another program, keeping $("$BIN" --check "$old")." >&2
    exit 1
fi
echo "Hot key: $name"
