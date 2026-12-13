#!/usr/bin/env bash
# Prints the identifier of an available iPhone simulator on the most recent iOS runtime.
# The names of the simulators change with each version of Xcode: they are never written in the CI.
set -euo pipefail

xcrun simctl list devices available --json | python3 -c '
import json
import sys

devices = json.load(sys.stdin)["devices"]


def version(runtime):
    return [int(part) for part in runtime.split("iOS-")[-1].split("-") if part.isdigit()]


for runtime in sorted((name for name in devices if ".iOS-" in name), key=version, reverse=True):
    for device in devices[runtime]:
        if device["name"].startswith("iPhone"):
            print(device["udid"])
            sys.exit(0)

sys.exit("No iPhone simulator is available.")
'
