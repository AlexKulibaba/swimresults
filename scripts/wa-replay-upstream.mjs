#!/usr/bin/env node
/**
 * Fake World Aquatics upstream for replaying a live heat locally and in tests.
 * Serves the three endpoints the server polls, with made-up athletes dated today,
 * and steps one heat through start list -> provisional result -> corrected official result.
 *
 * Usage:
 *   node scripts/wa-replay-upstream.mjs [port]      (Enter advances to the next stage)
 *   WA_UPSTREAM_BASE=http://localhost:4100 npm start
 */
import http from "node:http";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const REPLAY_COMPETITION_ID = 9001;
export const REPLAY_STAGES = ["start-list", "provisional", "corrected"];

const DISCIPLINE_ID = "replay-w100fr";
const ATHLETES = [
  ["ALPHA", "Anna", "GER"],
  ["BRAVO", "Beth", "USA"],
  ["CHARLIE", "Clara", "AUS"],
  ["DELTA", "Dana", "CAN"],
  ["ECHO", "Emma", "JPN"],
  ["FOXTROT", "Fay", "ITA"],
  ["GOLF", "Gina", "NED"],
  ["HOTEL", "Hana", "CHN"],
];
// Hundredths for heat 1, lane 1..8. Lane 7 does not start; lane 8 has no splits published.
const PROVISIONAL = [5412, 5288, 5301, 5250, 5279, 5333, null, 5398];
// The correction swaps the order of lanes 4 and 5.
const CORRECTED = [5412, 5288, 5301, 5291, 5279, 5333, null, 5398];

function today() {
  return new Date().toISOString().slice(0, 10);
}

function formatTime(hundredths) {
  const m = Math.floor(hundredths / 6000);
  const s = ((hundredths % 6000) / 100).toFixed(2).padStart(5, "0");
  return m > 0 ? `${m}:${s}` : s;
}

function results(heatNumber, times) {
  const ranked = (times ?? [])
    .map((t, i) => ({ t, i }))
    .filter((x) => x.t !== null)
    .sort((a, b) => a.t - b.t);
  return ATHLETES.map(([last, first, nat], i) => {
    const id = `replay-${heatNumber}-${i + 1}`;
    const base = {
      PersonId: id,
      GmsId: id,
      FirstName: first,
      LastName: last,
      FullName: `${last} ${first}`,
      NAT: nat,
      Lane: i + 1,
      AthleteResultAge: 20 + i,
      Splits: [],
    };
    if (!times) return base;
    const t = times[i];
    if (t === null) return { ...base, ScoringAbbr: "DNS" };
    const rank = ranked.findIndex((x) => x.i === i) + 1;
    return {
      ...base,
      Time: formatTime(t),
      RT: "0.65",
      Rank: rank,
      HeatRank: rank,
      Splits: i === 7 ? [] : [{ Distance: "50m", Time: formatTime(Math.round(t * 0.48)), Order: 1 }],
    };
  });
}

function heats(stage) {
  const date = today();
  const status = stage === "start-list" ? "START_LIST" : stage === "provisional" ? "UNOFFICIAL" : "OFFICIAL";
  const times = stage === "start-list" ? null : stage === "provisional" ? PROVISIONAL : CORRECTED;
  return [
    { Name: "Heat 1", UnitCode: "01", PhaseName: "Heats", Date: date, Time: "10:00", ResultStatus: status, Results: results(1, times) },
    { Name: "Heat 2", UnitCode: "02", PhaseName: "Heats", Date: date, Time: "10:05", ResultStatus: "START_LIST", Results: results(2, null) },
  ].map((h) => ({ ...h, IsSummary: false, Order: null }));
}

function competition(stage) {
  const date = today();
  return {
    Name: "Replay Championships",
    OfficialName: "Replay Championships",
    From: `${date}T00:00:00`,
    To: `${date}T23:59:59`,
    City: "Replay",
    CountryCode: "GER",
    EventTypeName: "Replay",
    IsLive: true,
    Sports: [
      {
        Code: "SW",
        DisciplineList: [
          {
            Id: DISCIPLINE_ID,
            DisciplineName: "Women's 100m Freestyle",
            Gender: "Women",
            HeatList: heats(stage).map((h) => ({ Name: h.Name, Unit: h.UnitCode, ResultStatus: h.ResultStatus })),
          },
        ],
      },
    ],
  };
}

/** Starts the fake upstream. `url` is what WA_UPSTREAM_BASE should be set to. */
export async function createReplayUpstream({ port = 0, stage = "start-list", competitionId = REPLAY_COMPETITION_ID } = {}) {
  let current = stage;
  let requests = 0;
  const server = http.createServer((req, res) => {
    requests += 1;
    const path = new URL(req.url ?? "/", "http://localhost").pathname;
    const date = today();
    let body;
    if (path === "/competitions") {
      body = {
        content: [
          {
            id: competitionId,
            name: "Replay Championships",
            disciplines: ["SW"],
            dateFrom: date,
            dateTo: date,
            location: { city: "Replay", countryCode: "GER" },
            competitionType: { name: "Replay" },
          },
        ],
      };
    } else if (path === `/competitions/${competitionId}/events`) {
      body = competition(current);
    } else if (path === `/events/${DISCIPLINE_ID}`) {
      body = { Id: DISCIPLINE_ID, DisciplineName: "Women's 100m Freestyle", Gender: "Women", Heats: heats(current) };
    } else {
      res.writeHead(404).end();
      return;
    }
    res.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify(body));
  });
  await new Promise((done) => server.listen(port, "127.0.0.1", done));
  const address = server.address();
  return {
    url: `http://127.0.0.1:${typeof address === "object" && address ? address.port : port}`,
    get stage() {
      return current;
    },
    get requests() {
      return requests;
    },
    setStage(next) {
      if (!REPLAY_STAGES.includes(next)) throw new Error(`Unknown stage ${next}`);
      current = next;
    },
    close: () => new Promise((done) => server.close(() => done(undefined))),
  };
}

const isMain = process.argv[1] && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url));
if (isMain) {
  const upstream = await createReplayUpstream({ port: Number(process.argv[2] ?? 4100) });
  const log = () => console.log(`${new Date().toISOString()} stage=${upstream.stage} requests=${upstream.requests}`);
  console.log(`Fake World Aquatics upstream on ${upstream.url}, competition ${REPLAY_COMPETITION_ID} (Enter advances the stage)`);
  console.log("Press Enter to advance: start-list -> provisional -> corrected.");
  log();
  process.stdin.on("data", () => {
    const next = REPLAY_STAGES[REPLAY_STAGES.indexOf(upstream.stage) + 1];
    if (next) upstream.setStage(next);
    log();
  });
}
