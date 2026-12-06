import { formatSwimTime } from "../ui/format";
import type { SharePayloadV1, ShareSwimV1 } from "./payload";

export function formatShareSwimTime(ms: number): string {
  return formatSwimTime(Math.round(ms / 10));
}

function scheduledStart(swim: ShareSwimV1): string | undefined {
  return swim.t === undefined ? undefined : `${swim.d}T${swim.t}`.replace(/[-:]/g, "") + "00";
}

export function upcomingCalendarStarts(payload: SharePayloadV1, now = new Date()): ShareSwimV1[] {
  // The snapshot has no timezone; compare floating start times to the viewer's wall clock.
  const localNow = new Date(now.getTime() - now.getTimezoneOffset() * 60_000);
  const cutoff = calendarTimestamp(localNow);
  return payload.e.filter((swim) => {
    const start = scheduledStart(swim);
    return start !== undefined && start >= cutoff && swim.st === undefined && swim.p === undefined && !swim.q;
  });
}

function calendarTimestamp(date: Date): string {
  return date.toISOString().slice(0, 19).replace(/[-:]/g, "");
}

function text(value: string): string {
  return value.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, "")
    .replace(/\\/g, "\\\\").replace(/\r\n|\r|\n/g, "\\n").replace(/[,;]/g, "\\$&");
}

function fold(line: string): string {
  const encoder = new TextEncoder();
  let count = 0;
  let folded = "";
  for (const char of line) {
    const size = encoder.encode(char).length;
    if (count + size > 75) {
      folded += "\r\n ";
      count = 1;
    }
    folded += char;
    count += size;
  }
  return folded;
}

function hashIdentity(identity: unknown[], seed = 0xcbf29ce484222325n): bigint {
  let hash = seed;
  for (const byte of new TextEncoder().encode(JSON.stringify(identity))) {
    hash = BigInt.asUintN(64, (hash ^ BigInt(byte)) * 0x100000001b3n);
  }
  return hash;
}

export function createShareCalendar(payload: SharePayloadV1, now = new Date()): string {
  const stamp = `${calendarTimestamp(now)}Z`;
  const lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//SwimResults//Starts//DE", "CALSCALE:GREGORIAN"];
  // Use snapshot order for duplicate UIDs, not the changing set of upcoming starts.
  const upcoming = new Set(upcomingCalendarStarts(payload, now));
  const seed = hashIdentity([payload.m, payload.k]);
  payload.e.forEach((swim, index) => {
    if (!upcoming.has(swim)) return;
    const uid = hashIdentity([swim.d, swim.t, swim.wk, swim.n, swim.r, swim.h, swim.l], seed).toString(16);
    const event = swim.wk === undefined ? swim.n : `WK ${swim.wk} ${swim.n}`;
    const description = [payload.m];
    if (swim.r) description.push(swim.r);
    if (swim.h !== undefined) description.push(`Lauf ${swim.h}`);
    if (swim.l !== undefined) description.push(`Bahn ${swim.l}`);
    if (swim.et !== undefined) description.push(`Meldezeit ${formatShareSwimTime(swim.et)}`);
    lines.push(
      "BEGIN:VEVENT",
      `UID:${uid}-${index}@swimresults`,
      `DTSTAMP:${stamp}`,
      `DTSTART:${scheduledStart(swim)}`,
      "DURATION:PT15M",
      `SUMMARY:${text(`${event} — ${payload.s}`)}`,
      `DESCRIPTION:${text(description.join("\n"))}`,
      "END:VEVENT",
    );
  });
  lines.push("END:VCALENDAR");
  return lines.map(fold).join("\r\n") + "\r\n";
}
