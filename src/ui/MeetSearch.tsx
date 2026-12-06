import { useState, type ReactNode } from "react";
import { searchClubs, searchEvents, searchSwimmers, type Meet } from "../meet";
import { formatEventName, roundLabel } from "./format";

const maxHits = 30;

interface Props {
  meet: Meet;
  onOpenSwimmer: (swimmerId: string) => void;
  onOpenClub: (clubName: string) => void;
  onOpenEvent: (eventId: string) => void;
  autoFocus?: boolean;
}

/** Universal search over events (WKs), swimmers, and clubs. */
export function MeetSearch({ meet, onOpenSwimmer, onOpenClub, onOpenEvent, autoFocus = false }: Props) {
  const [query, setQuery] = useState("");
  const events = searchEvents(meet, query);
  const swimmers = searchSwimmers(meet, query);
  const clubs = searchClubs(meet, query);

  return (
    <section className="stack">
      <label className="search">
        <span className="visually-hidden">Schwimmer, Verein oder WK suchen</span>
        <input
          type="search"
          placeholder="Schwimmer, Verein oder WK suchen …"
          autoComplete="off"
          autoFocus={autoFocus}
          value={query}
          onChange={(event) => setQuery(event.target.value)}
        />
      </label>
      {query.trim() !== "" && events.length === 0 && swimmers.length === 0 && clubs.length === 0 && (
        <p className="muted">Nichts gefunden.</p>
      )}
      {events.length > 0 && (
        <HitGroup title="Wettkämpfe" total={events.length}>
          {events.slice(0, maxHits).map((event) => (
            <li key={event.id}>
              <button type="button" className="list__item" onClick={() => onOpenEvent(event.id)}>
                <span className="list__title">
                  <span className="mono">WK {event.number}</span> · {formatEventName(event.name)}
                </span>
                <span className="muted">
                  {roundLabel(event.round)} · {event.heats.length} {event.heats.length === 1 ? "Lauf" : "Läufe"}
                </span>
              </button>
            </li>
          ))}
        </HitGroup>
      )}
      {clubs.length > 0 && (
        <HitGroup title="Vereine" total={clubs.length}>
          {clubs.slice(0, maxHits).map((club) => (
            <li key={club.name}>
              <button type="button" className="list__item" onClick={() => onOpenClub(club.name)}>
                <span className="list__title">{club.name}</span>
                <span className="muted">{club.swimmerCount} Schwimmer</span>
              </button>
            </li>
          ))}
        </HitGroup>
      )}
      {swimmers.length > 0 && (
        <HitGroup title="Schwimmer" total={swimmers.length}>
          {swimmers.slice(0, maxHits).map((swimmer) => (
            <li key={swimmer.id}>
              <button type="button" className="list__item" onClick={() => onOpenSwimmer(swimmer.id)}>
                <span className="list__title">
                  {swimmer.firstName} {swimmer.lastName}
                </span>
                <span className="muted">
                  {swimmer.jahrgang ?? "Jahrgang unbekannt"} · {swimmer.clubs.join(", ")}
                </span>
              </button>
            </li>
          ))}
        </HitGroup>
      )}
    </section>
  );
}

function HitGroup({ title, total, children }: { title: string; total: number; children: ReactNode }) {
  return (
    <section>
      <h2>{title}</h2>
      <ul className="list">{children}</ul>
      {total > maxHits && <p className="muted">Weitere Treffer – bitte genauer suchen.</p>}
    </section>
  );
}
