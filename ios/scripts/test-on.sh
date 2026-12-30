#!/bin/bash
# Runs the tests on the newest simulator whose name matches, and saves the screenshots.
# Usage: test-on.sh iPhone "Pro Max"   (after build-for-testing into $RUNNER_TEMP/build)
set -euo pipefail
family=$1 prefer=$2
id=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
best = [(tuple(map(int, runtime.split("iOS-")[1].split("-"))), d["name"], d["udid"])
        for runtime, devices in json.load(sys.stdin)["devices"].items() if "iOS-" in runtime
        for d in devices if d["name"].startswith(sys.argv[1]) and sys.argv[2] in d["name"]]
version, name, udid = max(best)
print(name, version, file=sys.stderr)
print(udid)' "$family" "$prefer")
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b > /dev/null
xcrun simctl status_bar "$id" override --time 9:41 --batteryState discharging --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
export TEST_RUNNER_SHOTS="$RUNNER_TEMP/shots/$family"
mkdir -p "$TEST_RUNNER_SHOTS"
log="$RUNNER_TEMP/$family.log"
status=0
xcodebuild test-without-building -xctestrun "$RUNNER_TEMP"/build/Build/Products/*.xctestrun -destination "id=$id" ${ONLY:-} > "$log" 2>&1 || status=$?
grep -E "error:|Test Case.*(passed|failed)|\*\* " "$log" || tail -60 "$log"
xcrun simctl shutdown "$id"
exit $status
