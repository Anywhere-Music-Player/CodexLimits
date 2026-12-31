<p align="center">
  <img src="Docs/Images/AppIcon.png" width="104" height="104" alt="SwiftCodexLimits app icon">
</p>
<h1 align="center">📊 SwiftCodexLimits</h1>
<p align="center">
  <strong>How much Codex usage do you have left?</strong><br>
  Track 5-hour and weekly Codex usage, daily budgets and resets in the macOS menu bar and desktop widgets.
</p>
<p align="center">
  <a href="#quick-start">Build &amp; run</a> ·
  <a href="https://github.com/Anywhere-Music-Player/SwiftCodexLimits/releases/latest">Latest release</a> ·
  <a href="https://github.com/Anywhere-Music-Player/SwiftCodexLimits/issues">Report an issue</a> ·
  <a href="LICENSE">MIT license</a>
</p>

## 📊 How much can I still use today?

Read **Available today** first. It shows what remains of today's plan. The left meter tracks your account limits. The right meter tracks your budget. Both count down.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetOnTrack-Dark.png">
    <img src="Docs/Images/BudgetOnTrack-Light.png" width="336" alt="A weekly balance of 54% leaves 9% in the daily plan and 19% in reserve">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetShortfall-Dark.png">
    <img src="Docs/Images/BudgetShortfall-Light.png" width="336" alt="With 24% left, the daily plan drops from 13% to 9.33%. After spending 4%, 5.33% remains.">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Preferred budget (<a href="Docs/Images/BudgetOnTrack-Light.heic">Light</a> · <a href="Docs/Images/BudgetOnTrack-Dark.heic">Dark</a>) · Adjusted budget (<a href="Docs/Images/BudgetShortfall-Light.heic">Light</a> · <a href="Docs/Images/BudgetShortfall-Dark.heic">Dark</a>)</sub></p>

Both examples show **4% used today** with two full days after today. The preferred budget is **13%**.

| What the menu shows | Left example | Right example |
| --- | ---: | ---: |
| Weekly balance at the start of today | 58% | 28% |
| Weekly balance now | 54% | 24% |
| Today's plan | 13% | 9.33% |
| Available today | **9%** | **5.33%** |
| Saved so far | 6.3 pp | 3.4 pp |

On the right, 28% divided across three days gives about 9.33% per day. After spending 4%, you have 5.33% left today. The crossed-out 13% stays saved as your preference. Hatching shows the unavailable part of the meter. A partial final day counts only until the scheduled weekly reset.

The menu bar shows the balance without adding the savings to it. The left example has 9 percentage points left, including 6.3 saved by spending less than the original plan. When a global reset plan uses the same balance as the weekly indicator, the menu bar shows that balance only once.

Click **Budget details** to open a second column on the right. The daily chart and history stay on the left. Both charts adapt to the available screen height.

**Forecast until reset** compares your preferred daily budget with the remaining weekly balance. Blue shows recorded usage. If your preference would exhaust the balance early, a dashed red line shows when, and green shows the daily plan that lasts until reset. Otherwise, the panel shows the weekly reserve at your preferred rate. The last partial day includes the reset time.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/Forecast-Dark.png">
    <img src="Docs/Images/Forecast-Light.png" width="626" alt="The daily chart beside a forecast showing an 11-point shortfall at 13% per day and a plan of 9.33% per day">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Weekly forecast (<a href="Docs/Images/Forecast-Light.heic">Light</a> · <a href="Docs/Images/Forecast-Dark.heic">Dark</a>)</sub></p>

Open **What if I use more today?** below the charts to preview how much you would borrow from later days. It works with Budget details open or closed. The menu remembers both disclosure states separately. The simulated amount never changes your budget or usage history.

In the menu bar, **10.49% (−2.3%)** means you have 10.49% left today and have spent 2.3 percentage points more than the dashed line allows so far. A plus means you have spent less. The difference disappears when it rounds to zero.

In the forecast above, **−3.67%** beside **Preferred daily budget** shows why today’s plan is 9.33% instead of 13%. Spending 13% each day would leave you 11 points short. **Stop now** previews tomorrow if you leave the remaining allowance unused.

<sub>26.12.8 · Examples use sample data. The app renders the charts, meters, pace indicators and settings. The surrounding menu layout and command rows are simulated. Times follow the local clock.</sub>

