#!/usr/bin/env bash
set -euo pipefail

# Pick an installed, available phone without binding CI to one simulator name.
simulator_id=$(xcrun simctl list devices available --json | python3 -c '
import json
import sys

def runtime_version(item):
    return tuple(int(segment) for segment in item[0].split(".iOS-")[-1].split("-"))

devices = json.load(sys.stdin)["devices"]
ios_runtimes = [(runtime, devices) for runtime, devices in devices.items() if ".iOS-" in runtime]
for _, runtime_devices in sorted(ios_runtimes, key=runtime_version, reverse=True):
    candidates = [device for device in runtime_devices if device["name"].startswith("iPhone")]
    if candidates:
        print(candidates[0]["udid"])
        break
else:
    sys.exit("No iPhone simulator is available. Install an iOS simulator runtime from Xcode.")
')

xcodebuild test \
    -project DeliveryLog.xcodeproj \
    -scheme DeliveryLog \
    -destination "platform=iOS Simulator,id=$simulator_id" \
    -derivedDataPath build/simulator \
    -parallel-testing-enabled NO
