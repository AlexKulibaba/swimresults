/**
 * Production Node HTTP server for Coolify deployment.
 * Serves:
 *   - GET /api/health
 *   - GET /api/world-aquatics/competitions
 *   - GET /api/world-aquatics/:id         (ETag / 304 supported)
 *   - GET /api/world-aquatics/:id/stream  (Server-Sent Events for live updates)
 *   - Static Vite frontend from `dist/` with SPA fallback
 */
import { createReadStream, existsSync, statSync } from "node:fs";
import { readFile } from "node:fs/promises";
import http from "node:http";
import { extname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import {
  getUpstreamStats,
  getWorldAquaticsSnapshot,
  listWorldAquaticsCompetitions,
  subscribeCompetition,
} from "./worldAquaticsService.mjs";

const __dirname = fileURLToPath(new URL(".", import.meta.url));
const DIST_DIR = resolve(__dirname, "../dist");
const PORT = Number(process.env.PORT ?? 3000);
const HOST = process.env.HOST ?? "0.0.0.0";
const CORS_ORIGIN = process.env.CORS_ORIGIN ?? "*";

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".ico": "image/x-icon",
  ".woff2": "font/woff2",
};

function sendJson(res, status, payload, extraHeaders = {}) {
  const body = typeof payload === "string" ? payload : JSON.stringify(payload);
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Origin": CORS_ORIGIN,
    ...extraHeaders,
  });
  res.end(body);
}

function parseCompetitionId(raw) {
  const n = Number(raw);
  return Number.isInteger(n) && n > 0 ? n : null;
}

/** Handles `/api/...` routes. Returns true if the request was handled. */
export async function handleApiRequest(req, res) {
  const url = new URL(req.url ?? "/", `http://${req.headers.host ?? "localhost"}`);
  const path = url.pathname;

  if (!path.startsWith("/api/")) return false;

  if (req.method === "OPTIONS") {
    res.writeHead(204, {
      "Access-Control-Allow-Origin": CORS_ORIGIN,
      "Access-Control-Allow-Methods": "GET, OPTIONS",
      "Access-Control-Allow-Headers": "If-None-Match",
    });
    res.end();
    return true;
  }

  if (path === "/api/health") {
    sendJson(res, 200, { ok: true, time: new Date().toISOString(), ...getUpstreamStats() });
    return true;
  }

  if (path === "/api/world-aquatics/competitions") {
    try {
      const list = await listWorldAquaticsCompetitions();
      sendJson(res, 200, list, { "Cache-Control": "public, max-age=300" });
    } catch (err) {
      sendJson(res, 502, { error: err instanceof Error ? err.message : "upstream error" });
    }
    return true;
  }

  const streamMatch = path.match(/^\/api\/world-aquatics\/(\d+)\/stream$/);
  if (streamMatch) {
    const id = parseCompetitionId(streamMatch[1]);
    if (!id) {
      sendJson(res, 400, { error: "invalid competition id" });
      return true;
    }
    res.writeHead(200, {
      "Content-Type": "text/event-stream; charset=utf-8",
      "Cache-Control": "no-cache, no-transform",
      Connection: "keep-alive",
      "X-Accel-Buffering": "no",
      "Access-Control-Allow-Origin": CORS_ORIGIN,
    });
    res.write(": connected\n\n");

    const heartbeat = setInterval(() => {
      res.write(": ping\n\n");
    }, 25_000);

    const unsubscribe = subscribeCompetition(id, (entry) => {
      res.write(
        `event: update\ndata: ${JSON.stringify({
          competitionId: entry.competitionId,
          etag: entry.etag,
          fetchedAt: new Date(entry.fetchedAt).toISOString(),
          isLive: entry.isLive,
        })}\n\n`,
      );
    });

    req.on("close", () => {
      clearInterval(heartbeat);
      unsubscribe();
    });
    return true;
  }

  const meetMatch = path.match(/^\/api\/world-aquatics\/(\d+)$/);
  if (meetMatch) {
    const id = parseCompetitionId(meetMatch[1]);
    if (!id) {
      sendJson(res, 400, { error: "invalid competition id" });
      return true;
    }
    try {
      const force = url.searchParams.get("refresh") === "1";
      const entry = await getWorldAquaticsSnapshot(id, { viewerRefresh: force });
      if (req.headers["if-none-match"] === entry.etag && !force) {
        res.writeHead(304, {
          ETag: entry.etag,
          "Access-Control-Allow-Origin": CORS_ORIGIN,
        });
        res.end();
        return true;
      }
      sendJson(res, 200, entry.json, {
        ETag: entry.etag,
        "Cache-Control": entry.isLive ? "no-cache" : "public, max-age=3600",
        "X-Meet-Live": entry.isLive ? "1" : "0",
      });
    } catch (err) {
      sendJson(res, 502, { error: err instanceof Error ? err.message : "upstream error" });
    }
    return true;
  }

  sendJson(res, 404, { error: "not found" });
  return true;
}

