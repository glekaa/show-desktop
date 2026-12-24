#!/bin/bash
# Removes everything install.sh added. Apps hidden by the last press come back first.
set -euo pipefail
LABEL=local.show-desktop
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -f "$HOME/Library/Application Support/show-desktop/show-desktop"
rmdir "$HOME/Library/Application Support/show-desktop" 2>/dev/null || true
defaults delete "$LABEL" 2>/dev/null || true
echo "Removed."
