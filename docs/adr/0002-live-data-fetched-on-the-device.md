---
status: accepted (short term, until an organizer agrees to something better); superseded in part by ADR 0003 for World Aquatics
---

# Live data is fetched on the user's device, never by us

Live timing pages carry swimmers' names, birth years and clubs (many of them minors), with no terms of use and no permission to reuse them, and the timing server does not allow web pages from other sites to read them. Rather than run a server that polls, proxies or stores live data, which would make us responsible for that personal data and risk systematic extraction from the organizer's database, the app polls the live pages itself from the user's device, inside a native app shell that isn't bound by the browser's cross-site rule, at the same rate as the organizer's own page and only while open. Live data never reaches anything we run, is kept only on that device, and is always shown as provisional (see ADR 0001 for meet files).

## Considered options

- **Organizer permission** (cross-site access enabled on their server, or EasyWk sending a second live feed to us): the long-term goal; replaces this ADR once an organizer agrees in writing.
- **Our own server scraping or proxying the live pages**: rejected; it makes us the controller of minors' data without a basis or permission. This also rules out recording live logs on any server of ours.
