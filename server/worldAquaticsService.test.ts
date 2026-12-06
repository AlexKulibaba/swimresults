import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
// @ts-expect-error -- plain ESM script without type declarations
import { createReplayUpstream } from "../scripts/wa-replay-upstream.mjs";
// @ts-expect-error -- plain ESM module without type declarations
import { getUpstreamStats, getWorldAquaticsSnapshot, subscribeCompetition } from "./worldAquaticsService.mjs";

interface Entry {
  etag: string;
  json: string;
}
interface Upstream {
  url: string;
  requests: number;
  setStage(stage: string): void;
  close(): Promise<void>;
}

const INTERVAL = 1000;
let nextCompetitionId = 9100;

beforeAll(() => {
  process.env.WA_POLL_INTERVAL_MS = String(INTERVAL);
});
afterAll(() => {
  delete process.env.WA_POLL_INTERVAL_MS;
  delete process.env.WA_UPSTREAM_BASE;
});

describe("shared World Aquatics polling", () => {
  let upstream: Upstream;
  let competitionId: number;

  beforeEach(async () => {
    vi.useFakeTimers({ toFake: ["setInterval", "clearInterval"] });
    competitionId = nextCompetitionId++;
    upstream = await createReplayUpstream({ competitionId });
    process.env.WA_UPSTREAM_BASE = upstream.url;
  });
  afterEach(async () => {
    vi.useRealTimers();
    await upstream.close();
  });

  /** Fires one poll and waits for its fetch and broadcast to finish. */
  async function tick() {
    vi.advanceTimersByTime(INTERVAL);
    // The poll has started its fetch synchronously. A forced call skips the cache and joins
    // that in-flight request instead of starting another one.
    await getWorldAquaticsSnapshot(competitionId, { forceRefresh: true });
    await Promise.resolve();
  }

  /** Watches start list -> provisional -> corrected with `viewers` listeners, then leaves. */
  async function watchCorrection(viewers: number) {
    const received: Entry[][] = Array.from({ length: viewers }, () => []);
    const leave = received.map((inbox) => subscribeCompetition(competitionId, (e: Entry) => inbox.push(e)));
    await tick();
    upstream.setStage("provisional");
    await tick();
    upstream.setStage("corrected");
    await tick();
    await tick();
    const requests = upstream.requests;
    for (const unsubscribe of leave) unsubscribe();
    return { received, requests };
  }

  it("makes the same upstream requests for 1 and 100 viewers", async () => {
    const one = await watchCorrection(1);
    await upstream.close();
    competitionId = nextCompetitionId++;
    upstream = await createReplayUpstream({ competitionId });
    process.env.WA_UPSTREAM_BASE = upstream.url;
    const hundred = await watchCorrection(100);
    expect(hundred.requests).toBe(one.requests);
  });

  it("delivers the correction to every viewer exactly once per change", async () => {
    const { received } = await watchCorrection(100);
    for (const inbox of received) {
      expect(inbox).toHaveLength(3);
      expect(JSON.parse(inbox[2]!.json).events[0].Heats[0].ResultStatus).toBe("OFFICIAL");
    }
  });

  it("stops polling after the last viewer leaves", async () => {
    await watchCorrection(3);
    expect(getUpstreamStats().pollingCompetitions).not.toContain(competitionId);
    const before = upstream.requests;
    vi.advanceTimersByTime(INTERVAL * 5);
    expect(upstream.requests).toBe(before);
  });

  it("still broadcasts a change that a snapshot request fetched first", async () => {
    const inbox: Entry[] = [];
    const leave = subscribeCompetition(competitionId, (e: Entry) => inbox.push(e));
    await tick();
    upstream.setStage("provisional");
    await getWorldAquaticsSnapshot(competitionId, { forceRefresh: true });
    await tick();
    leave();
    expect(inbox).toHaveLength(2);
    expect(inbox[1]!.etag).not.toBe(inbox[0]!.etag);
  });

  it("lets viewer refreshes reach upstream at most once per live TTL", async () => {
    await getWorldAquaticsSnapshot(competitionId, { viewerRefresh: true });
    const before = upstream.requests;
    await Promise.all(
      Array.from({ length: 100 }, () => getWorldAquaticsSnapshot(competitionId, { viewerRefresh: true })),
    );
    expect(upstream.requests).toBe(before);
  });
});
