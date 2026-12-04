import { useMemo, useState } from "react";
import {
  eventsBySession,
  findSwimmer,
  type Meet,
  type MeetClock,
  type SessionEventSummary,
} from "../meet";
import { BookmarkIcon, useFollows } from "./follows";
import { formatDay, formatEventName, roundLabel } from "./format";

interface Props {
  meet: Meet;
  clock: MeetClock;
  onOpenEvent: (eventId: string) => void;
  onOpenHeat: (eventId: string, heatId: string) => void;
}

type StatusFilter = "all" | "open" | "finished";
type RoundFilter = "all" | "FIN" | "PRE";
type GenderFilter = "all" | "F" | "M";

const genderShort: Record<string, string> = {
  F: "w",
  M: "m",
  X: "mixed",
};

const strokeLabels: Record<string, string> = {
  FREE: "Freistil",
  BACK: "Rücken",
  BREAST: "Brust",
  FLY: "Schmetterling",
  MEDLEY: "Lagen",
};

export function EventsView({ meet, clock, onOpenEvent, onOpenHeat }: Props) {
  const { follows } = useFollows();
  const sessions = eventsBySession(meet, clock);

  const [sessionFilter, setSessionFilter] = useState<number | "all">("all");
  const [statusFilter, setStatusFilter] = useState<StatusFilter>("all");
  const [roundFilter, setRoundFilter] = useState<RoundFilter>("all");
  const [genderFilter, setGenderFilter] = useState<GenderFilter>("all");
  const [strokeFilter, setStrokeFilter] = useState<string>("all");
  const [onlyFollowed, setOnlyFollowed] = useState(false);

  const eventById = useMemo(() => new Map(meet.events.map((e) => [e.id, e])), [meet.events]);

  const { followedEventIds, followedSwimmersByEvent } = useMemo(() => {
    const followedEventIds = new Set<string>();
    const followedSwimmersByEvent = new Map<string, Set<string>>();
    const followedSwimmerIds = new Set(follows.swimmers.flatMap((key) => findSwimmer(meet, key)?.id ?? []));
    const meId = follows.me ? findSwimmer(meet, follows.me)?.id : undefined;
    const followedClubs = new Set(follows.clubs);

    for (const swim of meet.swims) {
      const directlyFollowed = followedSwimmerIds.has(swim.swimmerId);
      if (directlyFollowed || swim.swimmerId === meId || followedClubs.has(swim.club)) {
        followedEventIds.add(swim.eventId);
      }
      if (directlyFollowed && swim.swimmerId !== meId && swim.status !== "WDR") {
        const swimmers = followedSwimmersByEvent.get(swim.eventId) ?? new Set<string>();
        swimmers.add(swim.swimmerId);
        followedSwimmersByEvent.set(swim.eventId, swimmers);
      }
    }
    return { followedEventIds, followedSwimmersByEvent };
  }, [meet, follows]);

  const availableStrokes = useMemo(() => {
    const order = ["FREE", "BACK", "BREAST", "FLY", "MEDLEY"];
    const present = new Set(meet.events.map((e) => e.stroke));
    return order.filter((s) => present.has(s));
  }, [meet.events]);

  const hasFinals = useMemo(() => meet.events.some((e) => e.round === "FIN"), [meet.events]);
  const hasPrelims = useMemo(() => meet.events.some((e) => e.round === "PRE"), [meet.events]);
  const hasMultipleGenders = useMemo(() => {
    const genders = new Set(meet.events.map((e) => e.gender));
    return genders.has("F") && genders.has("M");
  }, [meet.events]);

  const filteredSessions = sessions
    .filter(({ session }) => sessionFilter === "all" || session.number === sessionFilter)
    .map(({ session, events }) => ({
      session,
      events: events.filter((event) => {
        if (statusFilter === "open" && event.state === "finished") return false;
        if (statusFilter === "finished" && event.state !== "finished") return false;
        if (roundFilter !== "all" && event.round !== roundFilter) return false;
        if (genderFilter !== "all" && event.gender !== genderFilter) return false;
        if (strokeFilter !== "all" && eventById.get(event.id)?.stroke !== strokeFilter) return false;
        if (onlyFollowed && !followedEventIds.has(event.id)) return false;
        return true;
      }),
    }))
    .filter(({ events }) => events.length > 0);

  const visibleCount = filteredSessions.reduce((sum, group) => sum + group.events.length, 0);
  const totalCount = meet.events.length;
  const hasActiveFilter =
    sessionFilter !== "all" ||
    statusFilter !== "all" ||
    roundFilter !== "all" ||
    genderFilter !== "all" ||
    strokeFilter !== "all" ||
    onlyFollowed;

  const resetFilters = () => {
    setSessionFilter("all");
    setStatusFilter("all");
    setRoundFilter("all");
    setGenderFilter("all");
    setStrokeFilter("all");
    setOnlyFollowed(false);
  };

  return (
    <section className="stack">
      <header className="view-header">
        <div className="wk-head">
          <h1>Wettkampffolge</h1>
          <span className="section__count num">
            {hasActiveFilter ? `${visibleCount} / ${totalCount}` : totalCount}
          </span>
        </div>
      </header>

      <div className="wk-filters" aria-label="Wettkämpfe filtern">
        {sessions.length > 1 && (
          <div className="filter-tabs" role="group" aria-label="Abschnitt">
            <button
              type="button"
              aria-pressed={sessionFilter === "all"}
              className={`filter-tab${sessionFilter === "all" ? " filter-tab--active" : ""}`}
              onClick={() => setSessionFilter("all")}
            >
              Alle Abschnitte
            </button>
            {sessions.map(({ session }) => {
              const active = sessionFilter === session.number;
              return (
                <button
                  key={session.number}
                  type="button"
                  aria-pressed={active}
                  className={`filter-tab${active ? " filter-tab--active" : ""}`}
                  onClick={() => setSessionFilter(active ? "all" : session.number)}
                >
                  Abschn. {session.number}
                </button>
              );
            })}
          </div>
        )}

        <div className="filter-tabs" role="group" aria-label="Status, Runde und Geschlecht">
          {followedEventIds.size > 0 && (
            <button
              type="button"
              aria-pressed={onlyFollowed}
              className={`filter-tab${onlyFollowed ? " filter-tab--active" : ""}`}
              onClick={() => setOnlyFollowed((v) => !v)}
            >
              Meine / Gefolgte <span className="filter-tab__count num">{followedEventIds.size}</span>
            </button>
          )}
          <button
            type="button"
            aria-pressed={statusFilter === "open"}
            className={`filter-tab${statusFilter === "open" ? " filter-tab--active" : ""}`}
            onClick={() => setStatusFilter((v) => (v === "open" ? "all" : "open"))}
          >
            Offen / Läuft
          </button>
          <button
            type="button"
            aria-pressed={statusFilter === "finished"}
            className={`filter-tab${statusFilter === "finished" ? " filter-tab--active" : ""}`}
            onClick={() => setStatusFilter((v) => (v === "finished" ? "all" : "finished"))}
          >
            Beendet
          </button>
          {hasFinals && (
            <button
              type="button"
              aria-pressed={roundFilter === "FIN"}
              className={`filter-tab${roundFilter === "FIN" ? " filter-tab--active" : ""}`}
              onClick={() => setRoundFilter((v) => (v === "FIN" ? "all" : "FIN"))}
            >
              Finals
            </button>
          )}
          {hasPrelims && (
            <button
              type="button"
              aria-pressed={roundFilter === "PRE"}
              className={`filter-tab${roundFilter === "PRE" ? " filter-tab--active" : ""}`}
              onClick={() => setRoundFilter((v) => (v === "PRE" ? "all" : "PRE"))}
            >
              Vorläufe
            </button>
          )}
          {hasMultipleGenders && (
            <>
              <button
                type="button"
                aria-pressed={genderFilter === "F"}
                className={`filter-tab${genderFilter === "F" ? " filter-tab--active" : ""}`}
                onClick={() => setGenderFilter((v) => (v === "F" ? "all" : "F"))}
              >
                Weiblich
              </button>
              <button
                type="button"
                aria-pressed={genderFilter === "M"}
                className={`filter-tab${genderFilter === "M" ? " filter-tab--active" : ""}`}
                onClick={() => setGenderFilter((v) => (v === "M" ? "all" : "M"))}
              >
                Männlich
              </button>
            </>
          )}
        </div>

        {availableStrokes.length > 1 && (
          <div className="filter-tabs" role="group" aria-label="Lage">
            {availableStrokes.map((stroke) => {
              const active = strokeFilter === stroke;
              return (
                <button
                  key={stroke}
                  type="button"
                  aria-pressed={active}
                  className={`filter-tab${active ? " filter-tab--active" : ""}`}
                  onClick={() => setStrokeFilter(active ? "all" : stroke)}
                >
                  {strokeLabels[stroke] ?? stroke}
                </button>
              );
            })}
            {hasActiveFilter && (
              <button type="button" className="filter-tab filter-tab--reset" onClick={resetFilters}>
                Zurücksetzen ×
              </button>
            )}
          </div>
        )}
      </div>

      {filteredSessions.length === 0 ? (
        <div className="wk-empty">
          <p className="muted">Keine Wettkämpfe entsprechen den aktuellen Filtern.</p>
          <button type="button" className="btn-inline btn-inline--accent" onClick={resetFilters}>
            Filter zurücksetzen
          </button>
        </div>
      ) : (
        filteredSessions.map(({ session, events }) => (
          <section key={session.number} className="session-block">
            <div className="session-block__head">
              <h2 className="session-block__title">Abschnitt {session.number}</h2>
              <span className="session-block__meta num">
                {formatDay(session.date)}
                {session.daytime && ` · ${session.daytime} Uhr`}
              </span>
            </div>

            <ol className="wk-list">
              {events.map((event) => (
                <EventRow
                  key={event.id}
                  event={event}
                  followedCount={followedSwimmersByEvent.get(event.id)?.size ?? 0}
                  onOpenEvent={onOpenEvent}
                  onOpenHeat={onOpenHeat}
                />
              ))}
            </ol>
          </section>
        ))
      )}
    </section>
  );
}

