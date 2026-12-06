import { useEffect, useRef, useState } from "react";
import type { Course, Meet, MeetClock } from "../meet";
import { ClubScheduleView } from "./ClubScheduleView";
import { ComparisonView } from "./ComparisonView";
import { EventsView } from "./EventsView";
import { BookmarkIcon } from "./follows";
import { HeatDetailView } from "./HeatDetailView";
import { HeatsView } from "./HeatsView";
import { HomeView } from "./HomeView";
import { MeetLiveStrip } from "./MeetLiveStrip";
import { MeetSearch } from "./MeetSearch";
import { PickComparisonView } from "./PickComparisonView";
import { ReplayDock, replayStart } from "./Replay";
import { useRouter } from "./router";
import { SwimDetailView } from "./SwimDetailView";
import { SwimmerScheduleView } from "./SwimmerScheduleView";
import { ThemeSegmented } from "./ThemeToggle";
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

const courseLabels: Record<string, string> = {
  SCM: "25 m (Kurzbahn)",
  LCM: "50 m (Langbahn)",
};

const dateFormat = new Intl.DateTimeFormat("de-DE", {
  day: "2-digit",
  month: "2-digit",
  year: "numeric",
  timeZone: "UTC",
});

function formatDays(firstDay: string, lastDay: string): string {
  const first = dateFormat.format(new Date(firstDay));
  return firstDay === lastDay ? first : `${first} – ${dateFormat.format(new Date(lastDay))}`;
}

function courseLabel(course: Course): string {
  return courseLabels[course] ?? course;
}

