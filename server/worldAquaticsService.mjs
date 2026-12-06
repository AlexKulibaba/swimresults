/**
 * Shared World Aquatics live-data service with:
 * - In-memory caching with adaptive TTL (15s for live meets, 1h for finished meets)
 * - In-flight request coalescing (N concurrent clients -> 1 upstream fetch)
 * - Smart incremental refresh (only re-fetches today's / unfinished disciplines during live meets)
 * - Content hashing for ETag / 304 Not Modified and SSE change detection
 * - Shared SSE fan-out broadcaster (single poller per watched competition, auto-stops when 0 listeners)
 *
 * Upstream sits behind a CDN that caches every response for 60s and sends no validators,
 * so polling faster than the CDN cache buys nothing (see docs/adr/0003).
 */
import { createHash } from "node:crypto";

const DEFAULT_WA_API_BASE = "https://api.worldaquatics.com/fina";
const COMPETITIONS_TTL_MS = 15 * 60 * 1000;
const LIVE_MEET_TTL_MS = 15 * 1000;
const STATIC_MEET_TTL_MS = 60 * 60 * 1000;
const DEFAULT_POLL_INTERVAL_MS = 15 * 1000;
const MEET_CACHE_LIMIT = 8;

// Read at call time so tests and local replays can point at a fake upstream.
const upstreamBase = () => process.env.WA_UPSTREAM_BASE ?? DEFAULT_WA_API_BASE;
const pollIntervalMs = () => Number(process.env.WA_POLL_INTERVAL_MS) || DEFAULT_POLL_INTERVAL_MS;

let upstreamRequests = 0;

/** Upstream request count and active pollers, for /api/health and the fan-out tests. */
export function getUpstreamStats() {
  return { upstreamRequests, pollingCompetitions: [...sseRooms.keys()].filter((id) => sseRooms.get(id)?.timer) };
}

/** @type {{ data: unknown; fetchedAt: number } | null} */
let competitionsCache = null;
/** @type {Promise<unknown> | null} */
let competitionsInFlight = null;

/**
 * @typedef {{
 *   competitionId: number;
 *   competition: any;
 *   eventsById: Map<string, any>;
 *   disciplineOrder: string[];
 *   json: string;
 *   etag: string;
 *   fetchedAt: number;
 *   isLive: boolean;
 * }} MeetCacheEntry
 */

/** @type {Map<number, MeetCacheEntry>} */
const meetCache = new Map();
/** @type {Map<number, Promise<MeetCacheEntry>>} */
const meetInFlight = new Map();

/**
 * @typedef {{
 *   listeners: Set<(entry: MeetCacheEntry) => void>;
 *   timer: ReturnType<typeof setInterval> | null;
 *   lastEtag: string | undefined;
 * }} SseRoom
 */
/** @type {Map<number, SseRoom>} */
const sseRooms = new Map();

// A rate limit applies to this service, not just the viewer who triggered it.
let retryAt = 0;
let backoffMs = 0;
async function fetchJson(url) {
  if (Date.now() < retryAt) throw new Error("World Aquatics upstream is backing off");
  upstreamRequests += 1;
  let res;
  try {
    res = await fetch(url, {
      signal: AbortSignal.timeout(15_000),
      headers: { Accept: "application/json", "User-Agent": "Swimresults/1.0" },
    });
    if (!res.ok) throw new Error(`Upstream HTTP ${res.status} for ${url}`);
    const data = await res.json();
    if (Date.now() >= retryAt) {
      retryAt = 0;
      backoffMs = 0;
    }
    return data;
  } catch (error) {
    if (!res || res.status === 429 || res.status >= 500) {
      const retry = res?.headers.get("retry-after");
      const delay = retry && /^\d+$/.test(retry) ? Number(retry) * 1000 : Date.parse(retry ?? "") - Date.now();
      if (Date.now() >= retryAt) backoffMs = Math.min(300_000, Math.max(pollIntervalMs(), backoffMs * 2));
      retryAt = Math.max(retryAt, Date.now() + Math.max(backoffMs, delay || 0));
    }
    throw error;
  }
}

