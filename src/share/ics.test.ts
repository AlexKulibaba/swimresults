import { describe, expect, it } from "vitest";
import { createShareCalendar, upcomingCalendarStarts } from "./ics";
import type { SharePayloadV1, ShareSwimV1 } from "./payload";

const now = new Date(2026, 10, 12, 8, 0);
const swim: ShareSwimV1 = {
  d: "2026-11-12", t: "08:05", n: "200m Schmetterling m", wk: 4, r: "Vorlauf", h: 2, l: 0, et: 66530,
};
const payload: SharePayloadV1 = { v: 1, m: "Herbst Cup", s: "Zoë Müller", k: "42", e: [swim] };

describe("share calendar", () => {
  it("uses CRLF, floating local starts, UTC stamps and a 15-minute duration", () => {
    const ics = createShareCalendar(payload, now);
    expect(ics.startsWith("BEGIN:VCALENDAR\r\nVERSION:2.0\r\n")).toBe(true);
    expect(ics.endsWith("END:VEVENT\r\nEND:VCALENDAR\r\n")).toBe(true);
    expect(ics.replace(/\r\n/g, "")).not.toMatch(/[\r\n]/);
    expect(ics).toContain("\r\nDTSTART:20261112T080500\r\nDURATION:PT15M\r\n");
    expect(ics).toMatch(/\r\nDTSTAMP:\d{8}T\d{6}Z\r\n/);
    expect(ics).toContain("SUMMARY:WK 4 200m Schmetterling m — Zoë Müller\r\n");
    expect(ics.replace(/\r\n /g, "")).toContain("DESCRIPTION:Herbst Cup\\nVorlauf\\nLauf 2\\nBahn 0\\nMeldezeit 01:06\\,53\r\n");
    const uid = ics.match(/^UID:.*$/m)?.[0];
    expect(uid).toBeDefined();
    expect(createShareCalendar(payload, new Date(now.getTime() + 1000)).match(/^UID:.*$/m)?.[0]).toBe(uid);
  });

  it("includes only timed future starts without a result or non-finish status", () => {
    const another = { ...swim, wk: undefined, t: "23:57" };
    const mixed = { ...payload, e: [swim, { ...swim, t: "07:59" }, { ...swim, t: undefined },
      { ...swim, q: "WDR" }, { ...swim, st: 66530 }, { ...swim, p: 1 }, another] };
    expect(upcomingCalendarStarts(mixed, now)).toEqual([swim, another]);
    const ics = createShareCalendar(mixed, now);
    expect(ics.match(/BEGIN:VEVENT/g)).toHaveLength(2);
    expect(ics).toContain("SUMMARY:200m Schmetterling m — Zoë Müller\r\n");
  });

  it("escapes text injection and folds long Unicode lines at 75 UTF-8 bytes", () => {
    const name = "Ä🏊".repeat(40);
    const ics = createShareCalendar({ ...payload, m: "Meet, Club; \\ Pool\r\nBEGIN:VEVENT", s: name }, now);
    for (const line of ics.split("\r\n")) expect(Buffer.byteLength(line)).toBeLessThanOrEqual(75);
    expect(ics).toContain("\r\n ");
    expect(ics.match(/^BEGIN:VEVENT$/gm)).toHaveLength(1);
    const unfolded = ics.replace(/\r\n /g, "");
    expect(unfolded).toContain(` — ${name}\r\n`);
    expect(unfolded).toContain("DESCRIPTION:Meet\\, Club\\; \\\\ Pool\\nBEGIN:VEVENT\\nVorlauf");
  });
});