## 🚦 When should I slow down?

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetWarning-Dark.png">
    <img src="Docs/Images/BudgetWarning-Light.png" width="336" alt="At 19:30, 11% of 13% is used and 2% remains until midnight">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetReserve-Dark.png">
    <img src="Docs/Images/BudgetReserve-Light.png" width="336" alt="At 21:00, 15% is used against a 13% budget and 1% of reserve remains">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Pace warning (<a href="Docs/Images/BudgetWarning-Light.heic">Light</a> · <a href="Docs/Images/BudgetWarning-Dark.heic">Dark</a>) · Reserve (<a href="Docs/Images/BudgetReserve-Light.heic">Light</a> · <a href="Docs/Images/BudgetReserve-Dark.heic">Dark</a>)</sub></p>

- **19:30 · Slow down.** You have spent 11% of 13%. The remaining 2 points must last 4½ hours, so aim for about 0.44 percentage points per hour (pp/h).
- **21:00 · Using reserve.** You have spent 15% of 13%. The chart extends below zero. With 53% left and four more days at 13%, you can use **1% spare** before reducing a future day's plan.

The daily chart's dashed line follows an even pace. The solid line tracks what remains. **Spent less** and **Spent more** compare total spending so far with the daily plan. Orange warns of a fast pace. Red calls for slowing down or flags an exhausted budget. The meter's plan marker disappears when the budget is green.

The menu bar shows guidance above **Current / Target**. Both rates use percentage points per hour (pp/h). **Current** uses up to the last hour of observations and shows **…** until there are ten minutes of readings. **Target** divides the remaining budget by the hours left.

The current rate matches the color of the guidance. The slash and target stay neutral. **Measuring** means the app is still collecting readings. **Used up** means the available balance has reached zero.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PaceWait-Dark.png">
    <img src="Docs/Images/PaceWait-Light.png" width="336" alt="Measuring with an unknown current rate and a target of 7.82">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PaceMatch-Dark.png">
    <img src="Docs/Images/PaceMatch-Light.png" width="336" alt="On target with both rates at 7.82 points per hour">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Measuring (<a href="Docs/Images/PaceWait-Light.heic">Light</a> · <a href="Docs/Images/PaceWait-Dark.heic">Dark</a>) · On target (<a href="Docs/Images/PaceMatch-Light.heic">Light</a> · <a href="Docs/Images/PaceMatch-Dark.heic">Dark</a>)</sub></p>

With 86% left and a global reset in 11 hours, the target is **7.82 pp/h**. At **2.00**, you could use more before the reset. At **10.00**, you would run out early.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PaceFast-Dark.png">
    <img src="Docs/Images/PaceFast-Light.png" width="336" alt="Speed up with the current rate of 2.00 in red and a target of 7.82">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PaceSlow-Dark.png">
    <img src="Docs/Images/PaceSlow-Light.png" width="336" alt="Slow down with the current rate of 10.00 in red and a target of 7.82">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Speed up (<a href="Docs/Images/PaceFast-Light.heic">Light</a> · <a href="Docs/Images/PaceFast-Dark.heic">Dark</a>) · Slow down (<a href="Docs/Images/PaceSlow-Light.heic">Light</a> · <a href="Docs/Images/PaceSlow-Dark.heic">Dark</a>)</sub></p>

If tracking starts late, **Since** shows when it began. The symbols ≤ and ≥ mark bounds when readings are incomplete.

## 📅 What happened on a reset day?

A full refill restarts the daily budget and pace calculation. **Used since reset** counts only spending from the new cycle. **Daily usage** keeps the full calendar day, with separate bars for spending before and after the reset. For example, 2% before a refill and 14% after it give a daily total of 16%.

The top row shows the weekly balance at midnight or immediately after a reset. Green shows usage within the plan, yellow marks an exact match and red shows only the excess. Gray marks the earlier portion of a reset day or insufficient data. A dash means no reading. Hover for the precise breakdown behind the rounded labels.

Choose **30 days** beside **Daily usage**, or open **Settings → Daily usage**. The local history shows each day's opening balance, spending, plan and reset time. Average and peak use complete days only, excluding today.

