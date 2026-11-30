import { entryRank, type EntryRank } from "./entryRanks";
import type { Meet, MeetEvent, Place, Round, Swimmer, SwimRecord, SwimStatus } from "./model";
import { awardsMedals, eventIsOver, finalsOf, prelimOf } from "./rounds";

/** "YYYY-MM-DDTHH:MM" in the meet's local time. */
export type MeetClock = string;

/** Where a swim stands relative to the meet clock. */
export type SwimPhase = "done" | "next" | "later";

/** Entry-time-based qualification estimate for a possible final before its prelim has finished. */
export interface FinalQualificationEstimate {
  /** Number of lanes in this final (derived from lane count, defaulting to 8). */
  lanes: number;
  /** Lowest seed rank that advances to this final (e.g. 8 for A-Finale, 16 for B-Finale, 24 for C-Finale). */
  cutoffRank: number;
  /** Highest seed rank for this final tier (e.g. 1 for A-Finale, 9 for B-Finale, 17 for C-Finale). */
  minRank: number;
  /** Swimmer's overall seed rank in the prelim based on entry times (1-based); null if swimmer has no entry time. */
  seedRank: number | null;
  /** Approx. cutoff time (the entry time of the cutoffRank-th fastest seed in the prelim, hundredths of a second); null if no timed entries. */
  cutoffTime: number | null;
}

export interface ScheduledSwim {
  /** With the swimmer, identifies the swim, e.g. to open its detail. */
  eventId: string;
  /** The club the swim is started for. */
  club: string;
  session: number;
  eventNumber: number;
  eventName: string;
  round: Round;
  /** A final the swimmer may reach: listed until their prelim is over, without heat or lane. */
  ifQualified: boolean;
  /** Estimated seed rank and cutoff time for a possible final before its prelim is over. */
  qualificationEstimate?: FinalQualificationEstimate | null;
  /** ISO date of the session. */
  date: string;
  /** Scheduled start, "HH:MM"; null when the meet file has no time for it. */
  time: string | null;
  /** True when the time is the event's or session's start rather than the heat's. */
  timeApproximate: boolean;
  heatId: string | null;
  heat: number | null;
  heatCount: number;
  lane: number | null;
  status: SwimStatus | null;
  /** Meldezeit in hundredths of a second; null without one. */
  entryTime: number | null;
  /** Where the entry time ranks; null for finals and entries without a time. */
  entryRank: EntryRank | null;
  /** Hundredths of a second. */
  swimTime: number | null;
  /** Final placements in the meet's scoring groups; populated once the whole event is over. */
  places: Place[];
  /** True when podium medals are awarded in this round (false for prelims that feed into a final). */
  awardsMedals: boolean;
  phase: SwimPhase;
}

export interface SwimmerSchedule {
  swimmer: Swimmer;
  swims: ScheduledSwim[];
}

export function swimmerSchedule(meet: Meet, swimmerId: string, clock: MeetClock): SwimmerSchedule | null {
  const swimmer = meet.swimmers.find((candidate) => candidate.id === swimmerId);
  if (!swimmer) return null;
  return { swimmer, swims: scheduleOf(meet, swimmerId, clock).map(({ swim }) => swim) };
}

/** A scheduled swim with the event's position in its session, for ordering swims of different swimmers. */
export interface OrderedSwim {
  eventOrder: number;
  swim: ScheduledSwim;
}

/**
 * One swimmer's swims in start order, with their phase relative to the clock. Until a prelim is over, its finals
 * are listed as "if qualified" and the swimmer's actual final is not yet revealed.
 */
export function scheduleOf(meet: Meet, swimmerId: string, clock: MeetClock): OrderedSwim[] {
  const records = meet.swims.filter((swim) => swim.swimmerId === swimmerId);
  const swims: OrderedSwim[] = [];

  for (const record of records) {
    const event = meet.events.find((candidate) => candidate.id === record.eventId);
    if (!event) continue;

    if (event.round === "FIN") {
      const prelim = prelimOf(meet, event);
      if (prelim && !eventIsOver(meet, prelim, clock)) continue;
    }
    swims.push(...scheduled(meet, event, record, clock));

    if (event.round === "PRE" && record.status === null && !eventIsOver(meet, event, clock)) {
      for (const final of finalsOf(meet, event)) {
        swims.push(...scheduled(meet, final, record, clock, { ifQualified: true, prelimEvent: event }));
      }
    }
  }
  swims.sort(byStartOrder);

  const next = swims.find(({ swim }) => swim.phase === "later" && swim.status === null && !swim.ifQualified);
  if (next) next.swim.phase = "next";
  return swims;
}

/** Returns the 0-based final tier (0 = A-Finale/single, 1 = B-Finale, 2 = C-Finale, 3 = D-Finale). */
function finalTierIndex(eventName: string): number {
  const match = eventName.match(/\b([A-D])-?Finale\b|\bFinale\s+([A-D])\b/i);
  const letter = (match?.[1] ?? match?.[2])?.toUpperCase();
  if (letter === "B") return 1;
  if (letter === "C") return 2;
  if (letter === "D") return 3;
  return 0;
}