function isCompetitionLiveWindow(competition) {
  if (competition?.IsLive === true) {
    // Also verify date window (World Aquatics occasionally leaves IsLive=true on old meets).
    const now = Date.now();
    const from = Date.parse(competition.From ?? "");
    const to = Date.parse(competition.To ?? "");
    if (Number.isFinite(from) && Number.isFinite(to)) {
      const twoDays = 2 * 24 * 60 * 60 * 1000;
      return now >= from - twoDays && now <= to + twoDays;
    }
    return true;
  }
  const now = Date.now();
  const from = Date.parse(competition?.From ?? "");
  const to = Date.parse(competition?.To ?? "");
  if (Number.isFinite(from) && Number.isFinite(to)) {
    const oneDay = 24 * 60 * 60 * 1000;
    return now >= from - oneDay && now <= to + oneDay;
  }
  return false;
}

function hashContent(str) {
  return `"${createHash("sha1").update(str).digest("hex").slice(0, 16)}"`;
}

/** Lists flagship World Aquatics swimming competitions (Worlds, World Cups, Juniors, Olympics). */
export async function listWorldAquaticsCompetitions() {
  if (competitionsCache && Date.now() - competitionsCache.fetchedAt < COMPETITIONS_TTL_MS) {
    return competitionsCache.data;
  }
  if (competitionsInFlight) return competitionsInFlight;

  competitionsInFlight = (async () => {
    const raw = await fetchJson(
      `${upstreamBase()}/competitions?pageSize=40&sort=dateFrom,desc&disciplines=SW&group=FINA`,
    );
    const items = Array.isArray(raw?.content) ? raw.content : Array.isArray(raw) ? raw : [];
    const now = Date.now();
    const oneDay = 24 * 60 * 60 * 1000;

    const mapped = items
      .filter((c) => c && typeof c.id === "number" && (c.disciplines ?? []).includes("SW"))
      .map((c) => {
        const fromMs = Date.parse(c.venueDateFrom ?? c.dateFrom ?? "");
        const toMs = Date.parse(c.venueDateTo ?? c.dateTo ?? "");
        const live = Number.isFinite(fromMs) && Number.isFinite(toMs) && now >= fromMs - oneDay && now <= toMs + oneDay;
        const upcoming = Number.isFinite(fromMs) && now < fromMs - oneDay;
        return {
          id: c.id,
          name: c.name,
          city: c.location?.city ?? "",
          country: c.location?.countryCode ?? "",
          dateFrom: (c.venueDateFrom ?? c.dateFrom ?? "").slice(0, 10),
          dateTo: (c.venueDateTo ?? c.dateTo ?? "").slice(0, 10),
          type: c.competitionType?.name ?? "",
          status: live ? "live" : upcoming ? "upcoming" : "completed",
        };
      })
      // Keep live & recent meets (skip far-future empty shells more than 14 days out).
      .filter((c) => {
        const fromMs = Date.parse(c.dateFrom);
        return !Number.isFinite(fromMs) || fromMs <= now + 14 * oneDay;
      })
      .slice(0, 20);

    competitionsCache = { data: mapped, fetchedAt: Date.now() };
    return mapped;
  })();

  try {
    return await competitionsInFlight;
  } finally {
    competitionsInFlight = null;
  }
}

/**
 * Fetches (or incrementally refreshes) a World Aquatics competition snapshot.
 * Returns cached `MeetCacheEntry` with serialized JSON and ETag.
 * `viewerRefresh` is a viewer asking for fresh data: it shortens the cache to the live TTL
 * but never fetches upstream more often than that, however many viewers ask.
 */
export async function getWorldAquaticsSnapshot(competitionId, { forceRefresh = false, viewerRefresh = false } = {}) {
  const existing = meetCache.get(competitionId);
  if (existing && !forceRefresh) {
    const ttl = existing.isLive || viewerRefresh ? LIVE_MEET_TTL_MS : STATIC_MEET_TTL_MS;
    if (Date.now() - existing.fetchedAt < ttl) {
      return existing;
    }
  }

  const pending = meetInFlight.get(competitionId);
  if (pending) return pending;

  const task = refreshCompetition(competitionId, existing);
  meetInFlight.set(competitionId, task);
  try {
    const entry = await task;
    // Map keeps insertion order: re-inserting marks the entry most recently used.
    meetCache.delete(competitionId);
    meetCache.set(competitionId, entry);
    if (meetCache.size > MEET_CACHE_LIMIT) {
      const oldest = [...meetCache.keys()].find((id) => !sseRooms.has(id));
      if (oldest !== undefined) meetCache.delete(oldest);
    }
    return entry;
  } finally {
    meetInFlight.delete(competitionId);
  }
}

