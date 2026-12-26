<p align="center">
  <img src="Docs/Images/AppIcon.png" width="104" height="104" alt="CodexLimits app icon">
</p>
<h1 align="center">📊 CodexLimits</h1>
<p align="center">
  <strong>How much Codex usage do you have left?</strong><br>
  Track your 5-hour and weekly limits on Mac. Set a daily budget and see how much you can use before your weekly reset.
</p>
<p align="center">
  <a href="#quick-start">Build &amp; run</a> ·
  <a href="https://github.com/Anywhere-Music-Player/CodexLimits/releases/latest">Latest release</a> ·
  <a href="https://github.com/Anywhere-Music-Player/CodexLimits/issues">Report an issue</a> ·
  <a href="LICENSE">MIT license</a>
</p>

## 📊 How much can I still use today?

**Available today** tells you how much more you can spend while keeping your daily target for the days after today. It already includes your weekly reserve. Set **Daily budget** with the slider from 1% to 100% in one-point steps. The default is **13%**.

The daily meter shows the remaining share of your preferred budget. Hatching marks the portion unavailable under the weekly plan. The vertical tick shows the planned remaining amount when the meter is yellow, orange or red. It disappears when the meter turns green. The green state uses the same configurable color as a weekly balance above 80%.

**12% · +6.1%** means 12% remains today, of which 6.1% can be used immediately while staying within the dashed plan. The second number is rounded down to tenths and hidden for incomplete readings, warnings and reserve use.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetWarning-Dark.png">
    <img src="Docs/Images/BudgetWarning-Light.png" width="336" alt="At 19:37, the daily target will last until about 20:37 at the current pace. There are 5 points available including the reserve.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetReserve-Dark.png">
    <img src="Docs/Images/BudgetReserve-Light.png" width="336" alt="At 21:27, spending has reached 15% against a 13% target. One more point is available before the 16% ceiling.">
  </picture>
</p>
<p align="center"><sub>26.12.6 · Sample data · Full-size HEIC · Before the target (<a href="Docs/Images/BudgetWarning-Light.heic">Light</a> · <a href="Docs/Images/BudgetWarning-Dark.heic">Dark</a>) · Using the reserve (<a href="Docs/Images/BudgetReserve-Light.heic">Light</a> · <a href="Docs/Images/BudgetReserve-Dark.heic">Dark</a>)</sub></p>

- **At 19:37**, the app has recorded 11 points of spending. At 2 percentage points per hour, the remaining 2 points of the daily target would last until **20:37**. The weekly balance is 57%. Keeping 13% for each of the next four days sets aside 52%, leaving **5%** available today.
- **At 21:27**, the meter reads **15% / 16% (+1%)**. You’ve used 2 points of the reserve and can still spend **1 point**. The ceiling stays at 16% even if you go over it.

The chart expands below zero when you reach your daily target. Orange shows reserve use. Red below zero shows a shortfall. The dashed line follows an even pace to local midnight. **Current pace** uses up to the last hour of readings. A full weekly reset starts a fresh daily budget and pace calculation. **Used since reset** counts only the new cycle, while **Daily usage** keeps the entire calendar day. On a reset day, the lower gray bar shows usage before the reset and the upper colored bar shows usage since the reset. Each bar has its own percentage. Hover over the column for the reset time and total.

Click **Budget details** to expand or collapse the forecasts in place. The menu remembers your choice across launches. The expanded section shows the pace needed to reach midnight, the time your daily target runs out, the amount reserved for later and the scheduled reset time.

**Projected at reset** uses your average spending since the start of this weekly cycle. A positive value estimates how much will be left. A negative value estimates the shortfall if you keep that pace. For example, you can still have **1%** available today under your plan while your weekly average points to a **13.69%** shortfall at reset. The forecast needs at least ten minutes of cycle history.

If tracking starts after midnight, **Since** shows when measurements began. **≤** and **≥** mark bounds on figures that depend on missing readings. **Available today** uses the live weekly balance and does not require a midnight reading.

## 📅 Will your weekly limit last?

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetOnTrack-Dark.png">
    <img src="Docs/Images/BudgetOnTrack-Light.png" width="336" alt="With 53% left and 45% needed, the weekly reserve is +8%.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetShortfall-Dark.png">
    <img src="Docs/Images/BudgetShortfall-Light.png" width="336" alt="With 33% left and 45% needed, the weekly reserve is -12%.">
  </picture>