/** Estimates final cutoff time and swimmer's seed rank from the prelim's entry times (no future results leaked). */
function qualificationEstimateOf(
  meet: Meet,
  prelimEvent: MeetEvent,
  finalEvent: MeetEvent,
  prelimRecord: SwimRecord,
): FinalQualificationEstimate {
  // Determine lanes per final heat: use max lane count from the final (or prelim) heats, default 8.
  const finalLanes = meet.swims
    .filter((s) => s.eventId === finalEvent.id && s.lane !== null)
    .map((s) => s.lane!);
  const prelimLanes = meet.swims
    .filter((s) => s.eventId === prelimEvent.id && s.lane !== null)
    .map((s) => s.lane!);
  const maxLane = finalLanes.length > 0 ? Math.max(...finalLanes) : prelimLanes.length > 0 ? Math.max(...prelimLanes) : 8;
  const lanes = maxLane >= 10 ? 10 : maxLane >= 6 ? Math.min(maxLane, 8) : 8;

  const tier = finalTierIndex(finalEvent.name);
  const minRank = tier * lanes + 1;
  const cutoffRank = (tier + 1) * lanes;

  // All non-withdrawn timed entries in the prelim, sorted fastest first.
  const timedEntries = meet.swims
    .filter((s) => s.eventId === prelimEvent.id && s.entryTime !== null && s.status !== "WDR")
    .map((s) => s.entryTime!)
    .sort((a, b) => a - b);

  const seedRank =
    prelimRecord.entryTime !== null
      ? 1 + timedEntries.filter((t) => t < prelimRecord.entryTime!).length
      : null;

  const cutoffTime =
    timedEntries.length >= cutoffRank ? timedEntries[cutoffRank - 1]! : (timedEntries.at(-1) ?? null);

  return { lanes, cutoffRank, minRank, seedRank, cutoffTime };
}

/** The scheduled swim for a record; for a possible final, the record is the prelim and heat and lane are open. */
function scheduled(
  meet: Meet,
  event: MeetEvent,
  record: SwimRecord,
  clock: MeetClock,
  { ifQualified = false, prelimEvent }: { ifQualified?: boolean; prelimEvent?: MeetEvent } = {},
): OrderedSwim[] {
  const session = meet.sessions.find((candidate) => candidate.number === event.session);
  if (!session) return [];
  const heat = ifQualified ? event.heats[0] : event.heats.find((candidate) => candidate.id === record.heatId);
  const time = heat?.daytime ?? event.daytime ?? session.daytime;
  const started = startOf(session.date, time) < clock;
  // Before the start only a withdrawal can be known; results and other statuses come with the swim.
  const status = ifQualified ? null : started || record.status === "WDR" ? record.status : null;
  const qualificationEstimate =
    ifQualified && prelimEvent ? qualificationEstimateOf(meet, prelimEvent, event, record) : null;

  return [
    {
      eventOrder: event.order,
      swim: {
        eventId: event.id,
        club: record.club,
        session: session.number,
        eventNumber: event.number,
        eventName: event.name,
        round: event.round,
        ifQualified,
        qualificationEstimate,
        date: session.date,
        time,
        timeApproximate: time !== null && !heat?.daytime,
        heatId: ifQualified ? null : (heat?.id ?? null),
        heat: ifQualified ? null : (heat?.number ?? null),
        heatCount: event.heats.length,
        lane: ifQualified ? null : record.lane,
        status,
        entryTime: record.entryTime,
        entryRank: ifQualified ? null : entryRank(meet, record),
        swimTime: ifQualified || !started ? null : record.swimTime,
        places: !ifQualified && record.status === null && eventIsOver(meet, event, clock) ? record.places : [],
        awardsMedals: awardsMedals(meet, event),
        phase: started ? "done" : "later",
      },
    },
  ];
}

/** A scheduled swim together with whose it is, for lists covering several swimmers. */
export interface SwimmerSwim extends ScheduledSwim {
  swimmer: Swimmer;
}

/** The swims of several swimmers merged in start order; each swimmer keeps their own next swim. */
export function swimsOf(meet: Meet, swimmers: Swimmer[], clock: MeetClock): SwimmerSwim[] {
  return swimmers
    .flatMap((swimmer) =>
      scheduleOf(meet, swimmer.id, clock).map((ordered) => ({ ...ordered, swim: { ...ordered.swim, swimmer } })),
    )
    .sort(byStartOrder)
    .map(({ swim }) => swim);
}

export function byStartOrder(a: OrderedSwim, b: OrderedSwim): number {
  return (
    a.swim.date.localeCompare(b.swim.date) ||
    a.swim.session - b.swim.session ||
    a.eventOrder - b.eventOrder ||
    (a.swim.heat ?? 0) - (b.swim.heat ?? 0)
  );
}

/** When a swim is scheduled to start, comparable with a MeetClock. */
export function startOfSwim(meet: Meet, record: SwimRecord): MeetClock | null {
  const event = meet.events.find((candidate) => candidate.id === record.eventId);
  const session = meet.sessions.find((candidate) => candidate.number === event?.session);
  if (!event || !session) return null;
  const heat = event.heats.find((candidate) => candidate.id === record.heatId);
  return startOf(session.date, heat?.daytime ?? event.daytime ?? session.daytime);
}

/** Comparable with a MeetClock; a swim without a time counts from the start of its day. */
function startOf(date: string, time: string | null): MeetClock {
  return `${date}T${time ?? "00:00"}`;
}
