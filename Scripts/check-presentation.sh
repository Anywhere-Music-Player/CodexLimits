#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
build_dir=$(mktemp -d "$PWD/build/swiftcodexlimits-checks.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
bundle="$build_dir/PresentationChecks.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.buildsucceeded.codex-limits.presentation-checks</string>
<key>CFBundleExecutable</key><string>checks</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleShortVersionString</key><string>42.7.3</string>
<key>CFBundleVersion</key><string>123</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
xcrun xcstringstool compile --output-directory "$bundle/Contents/Resources" SwiftCodexLimits/Localizable.xcstrings
xcrun swiftc -target "$(uname -m)-apple-macosx14.0" -parse-as-library -swift-version 5 \
  -enable-upcoming-feature MemberImportVisibility \
  SwiftCodexLimitsShared/UsageModels.swift \
  SwiftCodexLimitsShared/CodexWidgetContentView.swift \
  SwiftCodexLimits/App/DailyBudget.swift SwiftCodexLimits/App/DailyBudgetView.swift \
  SwiftCodexLimits/App/BudgetForecast.swift \
  SwiftCodexLimits/App/AppState.swift \
  SwiftCodexLimits/App/PublicResets.swift \
  SwiftCodexLimits/App/PublicResetMenu.swift \
  SwiftCodexLimits/App/ResetExpiryReminder.swift \
  SwiftCodexLimits/App/AboutView.swift \
  SwiftCodexLimits/App/LaunchAtLogin.swift \
  SwiftCodexLimits/App/MenuBarController.swift \
  SwiftCodexLimits/App/SettingsView.swift \
  SwiftCodexLimits/App/SettingsWindowController.swift \
  SwiftCodexLimits/Usage/CodexUsageFetcher.swift \
  SwiftCodexLimits/Usage/CodexAppServer.swift \
  Tests/DailyBudgetChecks.swift Tests/PublicResetChecks.swift Tests/ResetExpiryChecks.swift Tests/PresentationChecks.swift -o "$bundle/Contents/MacOS/checks"
"$bundle/Contents/MacOS/checks"
