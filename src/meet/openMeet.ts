import { XMLParser } from "fast-xml-parser";
import { unzipSync } from "fflate";
import { relayLegStroke, type Heat, type Meet, type MeetEvent, type Place, type RelayRecord, type Session, type Split, type Swimmer, type SwimRecord } from "./model";
import { convertWorldAquaticsMeet, isWorldAquaticsSnapshot } from "./worldAquatics";

export type OpenMeetError = "not-a-lenex-meet";

export type OpenMeetResult = { ok: true; meet: Meet } | { ok: false; error: OpenMeetError };

const repeatedTags = ["MEET", "SESSION", "EVENT", "HEAT", "AGEGROUP", "RANKING", "CLUB", "ATHLETE", "ENTRY", "RESULT", "SPLIT", "RELAY", "RELAYPOSITION"];

const xmlParser = new XMLParser({
  ignoreAttributes: false,
  attributeNamePrefix: "",
  isArray: (tagName) => repeatedTags.includes(tagName),
});

/** Opens a meet file: a zipped LENEX `.lxf`, plain `.lef`, or a World Aquatics JSON snapshot. */
export function openMeet(bytes: Uint8Array): OpenMeetResult {
  try {
    return { ok: true, meet: readMeet(bytes) };
  } catch {
    return { ok: false, error: "not-a-lenex-meet" };
  }
}

// Shapes of the parsed LENEX XML, limited to what the meet model uses. Attributes are strings.
interface LenexSession {
  number: string;
  date: string;
  daytime?: string;
  EVENTS?: { EVENT: LenexEvent[] };
}

interface LenexEvent {
  eventid: string;
  number: string;
  order?: string;
  gender?: string;
  round?: string;
  daytime?: string;
  SWIMSTYLE: { name?: string; stroke: string; distance: string; relaycount?: string };
  HEATS?: { HEAT: { heatid: string; number: string; daytime?: string }[] };
  AGEGROUPS?: { AGEGROUP: { name?: string; RANKINGS?: { RANKING: { place: string; resultid: string }[] } }[] };
}

interface LenexClub {
  name: string;
  ATHLETES?: { ATHLETE: LenexAthlete[] };
  RELAYS?: { RELAY: LenexRelay[] };
}

interface LenexRelay {
  name?: string;
  number?: string;
  ENTRIES?: { ENTRY: LenexEntry[] };
  RESULTS?: { RESULT: LenexResult[] };
}

interface LenexEntry {
  eventid: string;
  heatid?: string;
  lane?: string;
  entrytime?: string;
  RELAYPOSITIONS?: { RELAYPOSITION: { number: string; athleteid?: string; reactiontime?: string }[] };
}

interface LenexAthlete {
  athleteid: string;
  firstname: string;
  lastname: string;
  birthdate?: string;
  license?: string;
  ENTRIES?: { ENTRY: LenexEntry[] };
  RESULTS?: { RESULT: LenexResult[] };
}

interface LenexResult extends LenexEntry {
  resultid: string;
  swimtime?: string;
  reactiontime?: string;
  status?: string;
  SPLITS?: { SPLIT: { distance: string; swimtime: string }[] };
}

/** Throws when the bytes don't contain a supported meet (LENEX or World Aquatics JSON). */
function readMeet(bytes: Uint8Array): Meet {
  if (!isZip(bytes)) {
    const text = new TextDecoder("utf-8").decode(bytes).trimStart();
    if (text.startsWith("{")) {
      const parsed: unknown = JSON.parse(text);
      if (isWorldAquaticsSnapshot(parsed)) return convertWorldAquaticsMeet(parsed);
      throw new Error("unsupported JSON meet format");
    }
  }
  const lef = isZip(bytes) ? firstLefInZip(bytes) : bytes;
  const xml = new TextDecoder("utf-8").decode(lef);
  const meet = xmlParser.parse(xml).LENEX?.MEETS?.MEET?.[0];
  const lenexSessions: LenexSession[] = meet?.SESSIONS?.SESSION ?? [];
  if (!meet || lenexSessions.length === 0) throw new Error("no LENEX meet with sessions");

  const sessions = lenexSessions.map(readSession);
  const days = sessions.map((session) => session.date).sort();
  const events = lenexSessions.flatMap(readEvents);
  const individualEventIds = new Set(events.filter((event) => !event.relayCount).map((event) => event.id));
  const relayEvents = new Map(events.filter((event) => event.relayCount).map((event) => [event.id, event]));
  const places = readPlaces(lenexSessions);
  const clubs: LenexClub[] = meet.CLUBS?.CLUB ?? [];
  const { swimmers, swimmerIdOf } = readSwimmers(clubs);

  return {
    summary: {
      name: meet.name,
      city: meet.city,
      course: meet.course,
      firstDay: days[0]!,
      lastDay: days[days.length - 1]!,
    },
    clubs: clubs.map((club) => ({ name: club.name })),
    swimmers,
    sessions,
    events,
    swims: clubs.flatMap((club) => readSwims(club, swimmerIdOf, individualEventIds, places)),
    relays: clubs.flatMap((club, index) => readRelays(club, index, swimmerIdOf, relayEvents, places)),
  };
}

