# World Aquatics on a phone: single-container replay

From the repository root (Docker with access to Docker Hub and npm):

```sh
docker build -t swimresults .
docker run -d --name swimresults -p 127.0.0.1:3000:3000 swimresults
curl -fsS http://127.0.0.1:3000/api/health
docker inspect -f '{{.State.Health.Status}}' swimresults
```

The image defaults to `WA_REPLAY=1`: the upstream is a loopback-only synthetic start list, discovery name **Replay Championships**, competition ID **5052**. This is not a Beijing result. `PORT` defaults to 3000 (keep this for the image health check); `WA_POLL_INTERVAL_MS` defaults to 15000. Use one replica: cache, subscribers and poller ownership are process-local.

## HTTPS from an iPhone

Point a hostname at the proxy host, permit the phone to reach it, and install a certificate trusted by iOS. For example, on that host use this Caddyfile with a domain you control (DNS and ports 80/443 must support certificate issuance):

```caddyfile
swim.example.org {
    reverse_proxy 127.0.0.1:3000 {
        flush_interval -1
    }
}
```

Terminate TLS at the proxy. Do not cache, compress or buffer `text/event-stream` at intervening proxies; allow idle timeouts longer than the 25-second heartbeat. Do not enter localhost on the phone.

1. In the app's library choose **Live-Wettkämpfe → Server**, enter `https://swim.example.org` (not `/api`), then **Verbinden → Replay Championships**. Open the schedule, women's 100m freestyle, heat 1. Note the lane and swimmer.
2. Run `docker kill --signal=USR2 swimresults` once. Stay on the same heat and observe provisional times. Repeat once and verify corrected results for the same swim. `docker logs swimresults` records UTC publication times. Record the time the change appears on a synchronized phone (target ≤20 seconds at 15-second polling). This measures publication to screen, not touchpad latency.
3. Restart the container to reset the replay. Repeat, disabling phone networking before publishing the correction. Check the last snapshot remains visible, the connection is marked stale, and the same heat catches up after reconnection. Confirm ordinary file import still works separately.
4. From macOS, `sh ios/Tests/live-replay.sh` also exercises the Swift LiveUpdates client and MeetEngine against a fresh container; advance once after each printed stage. `npm test -- server/worldAquaticsService.test.ts` checks equal upstream work with 1 and 100 service listeners and shutdown after unsubscribe. Neither test substitutes for a device run. Remove the container with `docker rm -f swimresults`.

## Verification record (synthetic only)

The Docker image built and served `/api/health`, discovery and the 5052 snapshot. At the default 15-second polling interval, the macOS probe using the app's `LiveUpdates` and `MeetEngine` applied start-list → provisional → official with the same heat ID. The provisional fixture was published at 18:32:55.292 UTC and applied at 18:33:10; the correction was published at 18:33:14.442 and applied at 18:33:25 (approximately 15 s and 11 s, client timestamps rounded to seconds). These are loopback publication-to-decoder measurements, not display measurements. Shared polling and Retry-After tests passed. The physical iPhone was unavailable: HTTPS discovery, selection retention, stale/reconnect behavior and publication-to-screen timing on device remain unchecked.

## Real-data gate

[ADR 0003](adr/0003-world-aquatics-results-polled-by-our-server.md) records written permission and the World Aquatics-only exception to ADR 0002. Before enabling real ingestion, the deployment owner must verify the permission covers this endpoint, audience, redistribution and polling cadence. Use the authorized upstream only (`WA_REPLAY=0`, `WA_UPSTREAM_BASE`); never accept client-supplied upstream URLs. The upstream CDN's 60-second cache also affects latency. Record the competition/heat, official result, observed cadence and delay separately from replay evidence. No physical-device latency or official Beijing comparison is claimed here.
