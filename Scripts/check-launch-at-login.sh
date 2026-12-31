#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
build_dir=$(mktemp -d "$PWD/build/swiftcodexlimits-login-checks.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
xcrun swiftc -target "$(uname -m)-apple-macosx14.0" -parse-as-library -swift-version 5 SwiftCodexLimits/App/LaunchAtLogin.swift Tests/LaunchAtLoginChecks.swift -o "$build_dir/checks"
"$build_dir/checks"
