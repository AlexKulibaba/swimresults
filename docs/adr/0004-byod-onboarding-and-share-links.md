---
status: proposed
---

# BYOD meet onboarding and zero-server start sharing

Under ADR 0001 and ADR 0002, Swimresults does not host, proxy, or republish meet files or regional live-timing data. To keep onboarding low-friction for both the first swimmer at a meet and the parents, coaches, or friends they invite, onboarding and sharing are split into two complementary client-side flows that never send meet or swimmer data to our server.

## Decision

1. **First-user meet import via iOS Share Extension & Open-In**:
   - Register an iOS Share Extension for `public.url` and LENEX file types (`.lxf`, `.lef`) so a user browsing a meet or results page in Safari (e.g. DKM, EasyWk, Splash, club sites) can tap **Share → SwimResults** to import the meet.
   - When given a webpage URL, the app fetches the page on-device, discovers linked LENEX files and/or the live-timing base URL, imports the meet locally, and attaches on-device live polling (ADR 0002).
   - Complement this with `.lxf`/`.lef` file association (1-tap **Open in SwimResults** from WhatsApp/Files/AirDrop) and an in-app paste/clipboard URL import shortcut.

2. **Swimmer-to-viewer sharing via zero-server `#fragment` Universal Links**:
   - A swimmer shares their starts as a Universal Link (`https://<host>/s#<compressed-payload>`) where the URL fragment carries:
     - a compact snapshot of that swimmer's starts (meet name, swimmer name, upcoming/completed swims),
     - the swimmer key to auto-follow, and
     - optionally, the original public LENEX / live-timing source URL (`meetUrl`) if the meet was imported from a URL (or a World Aquatics competition reference under ADR 0003).
   - Because browsers never transmit URL fragments to the server, our static `/s` endpoint only serves generic Open Graph metadata for rich WhatsApp/iMessage previews and static web assets; no swimmer or meet data ever reaches our server.
   - **If the recipient already has the iOS app**: the Universal Link opens SwimResults directly, fetches `meetUrl` on-device (unaffected by browser CORS) if the meet is not yet loaded, imports it, and auto-follows the swimmer.
   - **If the recipient does not have the app yet**: the web page renders the swimmer's starts immediately from the `#fragment` snapshot (working even when no `meetUrl` exists or browser CORS blocks direct fetching), offers a one-tap `.ics` calendar export for upcoming starts, and presents a clear CTA to install SwimResults for live updates and notifications.
   - Offer a pool-deck QR code for the same Universal Link and a rendered image share card alongside text as an alternative share format.

## Consequences

- Only one person (e.g. a swimmer or coach) needs to locate a regional meet in Safari; everyone they share with can import the meet, enable on-device live polling, and follow the swimmer in one flow.
- Our server remains strictly static for BYOD meets and never receives, logs, or redistributes personal data of swimmers (including minors).
- Web visitors without the app see a point-in-time snapshot rather than live-polling results, which naturally motivates installing the native app without breaking the initial share experience.
- Universal Link handoff across an App Store install may require an App Clip or a fallback "Copy link & open in app" button on `/s` so the `#fragment` payload is not lost on first launch.
