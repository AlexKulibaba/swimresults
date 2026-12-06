import type { HeatTeam } from "../meet/heats";
import { EMPTY_TIME, formatReactionTime, formatSwimTime, statusCode, statusLabel } from "./format";
import { PlacementDisplay } from "./PlacementDisplay";

const strokeLabels: Record<string, string> = {
  BACK: "Rücken", BREAST: "Brust", FLY: "Schmetterling", FREE: "Freistil",
};

export function relayTeamName(team: HeatTeam): string {
  return team.name ?? `${team.club}${team.number === null ? "" : ` · Staffel ${team.number}`}`;
}

export function relayTeamTime(team: HeatTeam, finished: boolean): string {
  const time = finished ? team.swimTime : team.entryTime;
  return team.status ? statusCode(team.status) : time === null ? EMPTY_TIME : formatSwimTime(time);
}

export function RelayTeamRow({ team, finished, medals }: { team: HeatTeam; finished: boolean; medals: boolean }) {
  return (
    <li className="relay-team">
      <details>
        <summary>
          <span className="mono" aria-label={`Bahn ${team.lane ?? "unbekannt"}`}>{team.lane ?? "–"}</span>
          <span>
            <strong>{relayTeamName(team)}</strong>
            {team.name && team.name !== team.club && <small className="lane-row__club">{team.club}</small>}
            {team.places.length > 0 && <PlacementDisplay places={team.places} compact medals={medals} />}
          </span>
          <span className="mono" title={team.status ? statusLabel(team.status) : finished ? "Ergebnis" : "Meldezeit"}>
            {relayTeamTime(team, finished)}
          </span>
        </summary>
        <ol className="relay-team__legs" aria-label="Staffelbesetzung">
          {team.legs.map((leg) => (
            <li key={leg.number}>
              <span>{leg.swimmer ? `${leg.swimmer.firstName} ${leg.swimmer.lastName}` : "Nicht angegeben"}</span>
              <small className="muted">
                {strokeLabels[leg.stroke] ?? leg.stroke}
                {leg.splitTime !== null && ` · ${formatSwimTime(leg.splitTime)}`}
                {leg.reactionTime !== null && ` · ${leg.number === 1 ? "RT" : "Wechsel"} ${formatReactionTime(leg.reactionTime)}`}
              </small>
            </li>
          ))}
        </ol>
      </details>
    </li>
  );
}