const SHARE_META = `
    <meta property="og:title" content="SwimResults — Starts ansehen" />
    <meta property="og:description" content="Wettkampf-Starts, Laufzeiten und Live-Ergebnisse in SwimResults öffnen." />
    <meta property="og:type" content="website" />
    <meta name="twitter:card" content="summary" />`;

async function serveStatic(req, res) {
  if (!existsSync(DIST_DIR)) {
    res.writeHead(503, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Frontend build not found. Run `npm run build` first.");
    return;
  }

  const url = new URL(req.url ?? "/", `http://${req.headers.host ?? "localhost"}`);
  if (url.pathname === "/s" || url.pathname === "/s/") {
    let html;
    try {
      html = await readFile(join(DIST_DIR, "index.html"), "utf8");
    } catch {
      res.writeHead(503, { "Content-Type": "text/plain; charset=utf-8" });
      res.end("Frontend build not found. Run `npm run build` first.");
      return;
    }
    res.writeHead(200, { "Content-Type": MIME_TYPES[".html"], "Cache-Control": "no-cache" });
    res.end(html.replace("</head>", `${SHARE_META}\n  </head>`));
    return;
  }

  const relPath = decodeURIComponent(url.pathname).replace(/^\/+/, "");
  const candidate = resolve(DIST_DIR, relPath);

  // Prevent path traversal outside DIST_DIR.
  const filePath =
    candidate.startsWith(DIST_DIR) && existsSync(candidate) && statSync(candidate).isFile()
      ? candidate
      : join(DIST_DIR, "index.html");

  const ext = extname(filePath);
  const contentType = MIME_TYPES[ext] ?? "application/octet-stream";
  const cacheControl = filePath.includes(`${join("dist", "assets")}`)
    ? "public, max-age=31536000, immutable"
    : "no-cache";

  res.writeHead(200, {
    "Content-Type": contentType,
    "Cache-Control": cacheControl,
  });
  createReadStream(filePath).pipe(res);
}

const isMain = process.argv[1] && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url));
if (isMain) {
  if (process.env.WA_REPLAY === "1") {
    const { createReplayUpstream, REPLAY_STAGES } = await import("../scripts/wa-replay-upstream.mjs");
    const replay = await createReplayUpstream({ competitionId: 5052 });
    process.env.WA_UPSTREAM_BASE = replay.url;
    process.on("SIGUSR2", () => {
      const next = REPLAY_STAGES[REPLAY_STAGES.indexOf(replay.stage) + 1];
      if (next) replay.setStage(next);
      console.log(`${new Date().toISOString()} replay=${replay.stage}`);
    });
  }
  const server = http.createServer(async (req, res) => {
    const handled = await handleApiRequest(req, res);
    if (!handled) await serveStatic(req, res);
  });

  server.listen(PORT, HOST, () => {
    console.log(`Swimresults server listening on http://${HOST}:${PORT}`);
  });
}
