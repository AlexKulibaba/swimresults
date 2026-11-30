import { useState } from "react";
import type { Meet, MeetClock } from "../meet";
import { ClubScheduleView } from "./ClubScheduleView";
import { ComparisonView } from "./ComparisonView";
import { EventsView } from "./EventsView";
import { HeatDetailView } from "./HeatDetailView";
import { HeatsView } from "./HeatsView";
import { HomeView } from "./HomeView";
import { MeetSearch } from "./MeetSearch";
import { MeetSummaryView } from "./MeetSummaryView";
import { PickComparisonView } from "./PickComparisonView";
import { ReplayDock, replayStart } from "./Replay";
import { useRouter } from "./router";
import { SwimDetailView } from "./SwimDetailView";
import { SwimmerScheduleView } from "./SwimmerScheduleView";
import { useMeetClock } from "./useMeetClock";

export interface LiveSyncState {
  connected: boolean;
  refreshing: boolean;
  updatedAt: Date | null;
  onRefresh: () => void;
}

interface Props {
  meet: Meet;
  onRemove: () => void;
  liveSync?: LiveSyncState;
}

export function MeetScreen({ meet, onRemove, liveSync }: Props) {
  const realTime = useMeetClock();
  // A replay sets the meet clock to a past moment; it is deliberately not stored, so every visit starts in real time.
  const [replay, setReplay] = useState<MeetClock | null>(null);
  const clock = replay ?? realTime;
  const { route, navigate, back } = useRouter();

  const openEvents = () => navigate({ kind: "events" });
  const openEvent = (eventId: string) => navigate({ kind: "heats", eventId });
  const openHeat = (eventId: string, heatId: string) => navigate({ kind: "heat", eventId, heatId });
  const openSwimmer = (swimmerId: string) => navigate({ kind: "swimmer", swimmerId });
  const openClub = (clubName: string) => navigate({ kind: "club", clubName });
  const openSwim = (swimmerId: string, eventId: string) => navigate({ kind: "swim", swimmerId, eventId });

  const replayDock = (
    <ReplayDock
      meet={meet}
      replay={replay}
      onStart={() => setReplay(replayStart(meet))}
      onChange={setReplay}
      onEnd={() => setReplay(null)}
    />
  );

  const isEventsBranch = route.kind === "events" || route.kind === "heats" || route.kind === "heat";
  const isHomeBranch = route.kind === "home";
  const showBackBar = route.kind !== "home" && route.kind !== "events";

  const crumbLabel = (() => {
    switch (route.kind) {
      case "heats": {
        const ev = meet.events.find((e) => e.id === route.eventId);
        return ev ? `WK ${ev.number}` : "Läufe";
      }
      case "heat": {
        const ev = meet.events.find((e) => e.id === route.eventId);
        const h = ev?.heats.find((candidate) => candidate.id === route.heatId);
        return ev && h ? `WK ${ev.number} · Lauf ${h.number}` : "Lauf";
      }
      case "swimmer": {
        const s = meet.swimmers.find((candidate) => candidate.id === route.swimmerId);
        return s ? `${s.firstName} ${s.lastName}` : "Schwimmer";
      }
      case "club":
        return route.clubName;
      case "swim":
        return "Startdetails";
      case "pick-comparison":
      case "comparison":
        return "Vergleich";
      default:
        return null;
    }
  })();

  const hubNav = (
    <nav className="meet-hub" aria-label="Wettkampf-Navigation">
      <div className="meet-hub__head">
        <button type="button" className="meet-hub__title" onClick={() => navigate({ kind: "home" })}>
          <span className="meet-header__name">{meet.summary.name}</span>
          <span className="meet-header__meta">
            <span>{meet.summary.city}</span>
          </span>
        </button>
        {liveSync && (
          <button
            type="button"
            className={`live-sync-pill${liveSync.connected ? " live-sync-pill--on" : ""}`}
            onClick={liveSync.onRefresh}
            disabled={liveSync.refreshing}
            title={
              liveSync.updatedAt
                ? `Zuletzt aktualisiert ${liveSync.updatedAt.toLocaleTimeString("de-DE", { hour: "2-digit", minute: "2-digit", second: "2-digit" })} – klicken zum Aktualisieren`
                : "Jetzt aktualisieren"
            }
          >
            <span className="live-sync-pill__dot" aria-hidden="true" />
            <span>{liveSync.refreshing ? "Aktualisiert …" : liveSync.connected ? "Live-Sync" : "Aktualisieren"}</span>
          </button>
        )}
      </div>
      <div className="hub-tabs" role="tablist" aria-label="Wettkampf-Ansicht">
        <button
          type="button"
          role="tab"
          aria-selected={isHomeBranch}
          className={`hub-tabs__btn${isHomeBranch ? " hub-tabs__btn--active" : ""}`}
          onClick={() => navigate({ kind: "home" })}
        >
          Übersicht
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={isEventsBranch}
          className={`hub-tabs__btn${isEventsBranch ? " hub-tabs__btn--active" : ""}`}
          onClick={openEvents}
        >
          Wettkämpfe <span className="hub-tabs__count num">{meet.events.length}</span>
        </button>
      </div>
      {showBackBar && (
        <div className="nav-bar">
          <button type="button" className="back" onClick={back}>
            ← Zurück
          </button>
          {route.kind === "heat" && (
            <button type="button" className="back" onClick={() => openEvent(route.eventId)}>
              Alle Läufe
            </button>
          )}
          {crumbLabel && <span className="nav-bar__crumb">{crumbLabel}</span>}
        </div>
      )}
    </nav>
  );

  if (route.kind === "home") {
    return (
      <div className="stack">
        {hubNav}
        <HomeView
          meet={meet}
          clock={clock}
          onOpenSwimmer={openSwimmer}
          onOpenClub={openClub}
          onOpenEvent={openEvent}
          onOpenEvents={openEvents}
          onOpenSwim={openSwim}
          onOpenHeat={openHeat}
          search={
            <MeetSearch
              meet={meet}
              onOpenSwimmer={openSwimmer}
              onOpenClub={openClub}
              onOpenEvent={openEvent}
            />
          }
        />
        <MeetSummaryView summary={meet.summary} onRemove={onRemove} />
        {replayDock}
      </div>
    );
  }

  return (
    <div className="stack">
      {hubNav}
      {route.kind === "events" && (
        <EventsView meet={meet} clock={clock} onOpenEvent={openEvent} onOpenHeat={openHeat} />
      )}
      {route.kind === "heats" && (
        <HeatsView meet={meet} eventId={route.eventId} clock={clock} onOpenHeat={openHeat} />
      )}
      {route.kind === "heat" && (
        <HeatDetailView
          meet={meet}
          eventId={route.eventId}
          heatId={route.heatId}
          clock={clock}
          onOpenEvent={openEvent}
          onOpenHeat={openHeat}
          onOpenSwim={openSwim}
        />
      )}
      {route.kind === "swimmer" && (
        <SwimmerScheduleView
          meet={meet}
          swimmerId={route.swimmerId}
          clock={clock}
          onOpenClub={openClub}
          onOpenSwim={openSwim}
        />
      )}
      {route.kind === "club" && (
        <ClubScheduleView
          meet={meet}
          clubName={route.clubName}
          clock={clock}
          onOpenSwimmer={openSwimmer}
          onOpenSwim={openSwim}
        />
      )}
      {route.kind === "swim" && (
        <SwimDetailView
          meet={meet}
          swimmerId={route.swimmerId}
          eventId={route.eventId}
          clock={clock}
          onOpenSwimmer={openSwimmer}
          onCompare={() =>
            navigate({ kind: "pick-comparison", first: { swimmerId: route.swimmerId, eventId: route.eventId } })
          }
        />
      )}
      {route.kind === "pick-comparison" && (
        <PickComparisonView
          meet={meet}
          clock={clock}
          first={route.first}
          onPick={(second) => navigate({ kind: "comparison", first: route.first, second })}
        />
      )}
      {route.kind === "comparison" && (
        <ComparisonView meet={meet} first={route.first} second={route.second} clock={clock} />
      )}
      {replayDock}
    </div>
  );
}
