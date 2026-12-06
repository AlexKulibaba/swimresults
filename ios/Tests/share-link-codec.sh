#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
# Read the web test's fixed RFC 1951 fixture verbatim; do not generate a replacement.
fixture=$(sed -n 's/^const rawFixture = "\(z1\.[^"]*\)";$/\1/p' src/share/payload.test.ts)
test -n "$fixture"
xcrun swiftc ios/Native/Model.swift ios/Native/LENEX/*.swift ios/Native/Aquatics/*.swift ios/Native/Schedule/*.swift ios/Native/Results/*.swift ios/Native/Events/*.swift ios/Domain/MeetEngine.swift ios/Native/Live/MeetURLImporter.swift ios/Native/Live/ShareLinkCodec.swift ios/Tests/ShareLinkCodec/Probe.swift -o "$work/check"
"$work/check" "$fixture" "$work/swift-fragment"
node --input-type=module - "$work/swift-fragment" <<'JS'
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { inflateRawSync } from 'node:zlib';
const fragment = readFileSync(process.argv[2], 'utf8');
assert.match(fragment, /^z1\.[A-Za-z0-9_-]+$/);
assert.deepEqual(JSON.parse(inflateRawSync(Buffer.from(fragment.slice(3), 'base64url')).toString('utf8')), {
  v: 1, m: 'Frühjahr 🏊', s: 'Zoë Müller', k: '42', c: 'SC Süd', y: 2008,
  u: 'https://meet.example/starts.lxf', wa: 5052, g: '2026-11-12',
  e: [{ d: '2026-11-12', t: '08:05', n: '200m Schmetterling m', wk: 1,
    r: 'Vorlauf', h: 2, l: 0, et: 66000, st: 66530, q: 'DQ', p: 8 }],
});
console.log('Node raw DEFLATE decoded the Swift z1 fragment');
JS
