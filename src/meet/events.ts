import type { Heat, HeatResultStatus, Meet, MeetEvent, Round, Session } from "./model";
import type { MeetClock } from "./schedule";
import { matchesEveryWord } from "./swimmers";

export type HeatState = "finished" | "running" | "scheduled";
export type EventState = "finished" | "running" | "scheduled";

export interface HeatProgressItem {
  id: string;
  number: number;
  daytime: string | null;
  state: HeatState;
  resultStatus: HeatResultStatus | null;
}

export interface SessionEventSummary {
  id: string;
  number: number;
  order: number;
  name: string;
  round: Round;
  gender: string;
  daytime: string | null;
  state: EventState;
  heats: HeatProgressItem[];
  finishedHeats: number;
  /** Whether a finished event has a result visible in its heat list. */
  hasResults: boolean;
}

export interface SessionEvents {
  session: Session;
  events: SessionEventSummary[];
}

export interface LiveMeetSnapshot {
  /** Currently running event & heat, if any. */
  running: {
    session: Session;
    event: SessionEventSummary;
    heat: HeatProgressItem;
  } | null;
  /** Next upcoming scheduled event & first scheduled heat (if nothing is running, or up next). */
  next: {
    session: Session;
    event: SessionEventSummary;
    heat: HeatProgressItem | null;
  } | null;
  /** Up to 4 relevant events for cold-start preview (running + upcoming, or first session events). */
  previewEvents: { session: Session; event: SessionEventSummary }[];
}

/** Finds what is currently running in the pool and what is coming up next at the given meet clock. */
export function liveMeetSnapshot(meet: Meet, clock: MeetClock): LiveMeetSnapshot {
  const sessions = eventsBySession(meet, clock);
  let running: LiveMeetSnapshot["running"] = null;
  let next: LiveMeetSnapshot["next"] = null;
  const previewEvents: LiveMeetSnapshot["previewEvents"] = [];

  for (const group of sessions) {
    for (const event of group.events) {
      if (!running && event.state === "running") {
        const runningHeat = event.heats.find((h) => h.state === "running") ?? event.heats[0];
        if (runningHeat) {
          running = { session: group.session, event, heat: runningHeat };
        }
      }
      if (!next && event.state === "scheduled") {
        next = {
          session: group.session,
          event,
          heat: event.heats.find((h) => h.state === "scheduled") ?? event.heats[0] ?? null,
        };
      }
      if ((event.state === "running" || event.state === "scheduled") && previewEvents.length < 4) {
        previewEvents.push({ session: group.session, event });
      }
    }
  }

  return { running, next, previewEvents };
}

/** Searches events by number ("WK 14", "14"), event name ("100m Brust"), or stroke/round. */
export function searchEvents(meet: Meet, query: string): MeetEvent[] {
  return meet.events
    .filter((event) => {
      const searchable = `WK ${event.number} WK${event.number} ${event.name} ${event.distance}m ${event.stroke}`;
      return matchesEveryWord(searchable, query);
    })
    .sort((a, b) => a.session - b.session || a.order - b.order || a.number - b.number);
}

interface HeatWindow {
  eventId: string;
  heat: Heat;
  start: MeetClock;
  /** Start of the next heat in the same session, or null for the last heat of a session. */
  nextStart: MeetClock | null;
}

/** Computes the HeatState for every heat in a single session relative to the meet clock. */
export function sessionHeatStates(meet: Meet, sessionNumber: number, clock: MeetClock): Map<string, HeatState> {
  const session = meet.sessions.find((candidate) => candidate.number === sessionNumber);
  if (!session) return new Map();

  const sessionEvents = meet.events
    .filter((event) => event.session === session.number)
    .sort((a, b) => a.order - b.order || a.number - b.number);

  const windows = buildSessionHeatWindows(session, sessionEvents);
  const stateByHeatId = new Map<string, HeatState>();
  for (const window of windows) {
    // Published live results finish a heat even if the schedule says the next one hasn't started.
    const state = window.heat.resultStatus ? "finished" : heatStateAt(window.start, window.nextStart, clock);
    stateByHeatId.set(window.heat.id, state);
  }
  return stateByHeatId;
}