<details>
<summary>📈 View a full month of sample usage</summary>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/DailyUsage-Dark.png">
    <img src="Docs/Images/DailyUsage-Light.png" width="630" alt="30 local days with a 12.21% daily average, a 20% peak and separate reset portions">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Daily usage (<a href="Docs/Images/DailyUsage-Light.heic">Light</a> · <a href="Docs/Images/DailyUsage-Dark.heic">Dark</a>)</sub></p>

</details>

## ⏱️ Your limits at a glance

With the daily budget hidden, **86%** of the 5-hour allowance and **54%** of the weekly allowance remain. The timestamp tells you when SwiftCodexLimits last updated the numbers. If your account has only a weekly limit, you’ll see a single value.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/MenuBar-Dark.png">
    <img src="Docs/Images/MenuBar-Light.png" width="820" alt="Compact meters and remaining percentages with the last update time below">
  </picture>
</p>

## 🌐 Plan until a global reset

A public announcement can arrive before your account's weekly reset. **Refresh Now** and automatic refresh both check [Codex Resets](https://codex-resets.com/). A red countdown shows the upcoming time in your time zone. Open **Global resets** to see the announcement, its source and up to three recent public reports.

With **Show daily budget** and **Show upcoming reset** enabled, **Plan until this reset** turns on automatically when a public deadline falls before your weekly reset and you have usage left. Uncheck it under **Global resets** to return to your daily budget. It stays off for that announcement through refreshes, even if the connection drops. You can turn it back on at any time.

The choice lasts only while SwiftCodexLimits is running. A new announcement or restarting the app starts a fresh plan if the deadline is still eligible.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/GlobalResets-Dark.png">
    <img src="Docs/Images/GlobalResets-Light.png" width="336" alt="The Global resets submenu with Plan until this reset selected">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/GlobalPlan-Dark.png">
    <img src="Docs/Images/GlobalPlan-Light.png" width="336" alt="86% left until 02:00, with 42 points within plan and 64% projected unused">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Global resets (<a href="Docs/Images/GlobalResets-Light.heic">Light</a> · <a href="Docs/Images/GlobalResets-Dark.heic">Dark</a>) · Active plan (<a href="Docs/Images/GlobalPlan-Light.heic">Light</a> · <a href="Docs/Images/GlobalPlan-Dark.heic">Dark</a>)</sub></p>

The gray dashed **Original** line distributes the opening balance evenly until the announced reset. The green dashed **Target** line starts at the current balance and reaches zero at that same time. While this plan is active, the menu narrows to one column. The **Budget details** button, forecast panel and spending preview disappear. When daily planning resumes, each panel returns to its previous open or closed state.

Here the plan runs from a refill at 01:00 until 02:00 the next morning. At 15:00, the original plan would have 44% left. The actual **86%** balance includes **42 percentage points saved**. To use all 86 points over the next 11 hours, the target is **7.82 pp/h**. At 2 pp/h, about **64%** would remain unused.

The arrow and forecast both compare the current and target rates. **Speed up** shows how much would remain unused. **Slow down** shows when the balance would run out, even if earlier savings put the balance above the gray line.

The plan starts at today's first reading or refill and can cross midnight. Turn it off to resume the regular daily budget. The app returns to that budget automatically when the announcement changes or disappears, the deadline passes or a refill is detected. Your preference and history stay intact.

**The announced time is an estimate.** Public report times can differ from your account's actual refill time. SwiftCodexLimits never counts a future refill as available usage.

## ⏳ Personal reset credits

Open the menu to see how many credits are available. The orange reminder counts down to the first expiration within 24 hours. An hourglass marks each credit in that window. If the service supplies only a count, SwiftCodexLimits cannot show an expiration reminder. The app never redeems credits.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PersonalResets-Dark.png">
    <img src="Docs/Images/PersonalResets-Light.png" width="365" alt="Three available reset credits, one expiring in about six hours, and commands with keyboard shortcuts">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Menu commands (<a href="Docs/Images/PersonalResets-Light.heic">Light</a> · <a href="Docs/Images/PersonalResets-Dark.heic">Dark</a>)</sub></p>

<details>
<summary>📅 See exact expiration times in Settings → General</summary>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/General-Dark.png">
    <img src="Docs/Images/General-Light.png" width="820" alt="Three personal reset credits, local expiration times, launch at login and automatic refresh">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · General settings (<a href="Docs/Images/General-Light.heic">Light</a> · <a href="Docs/Images/General-Dark.heic">Dark</a>)</sub></p>

