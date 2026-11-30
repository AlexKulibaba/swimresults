import { useState } from "react";
import { swimDetail, type Meet, type MeetClock } from "../meet";
import { EntryRankDisplay } from "./EntryRankDisplay";
import { formatDifference, formatReactionTime, formatSwimTime, roundLabel, statusLabel } from "./format";
import { PlacementDisplay } from "./PlacementDisplay";
import { SplitGraph } from "./SplitGraph";

interface Props {
  meet: Meet;
  swimmerId: string;
  eventId: string;
  clock: MeetClock;
  onOpenSwimmer: (swimmerId: string) => void;
  onCompare: () => void;
}

export function SwimDetailView({ meet, swimmerId, eventId, clock, onOpenSwimmer, onCompare }: Props) {
  const [showGraph, setShowGraph] = useState(false);
  const detail = swimDetail(meet, swimmerId, eventId, clock);
  if (!detail) return <p className="muted">Dieser Start hat zur gewählten Zeit noch nicht stattgefunden.</p>;
  const hasMultipleSplits = detail.splits.length >= 2;

  return (
    <section className="stack">
      <header>
        <button type="button" className="link swim__swimmer" onClick={() => onOpenSwimmer(detail.swimmer.id)}>
          {detail.swimmer.firstName} {detail.swimmer.lastName}
        </button>
        <h1>
          Wk {detail.eventNumber} · {detail.eventName}
        </h1>
        <p className="muted">{roundLabel(detail.round)}</p>
      </header>

      <div className="result">
        {detail.status ? (
          <span className="result__time swim__status">{statusLabel(detail.status)}</span>
        ) : (
          detail.swimTime !== null && <span className="result__time">{formatSwimTime(detail.swimTime)}</span>
        )}
        <span className="result__official">offiziell</span>
      </div>

      {detail.places.length > 0 && (
        <div className="places">
          <PlacementDisplay places={detail.places} medals={detail.awardsMedals} />
        </div>
      )}

      <dl className="swim__facts">
        {detail.entryTime !== null && (
          <div>
            <dt>Meldezeit</dt>
            <dd>{formatSwimTime(detail.entryTime)}</dd>
          </div>
        )}
        {detail.differenceFromEntryTime !== null && (
          <div>
            <dt>Differenz zur Meldezeit</dt>
            <dd className={detail.differenceFromEntryTime < 0 ? "faster" : "slower"}>
              {formatDifference(detail.differenceFromEntryTime)}
            </dd>
          </div>
        )}
        {detail.prelimTime !== null && (
          <div>
            <dt>Vorlaufzeit</dt>
            <dd>{formatSwimTime(detail.prelimTime)}</dd>
          </div>
        )}
        {detail.differenceFromPrelim !== null && (
          <div>
            <dt>Differenz zum Vorlauf</dt>
            <dd className={detail.differenceFromPrelim < 0 ? "faster" : "slower"}>
              {formatDifference(detail.differenceFromPrelim)}
            </dd>
          </div>
        )}
        {detail.entryRank && (
          <div>
            <dt>Melderang</dt>
            <dd>
              <EntryRankDisplay entryRank={detail.entryRank} compact />
            </dd>
          </div>
        )}
        {detail.reactionTime !== null && (
          <div>
            <dt>Reaktionszeit</dt>
            <dd>{formatReactionTime(detail.reactionTime)}</dd>
          </div>
        )}
      </dl>

      {detail.swimTime !== null && (
        <div className="actions">
          <button type="button" onClick={onCompare}>
            Mit anderem Start vergleichen
          </button>
          {hasMultipleSplits && (
            <button type="button" aria-pressed={showGraph} onClick={() => setShowGraph((v) => !v)}>
              {showGraph ? "Split-Grafik ausblenden" : "Split-Grafik"}
            </button>
          )}
        </div>
      )}

      {showGraph && hasMultipleSplits && (
        <SplitGraph
          key={`${swimmerId}:${eventId}`}
          meet={meet}
          clock={clock}
          initialRefs={[{ swimmerId, eventId }]}
          onClose={() => setShowGraph(false)}
        />
      )}

      {detail.splits.length > 0 && (
        <table className="splits">
          <thead>
            <tr>
              <th scope="col">Strecke</th>
              <th scope="col">Zwischenzeit</th>
              <th scope="col">Abschnitt</th>
            </tr>
          </thead>
          <tbody>
            {detail.splits.map((split) => (
              <tr key={split.to}>
                <th scope="row">
                  {split.from}–{split.to} m
                </th>
                <td>{formatSwimTime(split.cumulative)}</td>
                <td>{formatSwimTime(split.segment)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}