/**
 * Lists all meet events grouped by session (Abschnitt) in schedule order, with per-heat and per-event state
 * derived from the meet clock.
 */
export function eventsBySession(meet: Meet, clock: MeetClock): SessionEvents[] {
  const heatsWithResults = new Set<string>();
  for (const swim of [...meet.swims, ...(meet.relays ?? [])]) {
    // Withdrawals can be known before the race and don't imply results were published.
    if (swim.heatId && (swim.swimTime !== null || (swim.status !== null && swim.status !== "WDR"))) {
      heatsWithResults.add(swim.heatId);
    }
  }
  const sessions = [...meet.sessions].sort(
    (a, b) => a.date.localeCompare(b.date) || a.number - b.number,
  );

  return sessions.map((session) => {
    const sessionEvents = meet.events
      .filter((event) => event.session === session.number)
      .sort((a, b) => a.order - b.order || a.number - b.number);

    const stateByHeatId = sessionHeatStates(meet, session.number, clock);

    const events: SessionEventSummary[] = sessionEvents.map((event) => {
      const heats: HeatProgressItem[] = [...event.heats]
        .sort((a, b) => a.number - b.number)
        .map((heat) => ({
          id: heat.id,
          number: heat.number,
          daytime: heat.daytime,
          state: stateByHeatId.get(heat.id) ?? "scheduled",
          resultStatus: heat.resultStatus ?? null,
        }));

      const finishedHeats = heats.filter((heat) => heat.state === "finished").length;
      const state = eventStateOf(session, event, heats, clock);

      return {
        id: event.id,
        number: event.number,
        order: event.order,
        name: event.name,
        round: event.round,
        gender: event.gender,
        daytime: heats[0]?.daytime ?? event.daytime ?? session.daytime,
        state,
        heats,
        finishedHeats,
        hasResults: state === "finished" && heats.some((heat) => heatsWithResults.has(heat.id)),
      };
    });

    return { session, events };
  });
}

function buildSessionHeatWindows(session: Session, events: MeetEvent[]): HeatWindow[] {
  const flat: { eventId: string; heat: Heat; start: MeetClock }[] = [];
  for (const event of events) {
    const sortedHeats = [...event.heats].sort((a, b) => a.number - b.number);
    for (const heat of sortedHeats) {
      const time = heat.daytime ?? event.daytime ?? session.daytime ?? "00:00";
      flat.push({ eventId: event.id, heat, start: `${session.date}T${time}` });
    }
  }

  return flat.map((entry, index) => {
    // Look ahead for the next heat that has a strictly later start time (in case heats share an event/session time).
    let nextStart: MeetClock | null = null;
    for (let next = index + 1; next < flat.length; next++) {
      const candidate = flat[next];
      if (candidate && candidate.start > entry.start) {
        nextStart = candidate.start;
        break;
      }
    }
    return { ...entry, nextStart };
  });
}

function heatStateAt(start: MeetClock, nextStart: MeetClock | null, clock: MeetClock): HeatState {
  if (clock < start) return "scheduled";
  if (nextStart !== null && clock < nextStart) return "running";
  // Last heat in a session: treat as running during its start minute, finished once clock passes it.
  if (nextStart === null && clock === start) return "running";
  return "finished";
}

function eventStateOf(
  session: Session,
  event: MeetEvent,
  heats: HeatProgressItem[],
  clock: MeetClock,
): EventState {
  if (heats.length === 0) {
    const start = `${session.date}T${event.daytime ?? session.daytime ?? "00:00"}`;
    if (clock < start) return "scheduled";
    if (clock === start) return "running";
    return "finished";
  }

  const anyRunning = heats.some((heat) => heat.state === "running");
  const allFinished = heats.every((heat) => heat.state === "finished");
  const anyFinished = heats.some((heat) => heat.state === "finished");

  if (allFinished) return "finished";
  if (anyRunning || anyFinished) return "running";
  return "scheduled";
}
