#!/bin/sh
# Run from any directory on macOS, with Xcode selected and root npm ci installed.
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
node ios/Tests/reference.mjs "$work/cases.json" samples/hannover-2026.lef samples/dkm-2026.lxf samples/world-champs-2026-beijing.wa.json ios/Tests/Parity/relay.wa.json
xcrun swiftc -O ios/Native/Model.swift ios/Native/LENEX/*.swift ios/Native/Aquatics/*.swift ios/Native/Schedule/*.swift ios/Native/Results/*.swift ios/Native/Events/*.swift ios/Domain/MeetEngine.swift ios/Tests/Parity/main.swift -o "$work/check"
"$work/check" "$work/cases.json"
