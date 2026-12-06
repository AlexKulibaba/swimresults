---
status: accepted
---

# Model relays as team results

Issue [#33](https://github.com/AlexKulibaba/swimresults/issues/33) adds relay events to the meet schedule without treating team results as individual swims.

## Decision

- A relay is a regular event and has the same sessions, heats, and result publication rules as an individual event. Its distance is the total race distance; its leg count distinguishes it from individual events of the same stroke and distance when matching rounds.
- A relay team has its own entry, lane, time, status, and places. Legs are ordered and may reference known swimmers, but are never individual swim records. Missing names or timing data stay unknown. A leg split is the duration of that leg, not the team's elapsed time.
- Both clients import LENEX relay entries and results and World Aquatics relay heats. LENEX leg durations come from consecutive leg boundaries in the team splits; World Aquatics supplies leg durations in `SubResults[].SubResultTime`.
- Show a compact team row in the heat and let users expand it to see the legs. Relay legs do not appear in swimmer schedules, profiles or Meine Starts. Follows do not mark relay teams. Individual entry ranks, swim comparisons, and split graphs exclude relays; team comparisons are out of scope.

## Consequences

Team times and places cannot accidentally contribute to individual rankings or comparisons. Older World Aquatics snapshots that omitted relay payloads still open, but must be fetched again to show relays.
