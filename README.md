# Maitrics

A native macOS menu bar app that displays your [Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI usage data in a modern dark dashboard.

![Dashboard](screenshots/dashboard.png)

## Features

- **Menu bar status widget** — Stacked gradient bars showing session and weekly usage at a glance
- **Rate limits** — Real-time session (5h) and weekly (7d) usage with reset timers, per-model quotas
- **Pace** — A marker for even usage on each limit bar, how far ahead or under pace you are, and when the limit runs out at the current rate
- **Usage alerts** — Notifications when a limit passes the thresholds you pick (50–95%), and when a limit resets
- **Cost, Tokens and Limits tabs** — For the past 24 hours, 7, 30 or 90 days:
  - **Trend** — Hourly or daily chart by model family, with exact values on hover
  - **Totals** — Processed tokens, cached and uncached input, output, and cache savings
  - **By type** — Input, cache read, cache write and output
  - **Breakdown** — Tables by model, day or hour, and project, plus the last 5 sessions
- **Accurate counting** — Each message counts once, and subagent (Task) transcripts are included
- **Cost mode** — Input and output only, or API-equivalent cost with cache tokens
- **Auto refresh** — Adaptive (every minute while Claude Code runs, every 10 minutes when idle) or a fixed 1–30 minute interval, plus refresh on wake
- **Inline settings** — Connection status, refresh, notifications, cost mode, model pricing, launch at login
- **Auto-updating pricing** — Model pricing fetched automatically from upstream
- **Live file watching** — Monitors `~/.claude/` for real-time updates

## Screenshots

### Menu Bar
![Menu Bar](screenshots/menubar.png)

The status bar shows two gradient bars: **S** (session, 5-hour window) and **W** (weekly, 7-day window). Bar colors shift from green to yellow to red as usage increases.

### Dashboard
![Dashboard](screenshots/dashboard.png)

## Requirements

- macOS 14.0 (Sonoma) or later
- [Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code) installed and logged in

## Install

Download the latest `Maitrics.dmg` from [Releases](https://github.com/balpa/maitrics/releases), open it, and drag Maitrics to Applications.

## Build from Source

```bash
# Clone
git clone https://github.com/balpa/maitrics.git
cd maitrics

# Build and run (debug)
swift build
Scripts/build-app.sh
open dist/Maitrics.app

# Build release DMG
Scripts/create-dmg.sh
```

## How It Works

Maitrics reads data from two sources:

1. **Local files** — Scans the session JSONL files in `~/.claude/projects/` for the last 90 days of usage. Claude Code deletes old transcripts, so the history can be shorter
2. **Anthropic OAuth API** — Fetches real-time rate limit usage and profile data using the token stored by Claude Code CLI

No additional login is required. Maitrics uses the same authentication that Claude Code CLI sets up.

## Architecture

- **Swift Package Manager** with two targets: `MaitricsCore` (testable library) and `Maitrics` (executable)
- **SwiftUI** views hosted in an `NSPopover` attached to `NSStatusItem`
- **Swift Charts** for the usage trend chart
- **`@Observable`** data manager with `DispatchSource` file watcher for live updates

## License

Copyright 2026 balpa. All rights reserved.
