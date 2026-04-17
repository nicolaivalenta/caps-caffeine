#!/bin/bash
set -euo pipefail

# caps-caffeine installer
# Builds from source, installs LaunchAgent + sudoers rule, guides Accessibility grant.

INSTALL_DIR="$HOME/.caps-caffeine"
APP="$INSTALL_DIR/Caffeine.app"
BINARY="$APP/Contents/MacOS/Caffeine"
PLIST_LABEL="com.local.caps-caffeine"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/$PLIST_LABEL.plist"
SUDOERS="/etc/sudoers.d/caps-caffeine"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_FILE="$INSTALL_DIR/caffeine.log"

echo "☕ caps-caffeine installer"
echo ""

# ── Prerequisites ──────────────────────────────────────────────
if ! command -v swiftc &>/dev/null; then
    echo "✗ swiftc not found. Install Xcode Command Line Tools:"
    echo "  xcode-select --install"
    exit 1
fi

# ── Build ──────────────────────────────────────────────────────
echo "→ Building..."
mkdir -p "$INSTALL_DIR"
mkdir -p "$APP/Contents/MacOS"
cp "$SCRIPT_DIR/Info.plist" "$APP/Contents/"
swiftc "$SCRIPT_DIR/main.swift" -o "$BINARY" -O
codesign --force --deep --sign - "$APP"
echo "  Built $APP"

# ── LaunchAgent ────────────────────────────────────────────────
echo "→ Installing LaunchAgent..."

# Unload existing agent if present
launchctl unload "$LAUNCH_AGENT" 2>/dev/null || true

cat > "$LAUNCH_AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$PLIST_LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$BINARY</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ProcessType</key>
    <string>Background</string>
    <key>StandardErrorPath</key>
    <string>$LOG_FILE</string>
    <key>StandardOutPath</key>
    <string>$LOG_FILE</string>
</dict>
</plist>
EOF

launchctl load "$LAUNCH_AGENT"
echo "  Installed $LAUNCH_AGENT"

# ── Sudoers (passwordless pmset) ───────────────────────────────
echo "→ Installing sudoers rule for lid-close sleep + low power mode..."
echo "  (requires your admin password once)"

SUDOERS_TMP=$(mktemp)
USER_NAME=$(whoami)
cat > "$SUDOERS_TMP" <<EOF
# caps-caffeine: allow toggling clamshell sleep and low power mode without password.
$USER_NAME ALL=(root) NOPASSWD: /usr/bin/pmset -b disablesleep 0
$USER_NAME ALL=(root) NOPASSWD: /usr/bin/pmset -b disablesleep 1
$USER_NAME ALL=(root) NOPASSWD: /usr/bin/pmset -b lowpowermode 0
$USER_NAME ALL=(root) NOPASSWD: /usr/bin/pmset -b lowpowermode 1
EOF

if visudo -cf "$SUDOERS_TMP" &>/dev/null; then
    sudo install -m 0440 -o root -g wheel "$SUDOERS_TMP" "$SUDOERS"
    rm "$SUDOERS_TMP"
    echo "  Installed $SUDOERS"
else
    rm "$SUDOERS_TMP"
    echo "✗ sudoers validation failed — skipping. Lid-close prevention won't work."
fi

# ── Accessibility ──────────────────────────────────────────────
echo ""
echo "┌─────────────────────────────────────────────────────────────┐"
echo "│  Almost done — one manual step:                            │"
echo "│                                                            │"
echo "│  System Settings → Privacy & Security → Accessibility      │"
echo "│  → click + → navigate to:                                  │"
echo "│    ~/.caps-caffeine/Caffeine.app                           │"
echo "│  → toggle it ON                                            │"
echo "│                                                            │"
echo "│  (Cmd+Shift+G in the file picker, paste the path above)   │"
echo "└─────────────────────────────────────────────────────────────┘"
echo ""
echo "✓ Done. Press F6 to toggle caffeine."
echo "  Log: tail -f $LOG_FILE"
