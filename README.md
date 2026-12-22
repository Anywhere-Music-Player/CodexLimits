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

## 📊 Will today’s budget last until midnight?

Set **Daily budget** to the share of your weekly allowance you want to spend each day. The default is **13%**. Drag the slider from 1% to 100% in one-point steps. The menu bar shows how much you’ve used today, even if you go over budget.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/BudgetWarning-Dark.png">
    <img src="Docs/Images/BudgetWarning-Light.png" width="336" alt="At 19:37, the current pace would exhaust today’s budget at 20:37. The weekly reserve is still +2.64%.">
  </picture>
</p>
<p align="center"><sub>Sample data · Full-size HEIC · <a href="Docs/Images/BudgetWarning-Light.heic">Light</a> · <a href="Docs/Images/BudgetWarning-Dark.heic">Dark</a></sub></p>

**Too fast** means your current pace would use up today’s budget before midnight. In this example, you’ve used 11% of your 13% target by 19:37. At 2 percentage points per hour, the remaining 2 points would last until **20:37**. To reach midnight, slow down to **0.46 points per hour** or less.

**Weekly reserve** compares the allowance left with the cost of following your plan through the next reset. Here, 57% remains and the plan needs 54.36%. The **+2.64%** reserve covers the whole period. It assumes you return to your planned pace.

The chart follows your local calendar day. The solid line shows how much of today’s budget remains. The dashed line shows an even pace to midnight. **Current pace** uses up to the last hour of readings.

- **Yellow** means you may run out up to two hours early, **orange** means more than two and up to three hours early, and **red** means more than three hours early or an exhausted budget.
- Otherwise, the meter and chart follow the dashed plan. **Lime** indicates a large reserve, **green** means on track, and yellow or red indicates spending above plan.

If tracking starts after midnight, **Since** shows when measurements began. **≤** marks an upper bound because earlier spending may be missing. The target pace and forecast use the recorded balance, so they may be optimistic. An ellipsis means there are fewer than ten minutes of recent readings.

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
<p align="center"><sub>Full-size HEIC · Surplus (<a href="Docs/Images/BudgetOnTrack-Light.heic">Light</a> · <a href="Docs/Images/BudgetOnTrack-Dark.heic">Dark</a>) · Shortfall (<a href="Docs/Images/BudgetShortfall-Light.heic">Light</a> · <a href="Docs/Images/BudgetShortfall-Dark.heic">Dark</a>)</sub></p>

Both examples show noon on Thursday with a reset at midnight on Monday. You’ve used **7% of 13%** today. The remaining 6 points plus three more days at 13% bring the total needed to **45%**.

| Weekly allowance left | Weekly reserve | Even daily share | More today |
| --- | --- | --- | --- |
| 53% | +8% | 15% | 8% |
| 33% | -12% | 10% | 3% |

**More today** estimates how much you can still use if you spread the allowance evenly through your next weekly reset. It accounts for partial days and leaves your chosen target unchanged. **At average pace** projects when the allowance would run out at your average rate for this cycle.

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

When [Codex Resets](https://codex-resets.com/) reports a scheduled global reset, a red countdown appears next to your limits. The second line shows the deadline in your time zone. If CodexLimits observes an early refill, it clears the countdown even if the public announcement is still visible.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/MenuBarAnnouncement-Dark.png">
    <img src="Docs/Images/MenuBarAnnouncement-Light.png" width="820" alt="A global reset is due in about 11 hours, by 02:00 on 20 December">
  </picture>
</p>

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

In **Settings → Menu bar**, choose percentages, progress meters or both. Try different text sizes in the live preview. Adjust the colors under **Usage colors**.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/MenuBarSettings-Dark.png">
    <img src="Docs/Images/MenuBarSettings-Light.png" width="820" alt="Menu bar settings with a live preview, a 13% daily budget, reset reminders and text size controls">
  </picture>
</p>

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
- **Daily budget.** While tracking is enabled, the app stores weekly usage readings and reset times locally. Each new reading removes samples older than 50 hours. Signing in again clears this history.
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
