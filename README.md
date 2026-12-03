# AI Usage Monitor for macOS

Native SwiftUI menu bar app (`AIUsageMonitor.app`) matching the GNOME Shell `ai-usage@abrar.dev` design: live Claude Code and Antigravity (`agy`) usage rings, dark-glass popover cards, configurable `5h` / `weekly` / `both` / `lowest` top-bar windows, and a Running Agents tracker.

## Requirements

- macOS 14 (Sonoma) or newer
- Claude Code signed in (reads macOS Keychain `"Claude Code-credentials"` or `~/.claude/.credentials.json`)
- Optional: `agy` CLI installed for Antigravity quotas

## Build & Run

```bash
swift test
./scripts/bundle.sh
open dist/AIUsageMonitor.app
```

To install into Applications:

```bash
cp -R dist/AIUsageMonitor.app /Applications/
```
