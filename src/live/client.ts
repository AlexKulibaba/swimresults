/**
 * Client helpers for the Coolify-deployed Swimresults live backend (`/api/world-aquatics/...`).
 * Base URL defaults to same-origin (`""`), or can be overridden via `VITE_API_BASE` if the frontend
 * and backend are hosted on separate domains.
 */

export interface LiveCompetitionSummary {
  id: number;
  name: string;
  city: string;
  country: string;
  dateFrom: string;
  dateTo: string;
  type: string;
  status: "live" | "upcoming" | "completed";
}

export interface LiveSource {
  kind: "world-aquatics";
  competitionId: number;
}

const API_BASE = ((import.meta.env.VITE_API_BASE as string | undefined) ?? "").replace(/\/+$/, "");

export function apiUrl(path: string): string {
  return `${API_BASE}${path}`;
}

export async function fetchLiveCompetitions(): Promise<LiveCompetitionSummary[]> {
  const res = await fetch(apiUrl("/api/world-aquatics/competitions"));
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const data: unknown = await res.json();
  return Array.isArray(data) ? (data as LiveCompetitionSummary[]) : [];
}

export interface FetchedMeetSnapshot {
  bytes: Uint8Array;
  etag: string | null;
  isLive: boolean;
  notModified: boolean;
}

export async function fetchLiveCompetitionBytes(
  competitionId: number,
  options: { etag?: string | null; forceRefresh?: boolean } = {},
): Promise<FetchedMeetSnapshot> {
  const headers: Record<string, string> = {};
  if (options.etag && !options.forceRefresh) {
    headers["If-None-Match"] = options.etag;
  }
  const query = options.forceRefresh ? "?refresh=1" : "";
  const res = await fetch(apiUrl(`/api/world-aquatics/${competitionId}${query}`), { headers });
  if (res.status === 304) {
    return {
      bytes: new Uint8Array(),
      etag: res.headers.get("etag") ?? options.etag ?? null,
      isLive: true,
      notModified: true,
    };
  }
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const buf = await res.arrayBuffer();
  return {
    bytes: new Uint8Array(buf),
    etag: res.headers.get("etag"),
    isLive: res.headers.get("x-meet-live") !== "0",
    notModified: false,
  };
}

/**
 * Opens an EventSource to `/api/world-aquatics/:id/stream`.
 * Calls `onUpdate` whenever the backend publishes a newer ETag.
 * Returns a cleanup function.
 */
export function subscribeLiveCompetition(
  competitionId: number,
  onUpdate: (info: { etag: string; fetchedAt: string; isLive: boolean }) => void,
  onStatus?: (connected: boolean) => void,
): () => void {
  const source = new EventSource(apiUrl(`/api/world-aquatics/${competitionId}/stream`));
  source.addEventListener("open", () => onStatus?.(true));
  source.addEventListener("error", () => onStatus?.(false));
  source.addEventListener("update", (event) => {
    try {
      const data = JSON.parse((event as MessageEvent<string>).data) as {
        etag: string;
        fetchedAt: string;
        isLive: boolean;
      };
      onUpdate(data);
    } catch {
      // Ignore malformed SSE frames.
    }
  });
  return () => {
    source.close();
  };
}

/** Extracts `LiveSource` metadata if the raw bytes are a `world-aquatics-v1` JSON snapshot. */
export function detectLiveSource(bytes: Uint8Array): LiveSource | null {
  try {
    // Cheap check: JSON starts with '{'
    if (bytes.length === 0 || bytes[0] !== 0x7b) return null;
    const head = new TextDecoder("utf-8").decode(bytes.subarray(0, 512));
    if (!head.includes('"world-aquatics-v1"')) return null;
    const match = head.match(/"competitionId"\s*:\s*(\d+)/);
    if (!match) return null;
    const competitionId = Number(match[1]);
    return Number.isInteger(competitionId) && competitionId > 0
      ? { kind: "world-aquatics", competitionId }
      : null;
  } catch {
    return null;
  }
}
