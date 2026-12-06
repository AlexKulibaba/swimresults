import { useState } from "react";
import {
  findSwimmer,
  homePage,
  swimmerKey,
  type Meet,
  type MeetClock,
  type SwimmerSwim,
} from "../meet";
import { useFollows } from "./follows";
import { formatDay } from "./format";
import { MyStartsCard } from "./MyStartsCard";
import { groupSwimsByDay, ResultCardRow } from "./ResultCardRow";
import { SwimAccordionRow } from "./SwimAccordionRow";

const initialFollowedCount = 5;

interface Props {
  meet: Meet;
  clock: MeetClock;
  tab: "my-swims" | "following";
  onOpenSwimmer: (swimmerId: string) => void;
  onOpenClub: (clubName: string) => void;
  onOpenSearch: () => void;
  onOpenSwim: (swimmerId: string, eventId: string) => void;
  onOpenHeat: (eventId: string, heatId: string) => void;
}

function rowKey(section: "me" | "recent" | "upcoming", swim: SwimmerSwim): string {
  return `${section}:${swim.swimmer.id}:${swim.eventId}:${swim.ifQualified ? "q" : "e"}`;
}

export function HomeView({
  meet,
  clock,
  tab,
  onOpenSwimmer,
  onOpenClub,
  onOpenSearch,
  onOpenSwim,
  onOpenHeat,
}: Props) {
  const { follows } = useFollows();
  const home = homePage(meet, follows, clock);
  const followsNobody = follows.swimmers.length === 0 && follows.clubs.length === 0;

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

  if (tab === "my-swims") {
    const mine = home.me;
    return mine ? (
      <MyStartsCard
        swimmer={mine.swimmer}
        swims={mine.swims}
        clock={clock}
        expandedKey={expandedKey}
        onToggle={toggle}
        rowKeyFor={(swim) => `me:${mine.swimmer.id}:${swim.eventId}:${swim.ifQualified ? "q" : "e"}`}
        onOpenSwimmer={onOpenSwimmer}
        onOpenHeat={onOpenHeat}
        onOpenSwim={onOpenSwim}
      />
    ) : (
      <div className="stack">
        <h2>Meine Starts</h2>
        <SearchHint onOpenSearch={onOpenSearch}>
          {follows.me
            ? "Dein ausgewähltes Profil wurde bei diesem Wettkampf nicht gefunden."
            : "Suche dein Schwimmerprofil und markiere es als dein eigenes, um deine Starts hier zu sehen."}
        </SearchHint>
      </div>
    );
  }

  return (
    <div className="stack">
      <h2>Gefolgt</h2>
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

      {!home.followed && (
        <SearchHint onOpenSearch={onOpenSearch}>
          {followsNobody
            ? "Folge Schwimmern oder Vereinen, um ihre Starts und Ergebnisse hier zu sehen."
            : "Für die Schwimmer und Vereine, denen du folgst, gibt es hier keine Starts."}
        </SearchHint>
      )}
    </div>
  );
}

function SearchHint({ children, onOpenSearch }: { children: string; onOpenSearch: () => void }) {
  return (
    <div className="hint hint--action">
      <span>{children}</span>
      <button type="button" className="btn-inline btn-inline--accent" onClick={onOpenSearch}>
        Suchen →
      </button>
    </div>
  );
}
