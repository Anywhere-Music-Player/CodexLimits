#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
build_dir=$(mktemp -d "$PWD/build/swiftcodexlimits-browser-checks.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
xcrun swiftc -target "$(uname -m)-apple-macosx14.0" -parse-as-library -swift-version 5 \
  SwiftCodexLimitsShared/UsageModels.swift SwiftCodexLimits/Usage/CodexUsageFetcher.swift \
  SwiftCodexLimits/Usage/CodexAppServer.swift Tests/BrowserAuthChecks.swift -o "$build_dir/checks"
"$build_dir/checks" "$PWD/Tests/Fixtures/fake-app-server.py"
