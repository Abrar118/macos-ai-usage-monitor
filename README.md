# AI Usage Monitor for macOS

Native SwiftUI menu bar and Dynamic Island app (`AIUsageMonitor.app`) matching the GNOME Shell `ai-usage@abrar.dev` design: live Claude Code and Antigravity (`agy`) usage rings, dark-glass popover cards, configurable `5h` / `weekly` / `both` / `lowest` windows, a Running Agents tracker, and an interactive Dynamic Island anchored seamlessly to the MacBook built-in camera notch alongside a compact status icon in the menu bar.

## Features

- **Dynamic Island (Built-in Notch):** Automatically hugs the MacBook built-in display camera cutout and coexists side-by-side with `DockerMonitor.app` (`Auto (Coexist)` places AI Usage on the left and Docker on the right, or wraps both sides when running solo).
- **Menu Bar Icon:** Keeps a compact status-ring icon in the menu bar (with an option in Settings to switch back to the full text/ring strip).
- **Claude, AGY & Agents:** Live quota rings, reset countdowns, pace markers, and active agent detection.

<img width="615" height="45" alt="Screenshot 2026-12-04 at 1 03 22 AM" src="https://github.com/user-attachments/assets/1c93d3f1-6111-466a-9f45-98a1ce0362f2" />

<img width="386" height="498" alt="Screenshot 2026-12-04 at 1 04 27 AM" src="https://github.com/user-attachments/assets/49d665e4-55ca-4853-8981-f9e020a39c99" />

## Requirements

- macOS 14 (Sonoma) or newer
- Claude Code signed in (reads macOS Keychain `"Claude Code-credentials"` or `~/.claude/.credentials.json`)
- Optional: `agy` CLI installed for Antigravity quotas

## Build & Run

```bash
swift test
./scripts/bundle.sh
open dist.noindex/AIUsageMonitor.app
```

To install into Applications:

```bash
cp -R dist.noindex/AIUsageMonitor.app /Applications/
```