</p>
<p align="center"><sub>26.12.6 · Sample data · Full-size HEIC · Surplus (<a href="Docs/Images/BudgetOnTrack-Light.heic">Light</a> · <a href="Docs/Images/BudgetOnTrack-Dark.heic">Dark</a>) · Shortfall (<a href="Docs/Images/BudgetShortfall-Light.heic">Light</a> · <a href="Docs/Images/BudgetShortfall-Dark.heic">Dark</a>)</sub></p>

Both examples show noon on Thursday with a reset at midnight on Monday. You’ve used **7% of 13%** today. The remaining 6 points plus three more days at 13% bring the total needed to **45%**.

| Weekly allowance left | Weekly reserve | Available today |
| --- | --- | --- |
| 53% | +8% | 14% |
| 33% | -12% | 0% |

**Weekly reserve** is the balance after covering the unused part of today’s target and all future targets through reset. A partial final day counts only up to the reset time. If future days are already underfunded, **Daily from tomorrow** shows what you can spend each day if you stop now. In the second example, 33% over three days gives **11% per day**.

## ⏱️ Your limits at a glance

With the daily budget hidden, **86%** of the 5-hour allowance and **54%** of the weekly allowance remain. The timestamp tells you when CodexLimits last updated the numbers. If your account has only a weekly limit, you’ll see a single value.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/MenuBar-Dark.png">
    <img src="Docs/Images/MenuBar-Light.png" width="820" alt="Compact meters and remaining percentages with the last update time below">
  </picture>
</p>

### 🌐 Global resets

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/GlobalResets-Dark.png">
    <img src="Docs/Images/GlobalResets-Light.png" width="820" alt="CodexLimits menu with 86% and 54% remaining, a scheduled global reset and three recent reports from Codex Resets">
  </picture>
</p>

<p align="center"><sub>Demo · 19 December 2026, 15:20 in Kyiv. Native app views use sample data. The macOS menu layout and wallpaper are simulated.</sub></p>