function EventRow({
  event,
  followedCount,
  onOpenEvent,
  onOpenHeat,
}: {
  event: SessionEventSummary;
  followedCount: number;
  onOpenEvent: (eventId: string) => void;
  onOpenHeat: (eventId: string, heatId: string) => void;
}) {
  const gender = genderShort[event.gender];
  const isFinal = event.round === "FIN";
  const isRunning = event.state === "running";
  const isFinished = event.state === "finished";

  return (
    <li className={`wk-row wk-row--${event.state}`}>
      <button type="button" className="wk-row__trigger" onClick={() => onOpenEvent(event.id)}>
        <span className="wk-row__num mono">WK {event.number}</span>
        <span className="wk-row__main">
          <span className="wk-row__name">
            {formatEventName(event.name)}
            {gender && !event.name.toLowerCase().includes("weiblich") && !event.name.toLowerCase().includes("männlich")
              ? ` (${gender})`
              : ""}
          </span>
          <span className="wk-row__sub">
            <span className={`tag tag--fixed ${isFinal ? "tag--live" : "tag--round"}`}>{roundLabel(event.round)}</span>
            {event.heats.length > 0 && (
              <span className="wk-row__heats num">
                {event.heats.length === 1 ? "1 Lauf" : `${event.heats.length} Läufe`}
              </span>
            )}
            {followedCount > 0 && (
              <span className="tag wk-row__followed">
                <BookmarkIcon />
                <span aria-hidden="true">{followedCount} gefolgt</span>
                <span className="visually-hidden">
                  {followedCount === 1 ? "1 gefolgter Schwimmer" : `${followedCount} gefolgte Schwimmer`}
                </span>
              </span>
            )}
          </span>
        </span>
        <span className="wk-row__meta">
          <span className="wk-row__time mono">{event.daytime ?? "--:--"}</span>
          {isRunning && <span className="tag tag--live">Läuft</span>}
          {isFinished && (
            event.hasResults ? (
              <span className="wk-row__results">Ergebnisse <span aria-hidden="true">›</span></span>
            ) : (
              <span className="wk-row__status">Beendet</span>
            )
          )}
        </span>
      </button>

      {isRunning && event.heats.length > 0 && (
        <div className="heat-cubes" aria-label={`Läufe in WK ${event.number}`}>
          {event.heats.map((heat) => (
            <button
              key={heat.id}
              type="button"
              className={`heat-cube heat-cube--${heat.state} mono`}
              title={`Lauf ${heat.number}${heat.daytime ? ` · ${heat.daytime}` : ""} (${
                heat.state === "finished" ? "beendet" : heat.state === "running" ? "läuft" : "geplant"
              })`}
              onClick={() => onOpenHeat(event.id, heat.id)}
            >
              {heat.number}
            </button>
          ))}
        </div>
      )}
    </li>
  );
}
