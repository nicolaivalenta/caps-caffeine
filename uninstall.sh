#!/bin/bash
set -euo pipefail

# caps-caffeine uninstaller
# Stops the daemon, removes LaunchAgent, sudoers rule, and installed files.

INSTALL_DIR="$HOME/.caps-caffeine"
PLIST_LABEL="com.local.caps-caffeine"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/$PLIST_LABEL.plist"
SUDOERS="/etc/sudoers.d/caps-caffeine"

echo "☕ caps-caffeine uninstaller"
echo ""

# ── Reset pmset state ──────────────────────────────────────────
echo "→ Restoring default pmset settings..."
sudo -n /usr/bin/pmset -b disablesleep 0 2>/dev/null || true
sudo -n /usr/bin/pmset -b lowpowermode 0 2>/dev/null || true

# ── LaunchAgent ────────────────────────────────────────────────
if [ -f "$LAUNCH_AGENT" ]; then
    echo "→ Unloading LaunchAgent..."
    launchctl unload "$LAUNCH_AGENT" 2>/dev/null || true
    rm "$LAUNCH_AGENT"
    echo "  Removed $LAUNCH_AGENT"
fi

# ── Sudoers ────────────────────────────────────────────────────
if [ -f "$SUDOERS" ]; then
    echo "→ Removing sudoers rule..."
    sudo rm "$SUDOERS"
    echo "  Removed $SUDOERS"
fi

# ── Installed files ────────────────────────────────────────────
if [ -d "$INSTALL_DIR" ]; then
    echo "→ Removing $INSTALL_DIR..."
    rm -rf "$INSTALL_DIR"
    echo "  Removed"
fi

echo ""
echo "✓ caps-caffeine fully uninstalled."
echo "  You can also remove it from System Settings → Accessibility if it's still listed."