async function refreshCompetition(competitionId, previous) {
  const competition = await fetchJson(`${upstreamBase()}/competitions/${competitionId}/events`);
  const swimming = (competition.Sports ?? []).find((s) => s.Code === "SW");
  const disciplines = swimming?.DisciplineList ?? [];
  const disciplineOrder = disciplines.map((d) => d.Id);

  const isLive = isCompetitionLiveWindow(competition);
  const eventsById = new Map(previous ? previous.eventsById : []);

  // Decide which disciplines actually need fetching:
  // - First load (or missing discipline): fetch all.
  // - Live incremental refresh: only re-fetch disciplines that aren't 100% OFFICIAL yet
  //   (or whose dates include today/yesterday in UTC±12).
  const toFetch = disciplines.filter((d) => {
    if (!previous) return true;
    const prevEvent = eventsById.get(d.Id);
    if (!prevEvent) return true;
    if (!isLive) return false;

    const heatList = d.HeatList ?? [];
    const hasUnfinishedHeat = heatList.some((h) => h.ResultStatus !== "OFFICIAL");
    if (hasUnfinishedHeat) return true;

    const prevHeats = prevEvent.Heats ?? [];
    const prevHadUnfinished = prevHeats.some((h) => !h.IsSummary && h.ResultStatus !== "OFFICIAL");
    return prevHadUnfinished;
  });

  const batchSize = 8;
  for (let i = 0; i < toFetch.length; i += batchSize) {
    const batch = toFetch.slice(i, i + batchSize);
    const loaded = await Promise.all(batch.map((d) => fetchJson(`${upstreamBase()}/events/${d.Id}`)));
    for (const ev of loaded) {
      if (ev?.Id) eventsById.set(ev.Id, ev);
    }
  }

  const orderedEvents = disciplineOrder.map((id) => eventsById.get(id)).filter(Boolean);

  // Hash the stable payload (excluding fetchedAt) so ETag only changes when meet data actually changes.
  const stableCore = JSON.stringify({ competitionId, events: orderedEvents });
  const etag = hashContent(stableCore);
  const fetchedAt = Date.now();

  const snapshot = {
    format: "world-aquatics-v1",
    competitionId,
    fetchedAt: new Date(fetchedAt).toISOString(),
    isLive,
    competition,
    events: orderedEvents,
  };

  return {
    competitionId,
    competition,
    eventsById,
    disciplineOrder,
    json: JSON.stringify(snapshot),
    etag,
    fetchedAt,
    isLive,
  };
}

/**
 * Subscribes a listener to live updates for a competition.
 * Returns an unsubscribe function; stops background polling automatically when 0 listeners remain.
 */
export function subscribeCompetition(competitionId, listener) {
  let room = sseRooms.get(competitionId);
  if (!room) {
    room = { listeners: new Set(), timer: null, lastEtag: meetCache.get(competitionId)?.etag };
    sseRooms.set(competitionId, room);
  }
  room.listeners.add(listener);

  if (!room.timer) {
    room.timer = setInterval(async () => {
      const currentRoom = sseRooms.get(competitionId);
      if (!currentRoom || currentRoom.listeners.size === 0) {
        stopRoom(competitionId);
        return;
      }
      try {
        const entry = await getWorldAquaticsSnapshot(competitionId, { forceRefresh: true });
        // Compare with what this room last broadcast, not the shared cache: a plain snapshot
        // request may already have refreshed the cache, and viewers would miss the change.
        if (entry.etag !== currentRoom.lastEtag) {
          currentRoom.lastEtag = entry.etag;
          for (const cb of currentRoom.listeners) cb(entry);
        }
      } catch {
        // Keep room alive; next tick will retry.
      }
    }, pollIntervalMs());
  }

  return () => {
    const currentRoom = sseRooms.get(competitionId);
    if (!currentRoom) return;
    currentRoom.listeners.delete(listener);
    if (currentRoom.listeners.size === 0) {
      stopRoom(competitionId);
    }
  };
}

function stopRoom(competitionId) {
  const room = sseRooms.get(competitionId);
  if (!room) return;
  if (room.timer) {
    clearInterval(room.timer);
    room.timer = null;
  }
  if (room.listeners.size === 0) {
    sseRooms.delete(competitionId);
  }
}