export function MeetScreen({ meet, onRemove, liveSync }: Props) {
  const realTime = useMeetClock();
  // A replay sets the meet clock to a past moment; it is deliberately not stored, so every visit starts in real time.
  const [replay, setReplay] = useState<MeetClock | null>(null);
  const [menuOpen, setMenuOpen] = useState(false);
  const menuRef = useRef<HTMLDivElement | null>(null);
  const clock = replay ?? realTime;
  const { route, navigate, back } = useRouter();

  // Close the settings popover on outside click or Escape.
  useEffect(() => {
    if (!menuOpen) return;
    const onPointerDown = (event: PointerEvent) => {
      if (menuRef.current && !menuRef.current.contains(event.target as Node)) {
        setMenuOpen(false);
      }
    };
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") setMenuOpen(false);
    };
    document.addEventListener("pointerdown", onPointerDown);
    document.addEventListener("keydown", onKeyDown);
    return () => {
      document.removeEventListener("pointerdown", onPointerDown);
      document.removeEventListener("keydown", onKeyDown);
    };
  }, [menuOpen]);

  const openHome = () => navigate({ kind: "home" });
  const openFollowing = () => navigate({ kind: "following" });
  const openEvents = () => navigate({ kind: "events" });
  const openSearch = () => navigate({ kind: "search" });
  const openEvent = (eventId: string) => navigate({ kind: "heats", eventId });
  const openHeat = (eventId: string, heatId: string) => navigate({ kind: "heat", eventId, heatId });
  const openSwimmer = (swimmerId: string) => navigate({ kind: "swimmer", swimmerId });
  const openClub = (clubName: string) => navigate({ kind: "club", clubName });
  const openSwim = (swimmerId: string, eventId: string) => navigate({ kind: "swim", swimmerId, eventId });

  const isTopLevel = route.kind === "home" || route.kind === "following" || route.kind === "events" || route.kind === "search";
  const isHomeBranch = route.kind === "home";
  const isEventsBranch = route.kind === "events" || route.kind === "heats" || route.kind === "heat";
  const isSearchBranch = route.kind === "search";

  const detailTitle = (() => {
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

  const settingsMenu = (
    <div className="app-menu" ref={menuRef}>
      <button
        type="button"
        className={`icon-btn${menuOpen ? " icon-btn--active" : ""}`}
        aria-haspopup="menu"
        aria-expanded={menuOpen}
        aria-label="Wettkampf-Menü & Einstellungen"
        onClick={() => setMenuOpen((v) => !v)}
      >
        <svg viewBox="0 0 20 20" width="18" height="18" aria-hidden="true">
          <circle cx="4" cy="10" r="1.6" fill="currentColor" />
          <circle cx="10" cy="10" r="1.6" fill="currentColor" />
          <circle cx="16" cy="10" r="1.6" fill="currentColor" />
        </svg>
      </button>

      {menuOpen && (
        <div className="app-menu__sheet" role="menu" aria-label="Wettkampf-Menü">
          <div className="app-menu__section">
            <div className="app-menu__meet-name">{meet.summary.name}</div>
            <div className="app-menu__meet-meta mono">
              {[meet.summary.city, formatDays(meet.summary.firstDay, meet.summary.lastDay), courseLabel(meet.summary.course)]
                .filter(Boolean)
                .join(" · ")}
            </div>
          </div>

          {liveSync && (
            <div className="app-menu__section app-menu__row">
              <div className="app-menu__label">
                <span className={`live-sync-dot${liveSync.connected ? " live-sync-dot--on" : ""}`} aria-hidden="true" />
                <div>
                  <div>{liveSync.connected ? "Live-Sync aktiv" : "Live-Sync getrennt"}</div>
                  {liveSync.updatedAt && (
                    <div className="app-menu__sub mono">
                      Stand{" "}
                      {liveSync.updatedAt.toLocaleTimeString("de-DE", {
                        hour: "2-digit",
                        minute: "2-digit",
                        second: "2-digit",
                      })}
                    </div>
                  )}
                </div>
              </div>
              <button
                type="button"
                className="btn-inline"
                disabled={liveSync.refreshing}
                onClick={() => liveSync.onRefresh()}
              >
                {liveSync.refreshing ? "Lädt …" : "Aktualisieren"}
              </button>
            </div>
          )}

          <div className="app-menu__section app-menu__row">
            <span className="app-menu__label">Erscheinungsbild</span>
            <ThemeSegmented />
          </div>

          <div className="app-menu__section app-menu__actions">
            <button
              type="button"
              role="menuitem"
              className="app-menu__item"
              onClick={() => {
                if (replay) {
                  setReplay(null);
                } else {
                  setReplay(replayStart(meet));
                }
                setMenuOpen(false);
              }}
            >
              <span>↺ {replay ? "Wiederholung beenden (Echtzeit)" : "Wiederholung starten …"}</span>
              {replay && <span className="app-menu__badge">Aktiv</span>}
            </button>

            <button
              type="button"
              role="menuitem"
              className="app-menu__item app-menu__item--danger"
              onClick={() => {
                setMenuOpen(false);
                onRemove();
              }}
            >
              <span>Wettkampf wechseln …</span>
            </button>
          </div>
        </div>
      )}
    </div>
  );

  const primaryTabs = (variant: "desktop" | "mobile") => (
    <nav
      className={variant === "desktop" ? "desktop-tabs" : "bottom-tabs"}
      aria-label="Hauptnavigation"
    >
      <button
        type="button"
        aria-current={isHomeBranch ? "page" : undefined}
        className={`nav-tab${isHomeBranch ? " nav-tab--active" : ""}`}
        onClick={openHome}
      >
        <svg viewBox="0 0 20 20" width="18" height="18" aria-hidden="true" className="nav-tab__icon">
          <path
            d="M5 8a3 3 0 1 0 6 0 3 3 0 0 0-6 0Zm-2 8a5 5 0 0 1 8-4m1 2 2 2 3.5-4"
            fill="none"
            stroke="currentColor"
            strokeWidth="1.6"
            strokeLinejoin="round"
          />
        </svg>
        <span className="nav-tab__label">Meine Starts</span>
      </button>

      <button
        type="button"
        aria-current={route.kind === "following" ? "page" : undefined}
        className={`nav-tab${route.kind === "following" ? " nav-tab--active" : ""}`}
        onClick={openFollowing}
      >
        <BookmarkIcon size={18} className="nav-tab__icon" />
        <span className="nav-tab__label">Gefolgt</span>
      </button>

      <button
        type="button"
        aria-current={isEventsBranch ? "page" : undefined}
        className={`nav-tab${isEventsBranch ? " nav-tab--active" : ""}`}
        onClick={openEvents}
      >
        <svg viewBox="0 0 20 20" width="18" height="18" aria-hidden="true" className="nav-tab__icon">
          <path
            d="M4 5.5h12M4 10h12M4 14.5h8"
            fill="none"
            stroke="currentColor"
            strokeWidth="1.7"
            strokeLinecap="round"
          />
        </svg>
        <span className="nav-tab__label">Zeitplan</span>
      </button>

      <button
        type="button"
        aria-current={isSearchBranch ? "page" : undefined}
        className={`nav-tab${isSearchBranch ? " nav-tab--active" : ""}`}
        onClick={openSearch}
      >
        <svg viewBox="0 0 20 20" width="18" height="18" aria-hidden="true" className="nav-tab__icon">
          <circle cx="9" cy="9" r="5.2" fill="none" stroke="currentColor" strokeWidth="1.7" />
          <path d="m13 13 3.5 3.5" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
        </svg>
        <span className="nav-tab__label">Suche</span>
      </button>
    </nav>
  );

  const topBar = (
    <header className="app-bar">
      <div className="app-bar__row">
        {isTopLevel ? (
          <button
            type="button"
            className="app-bar__meet"
            onClick={() => setMenuOpen((v) => !v)}
            title="Wettkampf-Info & Wechseln"
          >
            <span className="app-bar__meet-line">
              {liveSync && (
                <span
                  className={`live-sync-dot${liveSync.connected ? " live-sync-dot--on" : ""}`}
                  aria-label={liveSync.connected ? "Live-Sync aktiv" : "Live-Sync getrennt"}
                />
              )}
              <span className="app-bar__title">{meet.summary.name}</span>
              <span className="app-bar__chev" aria-hidden="true">
                ▾
              </span>
            </span>
            {meet.summary.city && <span className="app-bar__sub">{meet.summary.city}</span>}
          </button>
        ) : (
          <div className="app-bar__detail">
            <button type="button" className="app-bar__back" onClick={back}>
              ← Zurück
            </button>
            {route.kind === "heat" && (
              <button type="button" className="app-bar__back-sub" onClick={() => openEvent(route.eventId)}>
                Läufe
              </button>
            )}
            {detailTitle && <span className="app-bar__crumb">{detailTitle}</span>}
          </div>
        )}

        <div className="app-bar__actions">
          {replay && (
            <span className="app-bar__replay-chip mono" title="Wiederholungsmodus aktiv">
              ↺ {replay.slice(11, 16)}
            </span>
          )}
          {settingsMenu}
        </div>
      </div>

      {isTopLevel && primaryTabs("desktop")}
    </header>
  );

  return (
    <div className="meet-shell">
      {topBar}

      <div className="meet-shell__content stack">
        {(route.kind === "home" || route.kind === "following") && (
          <HomeView
            key={route.kind}
            meet={meet}
            clock={clock}
            tab={route.kind === "home" ? "my-swims" : "following"}
            onOpenSwimmer={openSwimmer}
            onOpenClub={openClub}
            onOpenSearch={openSearch}
            onOpenSwim={openSwim}
            onOpenHeat={openHeat}
          />
        )}
        {route.kind === "events" && (
          <>
            <MeetLiveStrip meet={meet} clock={clock} onOpenEvent={openEvent} onOpenHeat={openHeat} />
            <EventsView meet={meet} clock={clock} onOpenEvent={openEvent} onOpenHeat={openHeat} />
          </>
        )}
        {route.kind === "search" && (
          <MeetSearch
            meet={meet}
            autoFocus
            onOpenSwimmer={openSwimmer}
            onOpenClub={openClub}
            onOpenEvent={openEvent}
          />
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
            first={route.first}
            clock={clock}
            onPick={(second) => navigate({ kind: "comparison", first: route.first, second })}
          />
        )}
        {route.kind === "comparison" && (
          <ComparisonView meet={meet} first={route.first} second={route.second} clock={clock} />
        )}
      </div>

      {primaryTabs("mobile")}

      <ReplayDock meet={meet} replay={replay} onChange={setReplay} onEnd={() => setReplay(null)} />
    </div>
  );
}
