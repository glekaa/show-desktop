#!/bin/bash
# Builds and installs show-desktop for the current user; no administrator rights needed.
#   ./install.sh [hot key]     for example ./install.sh fn+d
set -euo pipefail
cd "$(dirname "$0")"

LABEL=local.show-desktop
DIR="$HOME/Library/Application Support/show-desktop"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT

swiftc -O -swift-version 5 -o "$BUILD/show-desktop" main.swift
if [ $# -gt 0 ]; then
    "$BUILD/show-desktop" --check "$1" > /dev/null
    defaults write "$LABEL" hotkey "$1"
fi

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
mkdir -p "$DIR" "$HOME/Library/LaunchAgents"
install -m 755 "$BUILD/show-desktop" "$DIR/show-desktop"

rm -f "$AGENT"
plutil -create xml1 "$AGENT"
plutil -insert Label -string "$LABEL" "$AGENT"
plutil -insert ProgramArguments -array "$AGENT"
plutil -insert ProgramArguments.0 -string "$DIR/show-desktop" "$AGENT"
plutil -insert RunAtLoad -bool true "$AGENT"
plutil -insert KeepAlive -dictionary "$AGENT"
plutil -insert KeepAlive.SuccessfulExit -bool false "$AGENT"
plutil -insert ThrottleInterval -integer 1 "$AGENT" # so that a new hot key applies at once
plutil -insert LimitLoadToSessionType -string Aqua "$AGENT"
plutil -insert ProcessType -string Interactive "$AGENT"
# bootout finishes in the background; until then bootstrap fails.
for _ in 1 2 3 4 5 6 7 8 9 10; do
    launchctl bootstrap "gui/$(id -u)" "$AGENT" 2>/dev/null && break
    sleep 0.2
done
sleep 0.5
launchctl print "gui/$(id -u)/$LABEL" 2>/dev/null | grep -q 'state = running' \
    || { echo "show-desktop did not start. The hot key may be taken: try another one, for example ./install.sh fn+d" >&2; exit 1; }
./hotkey.sh
