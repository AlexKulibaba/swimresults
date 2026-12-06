import { useState } from "react";
import { heatDetail, type HeatLane, type Meet, type MeetClock } from "../meet";
import { EntryRankDisplay } from "./EntryRankDisplay";
import { FollowedSwimmerMark, useIsFollowingSwimmer } from "./follows";
import {
  EMPTY_TIME,
  formatDay,
  formatDifference,
  formatEventName,
  formatReactionTime,
  formatSwimTime,
  roundLabel,
  statusCode,
  statusLabel,
} from "./format";
import { PlacementDisplay } from "./PlacementDisplay";
import { RelayTeamRow } from "./RelayTeamRow";
import { SplitGraph } from "./SplitGraph";

interface Props {
  meet: Meet;
  eventId: string;
  heatId: string;
  clock: MeetClock;
  onOpenEvent: (eventId: string) => void;
  onOpenHeat: (eventId: string, heatId: string) => void;
  onOpenSwim: (swimmerId: string, eventId: string) => void;
}

const heatStateLabels = {
  finished: "Beendet",
  running: "Läuft",
  scheduled: "Geplant",
} as const;

export type HeatLaneSort = "lane" | "time";

export function sortHeatLanes(lanes: HeatLane[], sort: HeatLaneSort, finished: boolean): HeatLane[] {
  if (sort === "lane") return lanes;
  return [...lanes].sort((a, b) => {
    const ta = finished ? (a.status === null ? a.swimTime : null) : a.entryTime;
    const tb = finished ? (b.status === null ? b.swimTime : null) : b.entryTime;
    if (ta !== null && tb !== null) return ta - tb || (a.lane ?? 99) - (b.lane ?? 99);
    if (ta !== null) return -1;
    if (tb !== null) return 1;
    // Both without a valid time: put non-status before status (DQ/DNS/WDR/DNF), then lane order.
    if (a.status === null && b.status !== null) return -1;
    if (a.status !== null && b.status === null) return 1;
    return (a.lane ?? 99) - (b.lane ?? 99);
  });
}

export function HeatDetailView({
  meet,
  eventId,
  heatId,
  clock,
  onOpenEvent,
  onOpenHeat,
  onOpenSwim,
}: Props) {
  const [sort, setSort] = useState<HeatLaneSort>("lane");
  const [showGraph, setShowGraph] = useState(false);
  const data = heatDetail(meet, eventId, heatId, clock);
  if (!data) return <p className="error">Lauf nicht gefunden.</p>;

  const { event, heat, prevHeat, nextHeat } = data;
  const finished = heat.state === "finished";
  const timeSortLabel = finished ? "Ergebnis" : "Meldezeit";
  const sortedLanes = sortHeatLanes(heat.lanes, sort, finished);
  const lanesWithSplits = finished ? heat.lanes.filter((l) => l.splits.length >= 2) : [];
  const fastestWithSplits = [...lanesWithSplits].sort(
    (a, b) => (a.swimTime ?? Number.MAX_SAFE_INTEGER) - (b.swimTime ?? Number.MAX_SAFE_INTEGER),
  );
  const initialGraphRefs = fastestWithSplits.slice(0, 3).map((l) => ({ swimmerId: l.swimmer.id, eventId: event.id }));
  const quickGraphRefs = lanesWithSplits.map((l) => ({
    ref: { swimmerId: l.swimmer.id, eventId: event.id },
    label: `B${l.lane ?? "–"} ${l.swimmer.lastName}`,
  }));

  return (
    <section className="stack">
      <header className="view-header">
        <div className="view-header__badges">
          <span className={`tag ${event.round === "FIN" ? "tag--live" : "tag--round"}`}>{roundLabel(event.round)}</span>
          <span className="view-header__kicker mono">WK {event.number}</span>
          <span className={`heat-state heat-state--${heat.state}`}>{heatStateLabels[heat.state]}</span>
        </div>
        <h1>
          {formatEventName(event.name)} · Lauf {heat.number} / {heat.heatCount}
        </h1>
        <p className="muted num">
          {formatDay(event.date)} · Abschnitt {event.session}
          {heat.daytime && ` · ca. ${heat.daytime} Uhr`}
        </p>
      </header>

      <div className="heat-nav">
        <button
          type="button"
          className="heat-nav__btn"
          disabled={!prevHeat}
          onClick={() => prevHeat && onOpenHeat(event.id, prevHeat.id)}
        >
          ← {prevHeat ? `Lauf ${prevHeat.number}` : "Erster Lauf"}
        </button>
        <button type="button" className="link heat-nav__all" onClick={() => onOpenEvent(event.id)}>
          Alle Läufe
        </button>
        <button
          type="button"
          className="heat-nav__btn"
          disabled={!nextHeat}
          onClick={() => nextHeat && onOpenHeat(event.id, nextHeat.id)}
        >
          {nextHeat ? `Lauf ${nextHeat.number}` : "Letzter Lauf"} →
        </button>
      </div>

      {showGraph && initialGraphRefs.length > 0 && (
        <SplitGraph
          key={`${event.id}:${heat.id}`}
          meet={meet}
          clock={clock}
          initialRefs={initialGraphRefs}
          quickRefs={quickGraphRefs}
          onClose={() => setShowGraph(false)}
        />
      )}

      {heat.teams && heat.teams.length > 0 ? (
        <ol className="lane-card relay-teams" key={heat.id} aria-label="Staffeln">
          {heat.teams.map((team) => <RelayTeamRow key={team.id} team={team} finished={finished} medals={event.awardsMedals} />)}
        </ol>
      ) : heat.lanes.length === 0 ? (
        <p className="muted">In diesem Lauf sind keine Bahnen belegt.</p>
      ) : (
        <div className="lane-card">
          <div className="lane-card__bar">
            <span className="lane-card__count num">
              {heat.lanes.length} {heat.lanes.length === 1 ? "Bahn" : "Bahnen"}
            </span>
            <div className="lane-card__controls">
              {lanesWithSplits.length > 0 && (
                <button
                  type="button"
                  aria-pressed={showGraph}
                  className={`btn-inline${showGraph ? " btn-inline--accent" : ""}`}
                  onClick={() => setShowGraph((v) => !v)}
                >
                  {showGraph ? "Grafik ausblenden" : "Split-Grafik"}
                </button>
              )}
              <div className="sort-seg" role="group" aria-label="Sortierung">
                <button
                  type="button"
                  aria-pressed={sort === "lane"}
                  className={`sort-seg__btn${sort === "lane" ? " sort-seg__btn--active" : ""}`}
                  onClick={() => setSort("lane")}
                >
                  Bahn
                </button>
                <button
                  type="button"
                  aria-pressed={sort === "time"}
                  className={`sort-seg__btn${sort === "time" ? " sort-seg__btn--active" : ""}`}
                  onClick={() => setSort("time")}
                >
                  {timeSortLabel}
                </button>
              </div>
            </div>
          </div>
          <ol className="lane-list lane-list--in-card">
            {sortedLanes.map((lane) => (
              <LaneRow
                key={`${lane.lane ?? "x"}-${lane.swimmer.id}`}
                lane={lane}
                finished={finished}
                awardsMedals={event.awardsMedals}
                onOpenSwim={
                  finished && (lane.swimTime !== null || lane.status !== null)
                    ? () => onOpenSwim(lane.swimmer.id, event.id)
                    : undefined
                }
              />
            ))}
          </ol>
        </div>
      )}
    </section>
  );
}