function readSession(session: LenexSession): Session {
  return { number: Number(session.number), date: session.date, daytime: session.daytime ?? null };
}

function readEvents(session: LenexSession): MeetEvent[] {
  return (session.EVENTS?.EVENT ?? [])
    .filter((event) => event.SWIMSTYLE)
    .map((event) => ({
      id: event.eventid,
      number: Number(event.number),
      order: Number(event.order ?? event.number),
      session: Number(session.number),
      name: event.SWIMSTYLE.name ?? fallbackEventName(event),
      round: event.round ?? "TIM",
      gender: event.gender ?? "",
      stroke: event.SWIMSTYLE.stroke,
      distance: legDistance(event) * relayCount(event),
      ...(relayCount(event) > 1 ? { relayCount: relayCount(event) } : {}),
      daytime: event.daytime ?? null,
      heats: (event.HEATS?.HEAT ?? []).map(
        (heat): Heat => ({ id: heat.heatid, number: Number(heat.number), daytime: heat.daytime ?? null }),
      ),
    }));
}

const strokeNames: Record<string, string> = {
  FREE: "Freistil",
  BACK: "Rücken",
  BREAST: "Brust",
  FLY: "Schmetterling",
  MEDLEY: "Lagen",
};

const genderNames: Record<string, string> = { F: "weiblich", M: "männlich", X: "mixed" };

/** For files whose events have no name, e.g. "200m Brust weiblich". */
function fallbackEventName(event: LenexEvent): string {
  const { stroke } = event.SWIMSTYLE;
  const distance = legDistance(event);
  const gender = event.gender ? genderNames[event.gender] : undefined;
  const count = relayCount(event);
  return [`${count > 1 ? `${count}x` : ""}${distance}m`, strokeNames[stroke] ?? stroke, gender].filter(Boolean).join(" ");
}

function relayCount(event: LenexEvent): number {
  const count = Number(event.SWIMSTYLE.relaycount);
  return Number.isInteger(count) && count > 1 && count <= 16 ? count : 1;
}

function legDistance(event: LenexEvent): number {
  const distance = Number(event.SWIMSTYLE.distance);
  return Number.isInteger(distance) ? Math.min(Math.max(distance, 0), 1_000_000) : 0;
}

/**
 * One swimmer per person: athletes with the same license (e.g. entered for their club and a federation team) are
 * merged. Without a license, entries are never merged, since a shared name doesn't prove it's the same person.
 */
function readSwimmers(clubs: LenexClub[]): { swimmers: Swimmer[]; swimmerIdOf: Map<string, string> } {
  const swimmers: Swimmer[] = [];
  const byLicense = new Map<string, Swimmer>();
  const swimmerIdOf = new Map<string, string>();

  for (const club of clubs) {
    for (const athlete of club.ATHLETES?.ATHLETE ?? []) {
      const known = athlete.license ? byLicense.get(athlete.license) : undefined;
      if (known) {
        if (!known.clubs.includes(club.name)) known.clubs.push(club.name);
        swimmerIdOf.set(athlete.athleteid, known.id);
        continue;
      }

      const swimmer: Swimmer = {
        id: athlete.athleteid,
        firstName: athlete.firstname,
        lastName: athlete.lastname,
        jahrgang: athlete.birthdate ? Number(athlete.birthdate.slice(0, 4)) : null,
        clubs: [club.name],
        license: athlete.license || null,
      };
      swimmers.push(swimmer);
      if (swimmer.license) byLicense.set(swimmer.license, swimmer);
      swimmerIdOf.set(athlete.athleteid, swimmer.id);
    }
  }
  return { swimmers, swimmerIdOf };
}

/** Places by result id, from every event's scoring groups; non-positive places (e.g. disqualified) are left out. */
function readPlaces(sessions: LenexSession[]): Map<string, Place[]> {
  const places = new Map<string, Place[]>();
  for (const event of sessions.flatMap((session) => session.EVENTS?.EVENT ?? [])) {
    for (const group of event.AGEGROUPS?.AGEGROUP ?? []) {
      for (const ranking of group.RANKINGS?.RANKING ?? []) {
        const place = Number(ranking.place);
        if (place > 0) {
          places.set(ranking.resultid, [...(places.get(ranking.resultid) ?? []), { group: group.name ?? "Wertung", place }]);
        }
      }
    }
  }
  return places;
}

