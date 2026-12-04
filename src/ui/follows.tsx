import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import type { FollowsStore } from "../device/followsStore";
import { swimmerKey, type Follows, type Swimmer } from "../meet";

interface FollowsContextValue {
  follows: Follows;
  /** Runs a change on the store and shows its result. */
  change: (action: (store: FollowsStore) => Promise<Follows>) => void;
}

const FollowsContext = createContext<FollowsContextValue | null>(null);

export function FollowsProvider({ store, children }: { store: FollowsStore; children: ReactNode }) {
  const [follows, setFollows] = useState<Follows>({ me: null, swimmers: [], clubs: [] });

  useEffect(() => {
    void store.load().then(setFollows);
  }, [store]);

  const change: FollowsContextValue["change"] = (action) => void action(store).then(setFollows);

  return <FollowsContext.Provider value={{ follows, change }}>{children}</FollowsContext.Provider>;
}

export function useFollows(): FollowsContextValue {
  const value = useContext(FollowsContext);
  if (!value) throw new Error("useFollows needs a FollowsProvider");
  return value;
}

export function useIsFollowingSwimmer(): (swimmer: Swimmer) => boolean {
  const { follows } = useFollows();
  return (swimmer) => {
    const key = swimmerKey(swimmer);
    return key !== follows.me && follows.swimmers.includes(key);
  };
}

export function BookmarkIcon({ size = 12, className }: { size?: number; className?: string }) {
  return (
    <svg className={className} viewBox="0 0 20 20" width={size} height={size} aria-hidden="true">
      <path d="M5 3.5h10v13l-5-3.5-5 3.5z" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinejoin="round" />
    </svg>
  );
}

export function FollowedSwimmerMark() {
  return (
    <span className="followed-swimmer-mark">
      <BookmarkIcon />
      <span className="visually-hidden">Gefolgt</span>
    </span>
  );
}