function LaneRow({
  lane,
  finished,
  awardsMedals,
  onOpenSwim,
}: {
  lane: HeatLane;
  finished: boolean;
  awardsMedals: boolean;
  onOpenSwim?: () => void;
}) {
  const isFollowing = useIsFollowingSwimmer();
  const followed = lane.status !== "WDR" && isFollowing(lane.swimmer);
  const entry = lane.entryTime !== null ? formatSwimTime(lane.entryTime) : EMPTY_TIME;
  const result = lane.status
    ? statusCode(lane.status)
    : lane.swimTime !== null
      ? formatSwimTime(lane.swimTime)
      : EMPTY_TIME;

  const content = (
    <>
      <div className="lane-row__lane mono">{lane.lane ?? "–"}</div>

      <div className="lane-row__main">
        <div className="lane-row__swimmer">
          <span className="lane-row__name">
            {lane.swimmer.lastName}, {lane.swimmer.firstName}
            {followed && <FollowedSwimmerMark />}
          </span>
          {lane.swimmer.jahrgang && <span className="lane-row__jg mono">{lane.swimmer.jahrgang}</span>}
        </div>
        <div className="lane-row__club">{lane.club}</div>

        <div className="lane-row__facts num">
          {finished && lane.places.length > 0 && (
            <PlacementDisplay places={lane.places} compact medals={awardsMedals} />
          )}
          {lane.entryRank && <EntryRankDisplay entryRank={lane.entryRank} compact />}
          {finished && lane.reactionTime !== null && (
            <span className="lane-row__fact">RT {formatReactionTime(lane.reactionTime)}</span>
          )}
          {finished && lane.differenceFromEntryTime !== null && (
            <span
              className={`lane-row__fact mono ${lane.differenceFromEntryTime < 0 ? "faster" : lane.differenceFromEntryTime > 0 ? "slower" : ""}`}
            >
              {formatDifference(lane.differenceFromEntryTime)}
            </span>
          )}
        </div>

        {finished && lane.splits.length > 0 && (
          <div className="lane-row__splits mono" aria-label="Zwischenzeiten">
            {lane.splits.map((split, index) => (
              <span key={split.to} className="lane-split">
                <span className="lane-split__dist">{split.to}m</span>
                <span className="lane-split__cum">{formatSwimTime(split.cumulative)}</span>
                {index > 0 && <span className="lane-split__seg">({formatSwimTime(split.segment)})</span>}
              </span>
            ))}
          </div>
        )}
      </div>

      <div className="lane-row__times mono">
        <div className="lane-row__entry" title="Meldezeit">
          {entry}
        </div>
        <div
          className={`lane-row__result${
            lane.status
              ? " swim-row__result--status"
              : finished && lane.swimTime !== null
                ? " swim-row__result--done"
                : " swim-row__result--empty"
          }`}
          title={lane.status ? statusLabel(lane.status) : "Ergebnis"}
        >
          {result}
        </div>
      </div>
    </>
  );

  return (
    <li className={`lane-row${onOpenSwim ? " lane-row--clickable" : ""}${followed ? " lane-row--followed" : ""}`}>
      {onOpenSwim ? (
        <button type="button" className="lane-row__trigger" onClick={onOpenSwim}>
          {content}
        </button>
      ) : (
        <div className="lane-row__trigger">{content}</div>
      )}
    </li>
  );
}
