#!/bin/bash
# Build, verify and install a local Release, including upgrades from CodexLimits.
set -euo pipefail
bundle_id=com.buildsucceeded.codex-limits

verify_bundle() {
    local bundle=$1 expected=$2 actual
    [[ ! -L "$bundle" ]] || { echo "Refusing symlink: $bundle" >&2; return 1; }
    actual=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$bundle/Contents/Info.plist") || return 1
    [[ "$actual" == "$expected" ]] || { echo "Unexpected bundle ID: $bundle" >&2; return 1; }
    /usr/bin/codesign --verify --deep --strict "$bundle"
}

verify_product() {
    verify_bundle "$1" "$bundle_id" || return 1
    verify_bundle "$1/Contents/PlugIns/SwiftCodexLimitsWidgetExtension.appex" "$bundle_id.widget"
}

find_previous() {
    local candidate
    previous=""
    for candidate in "$applications/CodexLimits.app" "$destination"; do
        if [[ -e "$candidate" || -L "$candidate" ]]; then
            if [[ -n "$previous" ]]; then
                echo "Both $previous and $candidate exist. Resolve the duplicate before installing." >&2
                return 1
            fi
            previous=$candidate
        fi
    done
    if [[ -n "$previous" ]]; then
        verify_bundle "$previous" "$bundle_id"
    fi
}

launch_and_verify() {
    /usr/bin/pkill -x CodexLimitsWidgetExtension 2>/dev/null || true
    /usr/bin/pkill -x SwiftCodexLimitsWidgetExtension 2>/dev/null || true
    /usr/bin/open "$destination" && "$build_dir/app-control" verify &&
        /usr/bin/cmp "$product/Contents/MacOS/SwiftCodexLimits" "$destination/Contents/MacOS/SwiftCodexLimits" &&
        verify_product "$destination"
}

relaunch_previous() { /usr/bin/open "$1"; }

replace_app() {
    local staged=$1 backup="" backup_parent
    find_previous || return 1
    if [[ -n "$previous" ]]; then
        mkdir -p "$backup_root" || return 1
        backup_parent=$(mktemp -d "$backup_root/previous.XXXXXX") || return 1
        backup="$backup_parent/${previous##*/}"
    fi
    "$build_dir/app-control" stop || return 1
    if [[ -n "$backup" ]]; then
        mv "$previous" "$backup" || return 1
        echo "Previous app saved to: $backup"
    fi
    if mv "$staged" "$destination"; then
        if launch_and_verify; then return 0; fi
        echo "Launch or verification failed. Rolling back." >&2
        "$build_dir/app-control" stop || true
        mv "$destination" "$staged" || return 1
    fi
    if [[ -n "$backup" ]]; then
        mv "$backup" "$previous" || return 1
        relaunch_previous "$previous"
    fi
    return 1
}

# The installer checks source these functions with isolated fixture paths.
if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then return 0; fi
cd "$(dirname "$0")/.."
applications=/Applications
destination="$applications/SwiftCodexLimits.app"
backup_root="$HOME/Library/Application Support/CodexLimits/LocalBuildBackups"
find_previous
mkdir -p build
build_dir=$(mktemp -d "$PWD/build/swiftcodexlimits-install.XXXXXX")
staging_root=""
cleanup() {
    rm -rf "$build_dir"
    if [[ -n "$staging_root" ]]; then rm -rf "$staging_root"; fi
}
trap cleanup EXIT

cat > "$build_dir/AppControl.swift" <<'SWIFT'
import AppKit
import Foundation
let bundleID = "com.buildsucceeded.codex-limits"
if CommandLine.arguments[1] == "stop" {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    apps.forEach { _ = $0.terminate() }
    let deadline = Date().addingTimeInterval(10)
    while apps.contains(where: { !$0.isTerminated }) && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    for app in apps where !app.isTerminated { _ = app.forceTerminate() }
    let forceDeadline = Date().addingTimeInterval(3)
    while apps.contains(where: { !$0.isTerminated }) && Date() < forceDeadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    guard apps.allSatisfy(\.isTerminated) else { fputs("Could not stop SwiftCodexLimits.\n", stderr); exit(1) }
} else {
    let expected = URL(fileURLWithPath: "/Applications/SwiftCodexLimits.app").standardizedFileURL
    let deadline = Date().addingTimeInterval(10)
    while Date() < deadline {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first(where: {
            $0.bundleURL?.standardizedFileURL == expected && !$0.isTerminated
        }) {
            // Confirm the process stays alive beyond initial launch.
            RunLoop.current.run(until: Date().addingTimeInterval(3))
            guard !app.isTerminated else { fputs("SwiftCodexLimits exited after launch.\n", stderr); exit(1) }
            print("Running PID \(app.processIdentifier): \(expected.path)")
            exit(0)
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    fputs("SwiftCodexLimits did not start.\n", stderr)
    exit(1)
}
SWIFT
xcrun swiftc "$build_dir/AppControl.swift" -o "$build_dir/app-control"

echo "Building and signing SwiftCodexLimits…"
settings=(-project SwiftCodexLimits.xcodeproj -scheme SwiftCodexLimits -configuration Release
          -destination "platform=macOS,arch=$(uname -m)" CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES)
if ! xcodebuild "${settings[@]}" build > "$build_dir/build.log" 2>&1; then
    cat "$build_dir/build.log"
    exit 1
fi
products=$(xcodebuild "${settings[@]}" -showBuildSettings |
    awk -F ' = ' '/^ +TARGET_BUILD_DIR = / {if (!found++) print $2}')
[[ -n "$products" ]] || { echo "Missing build products directory." >&2; exit 1; }
product="$products/SwiftCodexLimits.app"
verify_product "$product"

# Stage on the destination volume before stopping the installed app.
staging_root=$(mktemp -d "$applications/.swiftcodexlimits-install.XXXXXX")
staged="$staging_root/SwiftCodexLimits.app"
/usr/bin/ditto "$product" "$staged"
verify_product "$staged"
replace_app "$staged"
/usr/bin/open -a "$destination" 'codex-limits://open-settings'
echo "Installed, signature verified, and launched: $destination"