</details>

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

With the menu open, use **⌘R** to refresh, **⌘,** for Settings or **⌘Q** to quit. During a refresh, the command changes to **Refreshing…** and blocks duplicate requests.

In **Settings → Menu bar**, choose percentages, progress meters or both. Preview the text size and enable the reminders you want.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/MenuBarSettings-Dark.png">
    <img src="Docs/Images/MenuBarSettings-Light.png" width="820" alt="Menu bar preview, daily budget, reset reminders and text size">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Menu bar settings (<a href="Docs/Images/MenuBarSettings-Light.heic">Light</a> · <a href="Docs/Images/MenuBarSettings-Dark.heic">Dark</a>)</sub></p>

- **Show daily budget** starts enabled at 13%. Set a preference from 1% to 100% in one-point steps here or in **Budget details**.
- **Show upcoming reset** controls the public announcement and countdown. The history remains available.
- **Show resets expiring within 24 hours** controls the personal credit reminder independently.

<details>
<summary>🎨 Customize usage colors for light and dark mode</summary>

Choose colors for five remaining balance ranges. The healthy color also applies to a green daily meter. Hue, saturation and brightness sliders adjust both palettes.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/UsageColors-Dark.png">
    <img src="Docs/Images/UsageColors-Light.png" width="820" alt="Light and dark previews, five color ranges and shared adjustment sliders">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Usage colors (<a href="Docs/Images/UsageColors-Light.heic">Light</a> · <a href="Docs/Images/UsageColors-Dark.heic">Dark</a>)</sub></p>

</details>

## 🖥️ Desktop widgets

Choose **Classic**, **Segments** or **Ring** in **Settings → Themes**. Preview both sizes, then open **Edit Widgets** on your Mac and add a small or medium **SwiftCodexLimits** widget.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/WidgetThemes-Dark.png">
    <img src="Docs/Images/WidgetThemes-Light.png" width="820" alt="Classic, Segments and Ring widgets in medium and small sizes">
  </picture>
</p>
<p align="center"><sub>Full-size HEIC · Widget themes (<a href="Docs/Images/WidgetThemes-Light.heic">Light</a> · <a href="Docs/Images/WidgetThemes-Dark.heic">Dark</a>)</sub></p>

Keep the app running to refresh usage. Widgets read the latest saved values and show countdowns between updates. WidgetKit decides when to reload the timeline.

<a id="quick-start"></a>

## 🚀 Build and run

The app and widget use English. You’ll need a Mac with Xcode that supports the JSON project format (tested with Xcode 27.3), an Apple Developer team for signing and a local Codex runtime. Install the ChatGPT desktop app with its bundled Codex executable or put Codex CLI in `/opt/homebrew/bin` or `/usr/local/bin`. SwiftCodexLimits also recognizes the older Codex desktop app. It doesn’t download a runtime.

