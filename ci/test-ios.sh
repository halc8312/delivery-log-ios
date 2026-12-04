#!/usr/bin/env bash
set -euo pipefail

# Pick an installed, available phone without binding CI to one simulator name.
simulator=$(xcrun simctl list devices available --json | python3 -c '
import json
import sys

def runtime_version(item):
    return tuple(int(segment) for segment in item[0].split(".iOS-")[-1].split("-"))

devices = json.load(sys.stdin)["devices"]
ios_runtimes = [(runtime, devices) for runtime, devices in devices.items() if ".iOS-" in runtime]
for runtime, runtime_devices in sorted(ios_runtimes, key=runtime_version, reverse=True):
    candidates = [device for device in runtime_devices if device["name"].startswith("iPhone")]
    if candidates:
        phone = candidates[0]
        print(phone["udid"], phone["deviceTypeIdentifier"], runtime)
        break
else:
    sys.exit("No iPhone simulator is available. Install an iOS simulator runtime from Xcode.")
')
read -r simulator_id device_type runtime <<< "$simulator"

if [[ "${DELIVERYLOG_RUN_UI_TESTS:-}" == 1 ]]; then
    simulator_id=$(xcrun simctl create 'DeliveryLog UI Tests' "$device_type" "$runtime")
    export TEST_RUNNER_DELIVERYLOG_FRESH_SIMULATOR=1
else
    set -- -skip-testing:DeliveryLogUITests "$@"
fi

xcodebuild test \
    -project DeliveryLog.xcodeproj \
    -scheme DeliveryLog \
    -destination "platform=iOS Simulator,id=$simulator_id" \
    -derivedDataPath build/simulator \
    -parallel-testing-enabled NO \
    "$@"
