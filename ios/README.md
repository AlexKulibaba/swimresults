# SwimResults for iOS

Open `SwimResults.xcodeproj` in Xcode and run the **SwimResults** scheme on an iOS 17+ simulator. For hardware, choose your development team. The app builds from Swift sources with Apple frameworks; no web view, JavaScript runtime, Node installation, or server is required for imported meets.

## Using the app

- Use **+** in **Mediathek** to import a LENEX `.lef`, zipped `.lxf`, or World Aquatics JSON snapshot from Files. The last valid meet is retained on-device and restored on launch. Tap **Mediathek** at the root of any meet tab to return to its card. Swipe the card to share the saved file or delete the meet.
- Use the native tabs **Meine Starts**, **Gefolgt**, **Zeitplan**, and **Suche**. Search for events, swimmers or clubs, follow them or set your own swimmer. Navigate from events to heats, lanes, completed swim details, comparisons and measured split gaps.
- Use Replay to view a meet at a simulated local time; before a result is known the native domain projections withhold it. Switch back to current time to leave replay.
- Live competitions require an explicitly configured compatible HTTPS World Aquatics endpoint (the API in `src/live/client.ts`). Open a competition from the library to download it. Revisions use SSE with conditional fetches, retaining the last usable snapshot when disconnected. See the [container and physical-device replay runbook](../docs/world-aquatics-container.md) for a synthetic end-to-end check.

## Implementation

`Shell/` handles application lifecycle, document picking, and storage. `Features/` contains the UIKit meet views. `Native/` contains the file-independent Swift meet model, Foundation XML and JSON converters, Apple Compression ZIP reader, schedules, rankings, heat states, split comparisons and live networking. `Domain/MeetEngine.swift` dispatches the native projections.

## Verification

From the repository root, with Xcode selected:

```sh
xcodebuild -project ios/SwimResults.xcodeproj -scheme SwimResults -destination 'generic/platform=iOS Simulator' build
npm ci                 # only needed for the TypeScript test oracle
ios/Tests/parity.sh
```

The parity script expects three local fixtures: `samples/hannover-2026.lef`, `samples/dkm-2026.lxf`, and `samples/world-champs-2026-beijing.wa.json` (a saved World Aquatics v1 snapshot). Raw fixtures are intentionally not versioned; see [`samples/README.md`](../samples/README.md).

To run the tab navigation UI smoke test, first import a sample meet with events into the target simulator, then run `LaunchTests.testMeetTabsKeepTheirNavigation`. For `LaunchTests.testSearchOffersProfileSetup`, import a sample meet with swimmers; the test overrides the saved profile for its launch. For `LaunchTests.testMyStartsExpandsAndOpensProfile`, also mark a swimmer with starts as your own using **Suche → Das bin ich**. For `LaunchTests.testFollowedResultsCanBeFilteredAndExpanded`, follow at least two other swimmers with results in the imported meet using **Suche → Folgen**. For `LaunchTests.testZeitplanDayFiltersCanBeCombinedAndReset`, use a meet spanning multiple days. For `LaunchTests.testSingleHeatFinalOpensDirectlyFromScheduleAndSearch`, use a meet whose first page of finals includes a single-heat final. For `LaunchTests.testHeatNavigationAndLaneSorting`, use a meet whose first event has heats with occupied lanes. For `LaunchTests.testSwimDetailOpensMeasuredComparison`, use a completed meet whose first heat has a timed result and another valid swim at the same distance and stroke.

The fixture suite compares full native import models plus selector outputs before, during and after three sample meets against the web implementation. It does not exercise every UI path or a real live server. `ios/Tests/reference.mjs` is test tooling only; it is never shipped or executed in the native app. After changing project structure, run `(cd ios && xcodegen generate)`.
