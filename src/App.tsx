import { lazy, Suspense, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { createFollowsStore } from "./device/followsStore";
import { createMeetLibrary } from "./device/meetLibrary";
import { indexedDbStorage } from "./device/indexedDbStorage";
import {
  detectLiveSource,
  fetchLiveCompetitionBytes,
  subscribeLiveCompetition,
  type LiveSource,
} from "./live/client";
import type { Meet } from "./meet";
import { SharePage } from "./share/SharePage";
import { FollowsProvider } from "./ui/follows";
import { MeetScreen, type LiveSyncState } from "./ui/MeetScreen";
import { OpenMeetScreen } from "./ui/OpenMeetScreen";
import { ThemeToggle } from "./ui/ThemeToggle";

const DevAgentation = import.meta.env.DEV
  ? lazy(() => import("agentation").then((mod) => ({ default: mod.Agentation })))
  : null;

const DevComponents = import.meta.env.DEV
  ? lazy(() => import("./ui/DevComponentsPage").then((mod) => ({ default: mod.DevComponentsPage })))
  : null;

export function App() {
  const path = window.location.pathname;
  return path === "/s" || path === "/s/" ? <SharePage /> : <MeetApp />;
}

function MeetApp() {
  const isDevComponents = import.meta.env.DEV && window.location.pathname === "/dev/components";
  const storage = useMemo(() => indexedDbStorage(), []);
  const library = useMemo(() => createMeetLibrary(storage), [storage]);
  const followsStore = useMemo(() => createFollowsStore(storage), [storage]);
  const [meet, setMeet] = useState<Meet | null | "restoring">("restoring");
  const [liveSource, setLiveSource] = useState<LiveSource | null>(null);
  const [liveConnected, setLiveConnected] = useState(false);
  const [liveRefreshing, setLiveRefreshing] = useState(false);
  const [liveUpdatedAt, setLiveUpdatedAt] = useState<Date | null>(null);
  const etagRef = useRef<string | null>(null);

  useEffect(() => {
    if (isDevComponents) return;
    void Promise.all([library.restore(), library.restoreBytes()]).then(([restoredMeet, rawBytes]) => {
      setMeet(restoredMeet);
      setLiveSource(rawBytes ? detectLiveSource(rawBytes) : null);
    });
  }, [library, isDevComponents]);

  const open = useCallback(
    async (bytes: Uint8Array) => {
      const result = await library.open(bytes);
      if (result.ok) {
        setMeet(result.meet);
        setLiveSource(detectLiveSource(bytes));
        setLiveUpdatedAt(new Date());
      }
      return result;
    },
    [library],
  );

  const refreshLive = useCallback(
    async (forceRefresh = false) => {
      if (!liveSource) return;
      setLiveRefreshing(true);
      try {
        const snap = await fetchLiveCompetitionBytes(liveSource.competitionId, {
          etag: etagRef.current,
          forceRefresh,
        });
        etagRef.current = snap.etag;
        if (!snap.notModified && snap.bytes.length > 0) {
          const result = await library.open(snap.bytes);
          if (result.ok) setMeet(result.meet);
        }
        setLiveUpdatedAt(new Date());
      } catch {
        // Keep the last good snapshot visible if a refresh fails.
      } finally {
        setLiveRefreshing(false);
      }
    },
    [liveSource, library],
  );

  // Subscribe to Server-Sent Events whenever a live World Aquatics competition is open.
  useEffect(() => {
    if (!liveSource || !meet || meet === "restoring") return;
    const unsubscribe = subscribeLiveCompetition(
      liveSource.competitionId,
      (info) => {
        if (info.etag && info.etag === etagRef.current) return;
        void refreshLive(false);
      },
      setLiveConnected,
    );

    const onVisible = () => {
      if (document.visibilityState === "visible") void refreshLive(false);
    };
    document.addEventListener("visibilitychange", onVisible);

    return () => {
      unsubscribe();
      document.removeEventListener("visibilitychange", onVisible);
      setLiveConnected(false);
    };
  }, [liveSource, meet, refreshLive]);

  async function remove() {
    await library.remove();
    setMeet(null);
    setLiveSource(null);
    etagRef.current = null;
  }

  const liveSync: LiveSyncState | undefined = liveSource
    ? {
        connected: liveConnected,
        refreshing: liveRefreshing,
        updatedAt: liveUpdatedAt,
        onRefresh: () => void refreshLive(true),
      }
    : undefined;

  return (
    <FollowsProvider store={followsStore}>
      <main className="page">
        {(!meet || meet === "restoring" || isDevComponents) && (
          <div className="page__toolbar">
            <ThemeToggle />
          </div>
        )}
        {isDevComponents && DevComponents ? (
          <Suspense fallback={null}>
            <DevComponents />
          </Suspense>
        ) : meet === "restoring" ? null : meet ? (
          <MeetScreen meet={meet} onRemove={remove} liveSync={liveSync} />
        ) : (
          <OpenMeetScreen onOpen={open} />
        )}
      </main>
      {DevAgentation && (
        <Suspense fallback={null}>
          <DevAgentation />
        </Suspense>
      )}
    </FollowsProvider>
  );
}
