#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
xcrun swiftc -D DEBUG ios/Native/Model.swift ios/Native/LENEX/*.swift ios/Native/Aquatics/*.swift ios/Native/Schedule/*.swift ios/Native/Results/*.swift ios/Native/Events/*.swift ios/Domain/MeetEngine.swift ios/Native/Live/MeetURLImporter.swift ios/Shell/MeetLibrary.swift ios/Tests/MeetURLImporter/Probe.swift -o "$work/check"
node ios/Tests/MeetURLImporter/NetworkFixture.mjs "$work/check"
