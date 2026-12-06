#!/bin/sh
# macOS: run against a fresh replay container, then advance both stages as prompted.
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
xcrun swiftc ios/Native/Model.swift ios/Native/LENEX/*.swift ios/Native/Aquatics/*.swift ios/Native/Schedule/*.swift ios/Native/Results/*.swift ios/Native/Events/*.swift ios/Domain/MeetEngine.swift ios/Native/Live/LiveUpdates.swift ios/Tests/LiveReplay/Probe.swift -o "$work/check"
"$work/check" "${1:-http://127.0.0.1:3000}"
