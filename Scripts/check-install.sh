#!/bin/bash
# Exercise replacement with isolated fixtures and no running app.
set -euo pipefail
source "$(dirname "$0")/install-local.sh"
fixtures=$(mktemp -d "${TMPDIR:-/tmp}/swiftcodexlimits-test.XXXXXX")
trap 'rm -rf "$fixtures"' EXIT
applications="$fixtures/Applications"
build_dir="$fixtures"
backup_root="$fixtures/Backups"
destination="$applications/SwiftCodexLimits.app"
legacy="$applications/CodexLimits.app"
staged="$fixtures/SwiftCodexLimits.app"
mkdir "$applications"
printf '#!/bin/bash\necho "$1" >> "$0.log"\n' > "$fixtures/app-control"
chmod +x "$fixtures/app-control"
verify_bundle() { [[ -f "$1/id" && "$(<"$1/id")" == "$2" ]]; }
launch_and_verify() { [[ "$(<"$destination/version")" != broken ]]; }
relaunch_previous() { echo "$1" > "$fixtures/relaunched"; }

stage_fixture() {
    mkdir -p "$staged"
    echo "$bundle_id" > "$staged/id"
    echo "$1" > "$staged/version"
}

stage_fixture first
replace_app "$staged"
[[ "$(<"$destination/version")" == first && ! -e "$backup_root" ]]
stage_fixture second
replace_app "$staged"
[[ "$(<"$destination/version")" == second ]]
grep -qx first "$backup_root"/previous.*/SwiftCodexLimits.app/version

mv "$destination" "$legacy"
stage_fixture broken
if replace_app "$staged"; then exit 1; fi
[[ ! -e "$destination" && "$(<"$legacy/version")" == second ]]
[[ "$(<"$fixtures/relaunched")" == "$legacy" ]]

stage_fixture upgraded
replace_app "$staged"
[[ ! -e "$legacy" && "$(<"$destination/version")" == upgraded ]]
grep -qx second "$backup_root"/previous.*/CodexLimits.app/version

stage_fixture untouched
mkdir "$legacy"
if replace_app "$staged"; then exit 1; fi
rmdir "$legacy"
echo other.bundle > "$destination/id"
if replace_app "$staged"; then exit 1; fi
[[ "$(<"$staged/version")" == untouched && "$(<"$destination/version")" == upgraded ]]
[[ $(grep -c stop "$fixtures/app-control.log") == 5 ]]
echo "Passed fresh install, repeat install, rollback, legacy upgrade, duplicate and bundle mismatch checks"
