# SwiftCodexLimits Contributor Notes

## Purpose

SwiftCodexLimits is a macOS menu bar app and WidgetKit extension that display ChatGPT Codex 5-hour and weekly usage percentages.

## Scope

- Keep the project Codex-only.
- Do not add Claude, Copilot, Wake Up, Sparkle, ccusage, or external update systems.
- Keep source code and documentation in English.
- Keep the app and widget English-only. Use English for all string catalog entries.
- Keep the refresh choices limited to 1, 2, 3, and 5 minutes.

## Structure

- `SwiftCodexLimits/`: app entry point, menu bar, settings, browser login, and Codex fetcher.
- `SwiftCodexLimitsShared/`: snapshot storage, refresh settings, and shared models.
- `SwiftCodexLimitsWidget/`: the single Codex usage widget.

## Identifiers

- App: `com.buildsucceeded.codex-limits`
- Widget: `com.buildsucceeded.codex-limits.widget`
- App Group: `group.com.buildsucceeded.codex-limits`

## Data flow

1. The app authenticates in the default browser through the official Codex app-server, using an isolated auth store.
2. The app reads `account/rateLimits/read` over local stdio every configured interval.
3. The app stores `usage_snapshot.json` in the App Group container.
4. The menu bar reads the live app state.
5. The widget reads the shared snapshot and schedules its next timeline refresh.

## 📊 Budget changes

Read [Budget behavior](Docs/Budget.md) before changing usage history, daily or global plans, resets, forecasts or their presentation. Keep its examples and change log in sync with the implementation. Turn each new boundary case into a check in `Tests/DailyBudgetChecks.swift` or the relevant reset suite. Run `Scripts/check-presentation.sh` and distinguish sample checks from live diagnostics.