When [Codex Resets](https://codex-resets.com/) reports a scheduled global reset, a red countdown appears next to your limits. The second line shows the deadline in your time zone. Automatic refresh and Refresh Now check the same public feed. A post that confirms one reset can also announce a second one with a future deadline. If CodexLimits observes an early refill, it clears the countdown even if the public announcement is still visible.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/MenuBarAnnouncement-Dark.png">
    <img src="Docs/Images/MenuBarAnnouncement-Light.png" width="820" alt="A global reset is due in about 11 hours, by 02:00 on 20 December">
  </picture>
</p>

To spend the remaining weekly balance by a public deadline, check **Global resets → Plan until this reset**. This optional forecast replaces the daily meter and chart until that deadline, even across midnight. It uses the start of today or the most recent refill today as its baseline. The plus value is part of your remaining balance. The menu shows the hourly pace needed to use it all and the amount you would leave unused at your current pace.

A global reset is an announcement, not a guaranteed account refill. Your regular budget returns when you uncheck the option, the announcement changes or disappears, the deadline passes, or a refill is detected. Your preferred daily budget and calendar history stay intact.

Open **Global resets** to see the announcement, its source and up to three recent regular resets. The times show when each report was published. Your own limits may refresh at a different time. Forecasts and personal reset credits never trigger the red countdown.

## ⏳ Personal reset credits

Open the menu to see how many resets you have available and when they expire. **Settings → General** shows the full local timestamps. CodexLimits never redeems a credit.

<details>
<summary>📅 See exact expiration times in General</summary>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/General-Dark.png">
    <img src="Docs/Images/General-Light.png" width="820" alt="General settings showing three available credits with expiration dates in Kyiv time, launch at login and refresh intervals">
  </picture>
</p>

</details>

An orange reminder highlights the next reset credit to expire. Hourglasses mark every credit expiring within 24 hours.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PersonalResets-Dark.png">
    <img src="Docs/Images/PersonalResets-Light.png" width="720" alt="Three available resets. Hourglasses mark the two that expire within 24 hours, in about 6 and 14 hours.">
  </picture>
</p>

The menu bar highlights the **next credit to expire**. The countdown switches from approximate hours to minutes in the final hour. When the credit expires or a refresh shows it was used, the reminder moves to the next eligible credit. A count without an expiration time cannot trigger a reminder.

### 🔍 Two countdowns, two different events

<table>
  <tr><th>Personal credit expires</th><th>Global reset announced</th></tr>
  <tr>
    <td><p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/ExpiryDetail-Dark.png">
    <img src="Docs/Images/ExpiryDetail-Light.png" width="400" alt="Orange reminder for a credit expiring at 21:20 today">
  </picture>
</p></td>
    <td><p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/AnnouncementDetail-Dark.png">
    <img src="Docs/Images/AnnouncementDetail-Light.png" width="400" alt="Red countdown to a global reset by 02:00 tomorrow">
  </picture>
</p></td>
  </tr>
</table>

Both can appear together. Here, one credit expires at **21:20** and the global reset is due by **02:00** the next day.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BothReminders-Dark.png">
    <img src="Docs/Images/BothReminders-Light.png" width="776" alt="Orange expiration reminder and red global countdown alongside the two remaining allowances">
  </picture>
</p>

## 🎛️ Make the menu bar yours

Click **30 days** beside **Daily usage** to open the local history directly. With the menu open, use **⌘R** to refresh, **⌘,** for Settings or **⌘Q** to quit.

In **Settings → Menu bar**, choose percentages, progress meters or both. Try different text sizes in the live preview. Adjust the colors under **Usage colors**.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/MenuBarSettings-Dark.png">
    <img src="Docs/Images/MenuBarSettings-Light.png" width="820" alt="Menu bar settings with a live preview, a 13% daily budget, reset reminders and text size controls">
  </picture>
</p>
<p align="center"><sub>26.12.6 · Full-size HEIC · <a href="Docs/Images/MenuBarSettings-Light.heic">Light</a> · <a href="Docs/Images/MenuBarSettings-Dark.heic">Dark</a></sub></p>

- **Show daily budget** is on by default. The stepper here and the menu slider share the same target.
- **Show upcoming reset** controls the red countdown and the announcement in the submenu. The history stays available either way.
- **Show resets expiring within 24 hours** controls the orange reminder independently. Both switches are on by default.

<details>
<summary>🎨 Customize usage colors for light and dark mode</summary>

Choose a color for each of the five remaining usage ranges. The sliders adjust hue, saturation and brightness across both palettes.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/UsageColors-Dark.png">
    <img src="Docs/Images/UsageColors-Light.png" width="820" alt="Usage colors with light and dark previews, five color ranges and shared adjustment sliders">
  </picture>
</p>

</details>

## 🖥️ Desktop widgets

Choose **Classic**, **Segments** or **Ring** in **Settings → Themes**. Preview each design in both sizes and appearances, then open **Edit Widgets** on your Mac and add a small or medium **CodexLimits** widget.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/Themes-Dark.png">
    <img src="Themes.png" width="820" alt="Themes settings with Classic, Segments and Ring widgets in medium and small sizes">
  </picture>
</p>

Keep the app running to refresh usage. Widgets read the latest saved values and show countdowns between updates. WidgetKit decides when to reload the timeline.

<a id="quick-start"></a>

## 🚀 Build and run

You’ll need a Mac with Xcode that supports the JSON project format (tested with Xcode 27.3), an Apple Developer team for signing and a local Codex runtime. Install the ChatGPT desktop app with its bundled Codex executable or put Codex CLI in `/opt/homebrew/bin` or `/usr/local/bin`. CodexLimits also recognizes the older Codex desktop app. It doesn’t download a runtime.

Download the [latest release source](https://github.com/Anywhere-Music-Player/CodexLimits/releases/latest) or clone the repository.

```sh
git clone https://github.com/Anywhere-Music-Player/CodexLimits.git
cd CodexLimits
open CodexLimits.xcodeproj
```

1. Select your team for the app and widget targets. Enable the same App Group, `group.com.buildsucceeded.codex-limits`, for both. Check the resolved macOS deployment target in Xcode.
2. Choose the **CodexLimits** scheme and **My Mac**, then press **⌘R**.
3. Open **Settings → Account → Sign in with browser**. Complete sign-in in your default browser, then check your limits in the menu bar.
4. In **General**, choose a refresh interval of **1, 2, 3 or 5 minutes**. **Launch at login** starts enabled. If macOS requests approval, follow the shortcut to Login Items.

<details>
<summary>📦 Install a signed build in /Applications</summary>

Once signing works, run [`Scripts/install-local.sh`](Scripts/install-local.sh) from the repository root with write access to `/Applications`. It builds and verifies the app and widget, quits the running copy, installs the new build and opens Settings. It saves the previous app under `~/Library/Application Support/CodexLimits/LocalBuildBackups` and restores it if launch verification fails.

</details>

## 🔐 Account and data

- **Sign-in.** The official Codex app-server handles the browser callback and token refresh. A dedicated `CODEX_HOME` in the app’s sandbox (`Application Support/CodexLimits/BrowserAuth`) keeps this login separate from ChatGPT and Codex CLI. Never share `auth.json`.
- **Usage.** [CodexAppServer.swift](CodexLimits/Usage/CodexAppServer.swift) calls `account/rateLimits/read` over local stdio. The optional `rateLimitResetCredits` field supplies the count and any available expiration details. Checking usage starts no agent turns or inference requests.
- **Daily budget.** While tracking is enabled, the app stores weekly usage readings and reset times locally. The daily usage chart shows today and the previous six calendar days. Green means below that day’s budget, yellow means the budget was met, and red means it was exceeded. Gray marks days with insufficient data. A dash means no data, and ≥ marks a partial total. Each new reading removes samples older than 50 hours. Settings > Daily usage shows a rolling 30-day history stored locally, including today. The opening balance is the weekly amount left at midnight or at the reset on a reset day. Missing readings are not counted as zero. Turning off Daily budget pauses recording. Signing in again clears this history.
- **Widgets.** The app saves `usage_snapshot.json` in the shared App Group. The widget can read usage and status without access to your credentials.
- **Public reports.** [PublicResets.swift](CodexLimits/App/PublicResets.swift) checks the [Codex Resets status feed](https://codex-resets.com/api/v1/status) alongside usage refreshes without sending account data. Opening the submenu loads [recent reports](https://codex-resets.com/api/v1/resets?limit=10&order=desc) on demand and caches them in memory.

## 🛠️ Development

The app lives in [CodexLimits](CodexLimits/), shared models and storage in [CodexLimitsShared](CodexLimitsShared/), and the WidgetKit extension in [CodexLimitsWidget](CodexLimitsWidget/).

| Check | Run from the repository root |
| --- | --- |
| Daily budgets, weekly forecasts, menu controls, resets and widgets | `Scripts/check-presentation.sh` |
| Offline app-server protocol, sign-in and persistence | `Scripts/check-browser-auth.sh` |
| Login item behavior without changing system settings | `Scripts/check-launch-at-login.sh` |
| Interactive browser sign-in and persistence in a separate sandbox | `Scripts/try-browser-login.sh` |

Set `CODEX_LIMITS_RENDER_DIR` to an output directory for settings and widget previews or `CODEX_LIMITS_MENU_RENDER_DIR` for menu bar samples when running the presentation checks.

Edit the [Icon Composer project](CodexLimits/codex-limits.icon/) to change the app icon. The [README image](Docs/Images/AppIcon.png) is the 256 × 256 PNG exported from the compiled macOS icon (`icon_128x128@2x.png` in the icon set).

Read the [contributor notes](AGENTS.md) before making changes. For bug reports, include reproduction steps, your Xcode version and the system details available in **Settings → About**.

Released under the [MIT License](LICENSE).

## 🔎 Local budget diagnostics

Run `/Applications/CodexLimits.app/Contents/MacOS/CodexLimits --budget-diagnostics` to print the last menu bar update as JSON. Check the process ID and timestamps for freshness. The report includes the last seven daily totals, budget, pace, color and guidance. It stays in local preferences and is cleared when no budget is available. The command prints `{}` if there is no report.

Run `/Applications/CodexLimits.app/Contents/MacOS/CodexLimits --reset-diagnostics` for the last public reset decision, schedule, setting and countdown text.

Below 20% of the daily budget, the indicator stays green with a checkmark. From 20% onward, a down arrow means **Using less** than planned and a yellow up arrow means **Using more**. A pace projected to exhaust the budget triggers an orange **Too fast** warning when usage is above plan and at least 25% of the budget is spent. At 75% spent, a fast pace triggers red even if earlier spending was low. Exhaustion is red.
