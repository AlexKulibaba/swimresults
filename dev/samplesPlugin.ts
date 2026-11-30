import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import type { Plugin } from "vite";
// @ts-expect-error ESM server module has no .d.ts
import { handleApiRequest } from "../server/index.mjs";

const ROUTE = "/__samples/";

/**
 * Dev server only:
 * - lists and serves the local meet files in `samples/` so they can be loaded with one click, and
 * - mounts the exact same `/api/...` handlers used in production (`server/index.mjs`) so live World Aquatics
 *   competitions + SSE streaming work identically in `npm run dev` and Coolify production.
 * `apply: "serve"` keeps this middleware out of static builds.
 */
export function samplesPlugin(samplesDir: string): Plugin {
  return {
    name: "swimresults:dev-samples",
    apply: "serve",
    configureServer(server) {
      server.middlewares.use(ROUTE, (req, res) => {
        const files = readdirSync(samplesDir)
          .filter((file) => /\.(lxf|lef|json)$/i.test(file))
          .sort();
        const requested = decodeURIComponent((req.url ?? "/").slice(1));

        if (requested === "") {
          res.setHeader("Content-Type", "application/json");
          res.end(JSON.stringify(files));
        } else if (files.includes(requested)) {
          res.setHeader("Content-Type", "application/octet-stream");
          res.end(readFileSync(join(samplesDir, requested)));
        } else {
          res.statusCode = 404;
          res.end();
        }
      });

      server.middlewares.use((req, res, next) => {
        if (!req.url?.startsWith("/api/")) {
          next();
          return;
        }
        void handleApiRequest(req, res).then((handled: boolean) => {
          if (!handled) next();
        });
      });
    },
  };
}
