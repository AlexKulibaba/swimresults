---
status: accepted
---

# World Aquatics results are polled once by our server and shared with every viewer

This is an exception to ADR 0002, and it covers World Aquatics competitions only. World Aquatics gave us written permission to fetch the results from its public API and redistribute them in the app. With that permission, the reason ADR 0002 keeps live data on the device does not apply, and device polling would cost the federation one request per phone. So our server runs one shared polling loop per competition, for as long as at least one viewer is watching. Phones fetch from our server, conditionally by ETag, after a change notification. The number of upstream requests is the same for one viewer as for a hundred.

## Consequences

- The upstream API sits behind a CDN that caches each response for 60 seconds and sends no ETag or Last-Modified. That cache, not our 15-second polling interval, sets how fresh the data can be: a result can reach a phone up to about 75 seconds after World Aquatics publishes it. Polling faster would only fetch the same cached copy.
- Live results are shown as provisional until World Aquatics marks the heat official.
- Live pages from local organizers (EasyWk and similar) still fall under ADR 0002.
