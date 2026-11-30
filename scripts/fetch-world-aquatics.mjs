#!/usr/bin/env node
/**
 * Fetches a World Aquatics swimming competition (schedule, start lists, live/official results & splits)
 * and writes a `world-aquatics-v1` JSON snapshot that Swimresults opens directly.
 *
 * Usage:
 *   node scripts/fetch-world-aquatics.mjs [competitionId] [outputPath]
 *
 * Default:
 *   competitionId = 5052 (World Aquatics Swimming Championships (25m) – Beijing 2026)
 *   outputPath    = samples/world-champs-2026-beijing.wa.json
 */
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";

const API_BASE = "https://api.worldaquatics.com/fina";
const DEFAULT_COMPETITION_ID = 5052;
const DEFAULT_OUTPUT = "samples/world-champs-2026-beijing.wa.json";

async function fetchJson(url) {
  const res = await fetch(url, { headers: { Accept: "application/json" } });
  if (!res.ok) throw new Error(`HTTP ${res.status} fetching ${url}`);
  return res.json();
}

async function main() {
  const competitionId = Number(process.argv[2] ?? DEFAULT_COMPETITION_ID);
  const outPath = resolve(process.argv[3] ?? DEFAULT_OUTPUT);

  if (!Number.isInteger(competitionId) || competitionId <= 0) {
    console.error("Invalid competitionId:", process.argv[2]);
    process.exit(1);
  }

  console.log(`Fetching World Aquatics competition ${competitionId} …`);
  const competition = await fetchJson(`${API_BASE}/competitions/${competitionId}/events`);
  const swimming = (competition.Sports ?? []).find((s) => s.Code === "SW");
  const disciplines = (swimming?.DisciplineList ?? []).filter((d) => !/\brelay\b|4x\d+/i.test(d.DisciplineName));

  console.log(`${competition.Name}: ${disciplines.length} individual events`);

  // Fetch discipline event details in small concurrent batches so we stay polite to the API.
  const BATCH_SIZE = 6;
  const events = [];
  for (let i = 0; i < disciplines.length; i += BATCH_SIZE) {
    const batch = disciplines.slice(i, i + BATCH_SIZE);
    const results = await Promise.all(
      batch.map((d) => fetchJson(`${API_BASE}/events/${d.Id}`)),
    );
    events.push(...results);
    process.stdout.write(`  fetched ${Math.min(i + BATCH_SIZE, disciplines.length)}/${disciplines.length}\r`);
  }
  console.log("");

  const snapshot = {
    format: "world-aquatics-v1",
    competitionId,
    fetchedAt: new Date().toISOString(),
    competition,
    events,
  };

  mkdirSync(dirname(outPath), { recursive: true });
  writeFileSync(outPath, JSON.stringify(snapshot));
  const kb = Math.round(Buffer.byteLength(JSON.stringify(snapshot)) / 1024);
  console.log(`Wrote ${outPath} (${kb} KB)`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
