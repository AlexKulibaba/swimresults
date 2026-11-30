import { useState, type ReactNode } from "react";
import {
  findSwimmer,
  homePage,
  liveMeetSnapshot,
  swimmerKey,
  type Meet,
  type MeetClock,
  type SwimmerSwim,
} from "../meet";
import { useFollows } from "./follows";
import { formatDay, formatEventName, roundLabel } from "./format";
import { MyStartsCard } from "./MyStartsCard";
import { groupSwimsByDay, ResultCardRow } from "./ResultCardRow";
import { SwimAccordionRow } from "./SwimAccordionRow";

const initialFollowedCount = 5;

interface Props {
  meet: Meet;
  clock: MeetClock;
  onOpenSwimmer: (swimmerId: string) => void;
  onOpenClub: (clubName: string) => void;
  onOpenEvent: (eventId: string) => void;
  onOpenEvents: () => void;
  onOpenSwim: (swimmerId: string, eventId: string) => void;
  onOpenHeat: (eventId: string, heatId: string) => void;
  search: ReactNode;
}

function rowKey(section: "me" | "recent" | "upcoming", swim: SwimmerSwim): string {
  return `${section}:${swim.swimmer.id}:${swim.eventId}:${swim.ifQualified ? "q" : "e"}`;
}

export function HomeView({
  meet,
  clock,
  onOpenSwimmer,
  onOpenClub,
  onOpenEvent,
  onOpenEvents,
  onOpenSwim,
  onOpenHeat,
  search,
}: Props) {
  const { follows } = useFollows();
  const home = homePage(meet, follows, clock);
  const live = liveMeetSnapshot(meet, clock);
  const followsNobody = follows.me === null && follows.swimmers.length === 0 && follows.clubs.length === 0;

  // Default to expanding my next upcoming swim if present.
  const defaultExpanded = home.me?.swims.find((swim) => swim.phase === "next");
  const [expandedKey, setExpandedKey] = useState<string | null>(
    defaultExpanded ? rowKey("me", defaultExpanded) : null,
  );
  const [showAllRecent, setShowAllRecent] = useState(false);
  const [showAllUpcoming, setShowAllUpcoming] = useState(false);
  const [recentTab, setRecentTab] = useState<string>("all");

  const toggle = (key: string) => setExpandedKey((current) => (current === key ? null : key));

  const recentSwims = home.followed?.recent ?? [];
  const upcomingSwims = home.followed?.upcoming ?? [];

  // Dynamic swimmer tabs derived from the people who have recent results.
  const recentSwimmers: { id: string; firstName: string; lastName: string; count: number }[] = [];
  const recentSwimmerMap = new Map<string, { id: string; firstName: string; lastName: string; count: number }>();
  for (const swim of recentSwims) {
    const existing = recentSwimmerMap.get(swim.swimmer.id);
    if (existing) {
      existing.count += 1;
    } else {
      const entry = {
        id: swim.swimmer.id,
        firstName: swim.swimmer.firstName,
        lastName: swim.swimmer.lastName,
        count: 1,
      };
      recentSwimmerMap.set(swim.swimmer.id, entry);
      recentSwimmers.push(entry);
    }
  }
  const activeRecentTab = recentTab !== "all" && recentSwimmerMap.has(recentTab) ? recentTab : "all";
  const filteredRecentSwims =
    activeRecentTab === "all" ? recentSwims : recentSwims.filter((swim) => swim.swimmer.id === activeRecentTab);

  const followedSwimmers = follows.swimmers
    .map((key) => findSwimmer(meet, key))
    .filter((swimmer): swimmer is NonNullable<typeof swimmer> => swimmer !== null);
  const followedClubs = follows.clubs.filter((clubName) => meet.clubs.some((c) => c.name === clubName));
  const hasFollowedChips = followedSwimmers.length > 0 || followedClubs.length > 0;

  return (
    <div className="stack">
      {live.running ? (
        <button
          type="button"
          className="live-strip live-strip--running"
          onClick={() => onOpenHeat(live.running!.event.id, live.running!.heat.id)}
        >
          <span className="live-strip__badge">
            <span className="live-strip__dot" aria-hidden="true" />
            Jetzt
          </span>
          <span className="live-strip__main">
            <span className="mono">WK {live.running.event.number}</span>
            <span className="live-strip__event">{formatEventName(live.running.event.name)}</span>
          </span>
          <span className="live-strip__heat num">
            Lauf {live.running.heat.number}/{live.running.event.heats.length} →
          </span>
        </button>
      ) : live.next ? (
        <button
          type="button"
          className="live-strip"
          onClick={() =>
            live.next!.heat
              ? onOpenHeat(live.next!.event.id, live.next!.heat.id)
              : onOpenEvent(live.next!.event.id)
          }
        >
          <span className="live-strip__badge live-strip__badge--next">Als Nächstes</span>
          <span className="live-strip__main">
            <span className="mono">WK {live.next.event.number}</span>
            <span className="live-strip__event">{formatEventName(live.next.event.name)}</span>
          </span>
          <span className="live-strip__heat num">
            {live.next.event.daytime ? `${live.next.event.daytime} Uhr` : `Abschn. ${live.next.session.number}`} →
          </span>
        </button>
      ) : null}

      {search}

      {hasFollowedChips && (
        <div className="follow-rail" aria-label="Gefolgte Vereine und Schwimmer">
          {followedClubs.map((clubName) => (
            <button
              key={`club:${clubName}`}
              type="button"
              className="follow-chip follow-chip--club"
              onClick={() => onOpenClub(clubName)}
            >
              {clubName}
            </button>
          ))}
          {followedSwimmers.map((swimmer) => (
            <button
              key={`swimmer:${swimmer.id}`}
              type="button"
              className="follow-chip"
              onClick={() => onOpenSwimmer(swimmer.id)}
            >
              {swimmer.firstName} {swimmer.lastName}
            </button>
          ))}
        </div>
      )}

      {home.me && (
        <MyStartsCard
          swimmer={home.me.swimmer}
          swims={home.me.swims}
          clock={clock}
          expandedKey={expandedKey}
          onToggle={toggle}
          rowKeyFor={(swim) => `me:${home.me!.swimmer.id}:${swim.eventId}:${swim.ifQualified ? "q" : "e"}`}
          onOpenSwimmer={onOpenSwimmer}
          onOpenHeat={onOpenHeat}
          onOpenSwim={onOpenSwim}
        />
      )}

      {recentSwims.length > 0 && (
        <section className="section">
          <div className="section__head">
            <h2>Letzte Ergebnisse</h2>
            <span className="section__count num">{filteredRecentSwims.length}</span>
          </div>
          {recentSwimmers.length > 1 && (
            <div className="filter-tabs" role="tablist" aria-label="Nach Schwimmer filtern">
              <button
                type="button"
                role="tab"
                aria-selected={activeRecentTab === "all"}
                className={`filter-tab${activeRecentTab === "all" ? " filter-tab--active" : ""}`}
                onClick={() => {
                  setRecentTab("all");
                  setShowAllRecent(false);
                }}
              >
                Alle <span className="filter-tab__count num">{recentSwims.length}</span>
              </button>
              {recentSwimmers.map((swimmer) => {
                const active = activeRecentTab === swimmer.id;
                return (
                  <button
                    key={swimmer.id}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    className={`filter-tab${active ? " filter-tab--active" : ""}`}
                    onClick={() => {
                      setRecentTab(swimmer.id);
                      setShowAllRecent(false);
                    }}
                  >
                    {swimmer.firstName} {swimmer.lastName}
                    <span className="filter-tab__count num">{swimmer.count}</span>
                  </button>
                );
              })}
            </div>
          )}
          <div className="day-blocks">
            {groupSwimsByDay(
              showAllRecent ? filteredRecentSwims : filteredRecentSwims.slice(0, initialFollowedCount),
            ).map((day) => (
              <div key={day.date} className="day-block">
                <div className="day-block__head num">{formatDay(day.date)}</div>
                <ol className="rrow-list">
                  {day.swims.map((swim) => {
                    const key = rowKey("recent", swim);
                    return (
                      <ResultCardRow
                        key={key}
                        swim={swim}
                        swimmer={activeRecentTab === "all" ? swim.swimmer : undefined}
                        expanded={expandedKey === key}
                        onToggle={() => toggle(key)}
                        showEntryRank={follows.swimmers.includes(swimmerKey(swim.swimmer))}
                        onOpenHeat={onOpenHeat}
                        onOpenSwimmer={onOpenSwimmer}
                        onOpenDetail={() => onOpenSwim(swim.swimmer.id, swim.eventId)}
                      />
                    );
                  })}
                </ol>
              </div>
            ))}
          </div>
          {filteredRecentSwims.length > initialFollowedCount && (
            <button type="button" className="section__more" onClick={() => setShowAllRecent((value) => !value)}>
              {showAllRecent ? "Weniger anzeigen" : `Alle ${filteredRecentSwims.length} Ergebnisse anzeigen`}
            </button>
          )}
        </section>
      )}

      {upcomingSwims.length > 0 && (
        <section className="section">
          <div className="section__head">
            <h2>Nächste Starts</h2>
            <span className="section__count num">{upcomingSwims.length}</span>
          </div>
          <div className="day-blocks">
            {groupSwimsByDay(showAllUpcoming ? upcomingSwims : upcomingSwims.slice(0, initialFollowedCount)).map(
              (day) => (
                <div key={day.date} className="day-block">
                  <div className="day-block__head num">{formatDay(day.date)}</div>
                  <ol className="swim-list swim-list--in-day">
                    {day.swims.map((swim) => {
                      const key = rowKey("upcoming", swim);
                      return (
                        <SwimAccordionRow
                          key={key}
                          swim={swim}
                          swimmer={swim.swimmer}
                          expanded={expandedKey === key}
                          onToggle={() => toggle(key)}
                          showEntryRank={follows.swimmers.includes(swimmerKey(swim.swimmer))}
                          onOpenHeat={onOpenHeat}
                          onOpenSwimmer={onOpenSwimmer}
                          onOpenDetail={() => onOpenSwim(swim.swimmer.id, swim.eventId)}
                        />
                      );
                    })}
                  </ol>
                </div>
              ),
            )}
          </div>
          {upcomingSwims.length > initialFollowedCount && (
            <button type="button" className="section__more" onClick={() => setShowAllUpcoming((value) => !value)}>
              {showAllUpcoming ? "Weniger anzeigen" : `Alle ${upcomingSwims.length} Starts anzeigen`}
            </button>
          )}
        </section>
      )}

      {!home.me && !home.followed && (
        <div className="stack">
          <p className="hint">
            {followsNobody
              ? "Du folgst noch niemandem. Suche oben nach Schwimmern, Vereinen oder Wettkämpfen – deine Favoriten erscheinen dann hier."
              : "Niemand, dem du folgst, startet bei diesem Wettkampf. Suche oben nach Schwimmern, Vereinen oder Wettkämpfen."}
          </p>

          {live.previewEvents.length > 0 && (
            <section className="section">
              <div className="section__head">
                <h2>{live.running ? "Aktuell im Wettkampf" : "Kommende Wettkämpfe"}</h2>
                <button type="button" className="btn-inline btn-inline--accent" onClick={onOpenEvents}>
                  Alle {meet.events.length} WKs →
                </button>
              </div>
              <div className="day-block">
                <ol className="preview-events">
                  {live.previewEvents.map(({ session, event }) => (
                    <li key={event.id} className="preview-events__item">
                      <button
                        type="button"
                        className="preview-events__btn"
                        onClick={() => onOpenEvent(event.id)}
                      >
                        <span className="preview-events__wk mono">WK {event.number}</span>
                        <span className="preview-events__info">
                          <span className="preview-events__name">{formatEventName(event.name)}</span>
                          <span className="preview-events__meta num">
                            {formatDay(session.date)}
                            {event.daytime ? ` · ${event.daytime}` : ""} · {roundLabel(event.round)} ·{" "}
                            {event.heats.length} {event.heats.length === 1 ? "Lauf" : "Läufe"}
                          </span>
                        </span>
                        {event.state === "running" && <span className="tag tag--live">Läuft</span>}
                      </button>
                    </li>
                  ))}
                </ol>
              </div>
            </section>
          )}
        </div>
      )}
    </div>
  );
}
