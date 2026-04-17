# caps-caffeine ☕

Press **F6** (🌙 key on MacBook) to keep your Mac awake — even with the lid closed, even on battery.

A tiny macOS daemon that:
- Prevents display, idle, disk, and system sleep via `caffeinate`
- Prevents lid-close (clamshell) sleep on battery via `pmset disablesleep`
- Enables Low Power Mode automatically to save battery while awake
- Shows a smooth notch-extending pill indicator (like Tuneful / DynamicNotchKit)

All three toggle on with a single F6 press. Press F6 again to restore normal behavior.

https://github.com/user-attachments/assets/placeholder.mp4

## Requirements

- macOS 12+ on Apple Silicon MacBook with a notch (works without notch too, just less pretty)
- Xcode Command Line Tools (`xcode-select --install`)

## Install

```bash
git clone https://github.com/nicolaivalenta/caps-caffeine.git
cd caps-caffeine
chmod +x install.sh
./install.sh
```

The installer will:
1. Build from source with `swiftc`
2. Install a LaunchAgent (auto-starts on login)
3. Set up a scoped sudoers rule for `pmset` (prompts for admin password once)
4. Tell you to grant Accessibility permission (one-time manual step)

## Uninstall

```bash
chmod +x uninstall.sh
./uninstall.sh
```

Removes everything: daemon, LaunchAgent, sudoers rule, and installed files.

## How it works

**F6 on →**
- Starts `caffeinate -d -i -m -s -u` (prevents all sleep types)
- Runs `sudo pmset -b disablesleep 1` (prevents clamshell sleep on battery)
- Runs `sudo pmset -b lowpowermode 1` (saves battery while awake)
- Notch expands into a pill showing ☕ "Caffeinated"

**F6 off →**
- Stops caffeinate, resets pmset flags, notch collapses back to normal

The visual uses the same mask-based notch-extension technique as [DynamicNotchKit](https://github.com/MrKai77/DynamicNotchKit) (via [Tuneful](https://github.com/martinfekete10/Tuneful)): a full-screen transparent panel with a black rectangle masked by an animated NotchShape, so the physical notch appears to stretch smoothly.

## Notes

- **Lid-closed in a bag:** your Mac will get warm under load. Fine for short trips or light tasks. Watch it on long commutes with heavy workloads.
- **Battery:** drains faster than sleep, obviously. Low Power Mode helps but won't perform miracles.
- **Accessibility permission** is required for the global F6 hotkey (CGEventTap). The app retries for 10 minutes on launch if permission isn't granted yet.
- **If the daemon crashes hard** (SIGKILL), `disablesleep` and `lowpowermode` may stay stuck. Reset with: `sudo pmset -b disablesleep 0 && sudo pmset -b lowpowermode 0`

## Credits

Notch animation technique adapted from [DynamicNotchKit](https://github.com/MrKai77/DynamicNotchKit) by Kai Azim, via [Tuneful](https://github.com/martinfekete10/Tuneful) by Martin Fekete.

## License

MIT