Download the [latest release source](https://github.com/Anywhere-Music-Player/SwiftCodexLimits/releases/latest) or clone the repository.

```sh
git clone https://github.com/Anywhere-Music-Player/SwiftCodexLimits.git
cd SwiftCodexLimits
open SwiftCodexLimits.xcodeproj
```

1. Select your team for the app and widget targets. Enable the same App Group, `group.com.buildsucceeded.codex-limits`, for both. Check the resolved macOS deployment target in Xcode.
2. Choose the **SwiftCodexLimits** scheme and **My Mac**, then press **⌘R**.
3. Open **Settings → Account → Sign in with browser**. Complete sign-in in your default browser, then check your limits in the menu bar.
4. In **General**, choose a refresh interval of **1, 2, 3 or 5 minutes**. **Launch at login** starts enabled. If macOS requests approval, follow the shortcut to Login Items.

<details>
<summary>📦 Install a signed build in /Applications</summary>

**Upgrading from CodexLimits?** The installer moves the old app to a backup and installs `/Applications/SwiftCodexLimits.app`. Your sign-in, settings, history and widget identity stay in place. If both app names exist in Applications, the installer stops so you can resolve the duplicate first.

Once signing works, run [`Scripts/install-local.sh`](Scripts/install-local.sh) from the repository root with write access to `/Applications`. It builds and verifies the app and widget, quits the running copy, installs the new build and opens Settings. It saves the previous app under `~/Library/Application Support/CodexLimits/LocalBuildBackups` and restores it if launch verification fails.

</details>

## 🔐 Account and data

- **Sign-in.** The official Codex app-server handles the browser callback and token refresh. A dedicated `CODEX_HOME` in the app’s sandbox (`Application Support/CodexLimits/BrowserAuth`) keeps this login separate from ChatGPT and Codex CLI. Never share `auth.json`.
- **Usage.** [CodexAppServer.swift](SwiftCodexLimits/Usage/CodexAppServer.swift) calls `account/rateLimits/read` over local stdio. The optional `rateLimitResetCredits` field supplies the count and any available expiration details. Checking usage starts no agent turns or inference requests.
- **Daily budget.** The app keeps detailed readings for up to 50 hours and daily totals for a rolling 30 days, including today. Each day retains its recorded plan. Turning off the budget pauses recording. Signing in again clears local history.
- **Widgets.** The app saves `usage_snapshot.json` in the shared App Group. The widget reads usage and status without credentials. The app watches for file changes instead of polling every second.
- **Public reports.** [PublicResets.swift](SwiftCodexLimits/App/PublicResets.swift) checks the [Codex Resets status feed](https://codex-resets.com/api/v1/status) alongside usage refreshes without sending account data. Opening the submenu loads [recent reports](https://codex-resets.com/api/v1/resets?limit=10&order=desc) on demand and caches them in memory.

## 🛠️ Development

See [Budget behavior and regression cases](Docs/Budget.md) for the formulas, reset boundaries and change log.

The app lives in [SwiftCodexLimits](SwiftCodexLimits/), shared models and storage in [SwiftCodexLimitsShared](SwiftCodexLimitsShared/), and the WidgetKit extension in [SwiftCodexLimitsWidget](SwiftCodexLimitsWidget/).

| Check | Run from the repository root |
| --- | --- |
| Daily budgets, weekly forecasts, menu controls, resets and widgets | `Scripts/check-presentation.sh` |
| Offline app-server protocol, sign-in and persistence | `Scripts/check-browser-auth.sh` |
| Login item behavior without changing system settings | `Scripts/check-launch-at-login.sh` |
| Local installation, upgrades and rollback with isolated fixtures | `Scripts/check-install.sh` |
| Interactive browser sign-in and persistence in a separate sandbox | `Scripts/try-browser-login.sh` |

Set `DAILY_RENDER_DIR` for sample budget charts, `CODEX_LIMITS_RENDER_DIR` to an output directory for settings and widget previews or `CODEX_LIMITS_MENU_RENDER_DIR` for menu bar samples when running the presentation checks.

Edit the [Icon Composer project](SwiftCodexLimits/codex-limits.icon/) to change the app icon. The [README image](Docs/Images/AppIcon.png) is the 256 × 256 PNG exported from the compiled macOS icon (`icon_128x128@2x.png` in the icon set).

Read the [contributor notes](AGENTS.md) before making changes. For bug reports, include reproduction steps, your Xcode version and the system details available in **Settings → About**.

## 🔎 Local budget diagnostics

Run `/Applications/SwiftCodexLimits.app/Contents/MacOS/SwiftCodexLimits --budget-diagnostics` to print the last menu bar update as JSON. Check the process ID and timestamps for freshness. The report includes the last seven daily totals, budget, pace, color and guidance. It stays in local preferences and is cleared when no budget is available. The command prints `{}` if there is no report.

Run `/Applications/SwiftCodexLimits.app/Contents/MacOS/SwiftCodexLimits --recent-readings` to inspect the last 20 accepted weekly readings, including usage percentages, reset deadlines and observed refill times in UTC. After a refill, late readings from the previous weekly window are ignored.

Run `/Applications/SwiftCodexLimits.app/Contents/MacOS/SwiftCodexLimits --reset-diagnostics` for the last public reset decision, schedule, setting and countdown text.

In regular daily mode, below 20% of the budget, the indicator stays green with a checkmark. From 20% onward, **Spent less** and **Spent more** compare usage with the plan. A pace projected to exhaust the budget triggers an orange **Too fast** warning when usage is above plan and at least 25% of the budget is spent. At 75% spent, a fast pace triggers red even if earlier spending was low. Exhaustion is red.

Released under the [MIT License](LICENSE).