/** One swim per athlete and event; the result's heat and lane win over the entry's. */
function readSwims(
  club: LenexClub,
  swimmerIdOf: Map<string, string>,
  individualEventIds: Set<string>,
  places: Map<string, Place[]>,
): SwimRecord[] {
  return (club.ATHLETES?.ATHLETE ?? []).flatMap((athlete) => {
    const swimmerId = swimmerIdOf.get(athlete.athleteid) ?? athlete.athleteid;
    const swims = new Map<string, SwimRecord>();

    for (const entry of athlete.ENTRIES?.ENTRY ?? []) {
      swims.set(entry.eventid, {
        swimmerId,
        eventId: entry.eventid,
        club: club.name,
        heatId: entry.heatid ?? null,
        lane: entry.lane ? Number(entry.lane) : null,
        status: null,
        entryTime: entry.entrytime ? hundredths(entry.entrytime) : null,
        swimTime: null,
        reactionTime: null,
        splits: [],
        places: [],
      });
    }
    for (const result of athlete.RESULTS?.RESULT ?? []) {
      const entered = swims.get(result.eventid);
      swims.set(result.eventid, {
        swimmerId,
        eventId: result.eventid,
        club: club.name,
        heatId: result.heatid ?? entered?.heatId ?? null,
        lane: result.lane ? Number(result.lane) : (entered?.lane ?? null),
        status: result.status ?? null,
        entryTime: entered?.entryTime ?? null,
        swimTime: result.swimtime ? hundredths(result.swimtime) : null,
        reactionTime: result.reactiontime ? reactionHundredths(result.reactiontime) : null,
        splits: (result.SPLITS?.SPLIT ?? []).flatMap((split): Split[] => {
          const time = hundredths(split.swimtime);
          return time ? [{ distance: Number(split.distance), time }] : [];
        }),
        places: places.get(result.resultid) ?? [],
      });
    }

    return [...swims.values()].filter((swim) => individualEventIds.has(swim.eventId));
  });
}

function readRelays(
  club: LenexClub,
  clubIndex: number,
  swimmerIdOf: Map<string, string>,
  events: Map<string, MeetEvent>,
  places: Map<string, Place[]>,
): RelayRecord[] {
  return (club.RELAYS?.RELAY ?? []).flatMap((relay, index) => {
    const entries = new Map((relay.ENTRIES?.ENTRY ?? []).map((entry) => [entry.eventid, entry]));
    const results = new Map((relay.RESULTS?.RESULT ?? []).map((result) => [result.eventid, result]));
    return [...new Set([...entries.keys(), ...results.keys()])].flatMap((eventId) => {
      const event = events.get(eventId);
      if (!event?.relayCount) return [];
      const entry = entries.get(eventId);
      const result = results.get(eventId);
      const times = new Map<number, number>([[0, 0]]);
      for (const split of result?.SPLITS?.SPLIT ?? []) {
        const time = hundredths(split.swimtime);
        if (time) times.set(Number(split.distance), time);
      }
      const swimTime = result?.swimtime ? hundredths(result.swimtime) : null;
      if (swimTime) times.set(event.distance, swimTime);
      const positions = result?.RELAYPOSITIONS?.RELAYPOSITION ?? entry?.RELAYPOSITIONS?.RELAYPOSITION ?? [];
      const byNumber = new Map(positions.map((position) => [Number(position.number), position]));
      const legDistance = event.distance / event.relayCount;
      const legs = Array.from({ length: event.relayCount }, (_, leg) => {
        const number = leg + 1;
        const position = byNumber.get(number);
        const start = times.get(leg * legDistance);
        const finish = times.get(number * legDistance);
        const reaction = position?.reactiontime ?? (number === 1 ? result?.reactiontime : undefined);
        return {
          number,
          swimmerId: swimmerIdOf.get(position?.athleteid ?? "") ?? null,
          stroke: relayLegStroke(event.stroke, number),
          splitTime: start !== undefined && finish !== undefined && finish > start ? finish - start : null,
          reactionTime: reaction ? reactionHundredths(reaction) : null,
        };
      });
      const lane = result?.lane ?? entry?.lane;
      return [{
        id: `lenex-${clubIndex}-${index}`, eventId, club: club.name,
        name: relay.name || null, number: relay.number ? Number(relay.number) : null,
        heatId: result?.heatid ?? entry?.heatid ?? null,
        lane: lane ? Number(lane) : null, status: result?.status ?? null,
        entryTime: entry?.entrytime ? hundredths(entry.entrytime) : null, swimTime,
        places: places.get(result?.resultid ?? "") ?? [], legs,
      }];
    });
  });
}

/** "00:02:06.10" → 12610 */
function hundredths(time: string): number | null {
  const match = /^(\d+):(\d+):(\d+)\.(\d+)$/.exec(time);
  if (!match) return null;
  const [, h, m, s, cs] = match.map(Number) as [number, number, number, number, number];
  return ((h * 60 + m) * 60 + s) * 100 + cs;
}

/** "+61" → 61, "-3" → -3 */
function reactionHundredths(time: string): number | null {
  const value = Number(time);
  return Number.isFinite(value) ? value : null;
}

function isZip(bytes: Uint8Array): boolean {
  return bytes[0] === 0x50 && bytes[1] === 0x4b;
}

function firstLefInZip(bytes: Uint8Array): Uint8Array {
  const files = unzipSync(bytes, { filter: (file) => file.name.toLowerCase().endsWith(".lef") });
  const lef = Object.values(files)[0];
  if (!lef) throw new Error("no .lef file in the archive");
  return lef;
}
