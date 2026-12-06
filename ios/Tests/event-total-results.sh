#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
xcrun swiftc ios/Native/Model.swift ios/Native/Schedule/*.swift ios/Native/Results/*.swift ios/Native/Events/*.swift ios/Tests/EventTotalResults/Probe.swift -o "$work/check"
"$work/check"
