import { createReadStream } from "node:fs";
import { readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { inviteTokenFromPath } from "./public/assets/invite.js";

const root = dirname(fileURLToPath(import.meta.url));
const publicRoot = join(root, "public");

const securityHeaders = Object.freeze({
  "Cache-Control": "no-store, private, max-age=0",
  "Content-Security-Policy": "default-src 'none'; style-src 'self'; script-src 'self'; img-src blob:; connect-src https://bjhyaqjimicxtgulvnrl.supabase.co; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
  "Cross-Origin-Opener-Policy": "same-origin",
  "Referrer-Policy": "no-referrer",
  "X-Content-Type-Options": "nosniff",
  "X-Frame-Options": "DENY",
  "X-Robots-Tag": "noindex, nofollow, noarchive, nosnippet, noimageindex"
});

function respond(res, status, contentType, body) {
  res.writeHead(status, { ...securityHeaders, "Content-Type": contentType });
  res.end(body);
}

function streamAsset(res, path, contentType) {
  res.writeHead(200, { ...securityHeaders, "Content-Type": contentType });
  createReadStream(path)
    .on("error", () => respond(res, 500, "text/plain; charset=utf-8", "Unavailable"))
    .pipe(res);
}

export function createInviteServer() {
  return createServer(async (req, res) => {
    try {
      const requestURL = new URL(req.url ?? "/", "http://local.invalid");
      if (req.method !== "GET" || requestURL.search ||
          (requestURL.pathname !== "/" && !inviteTokenFromPath(requestURL.pathname))) {
        if (req.method === "GET" && ["", "?v=114"].includes(requestURL.search) && ["/assets/invite.js", "/invite/assets/invite.js"].includes(requestURL.pathname)) {
          streamAsset(res, join(publicRoot, "assets", "invite.js"), "text/javascript; charset=utf-8");
          return;
        }
        if (req.method === "GET" && ["", "?v=114"].includes(requestURL.search) && ["/assets/invite.css", "/invite/assets/invite.css"].includes(requestURL.pathname)) {
          streamAsset(res, join(publicRoot, "assets", "invite.css"), "text/css; charset=utf-8");
          return;
        }
        respond(res, 404, "text/plain; charset=utf-8", "Not found");
        return;
      }

      const html = await readFile(join(publicRoot, "index.html"));
      respond(res, 200, "text/html; charset=utf-8", html);
    } catch {
      // Deliberately omit the request URL and token from errors and logs.
      respond(res, 500, "text/plain; charset=utf-8", "Unavailable");
    }
  });
}

const launchedDirectly = process.argv[1]
  && import.meta.url === pathToFileURL(process.argv[1]).href;

if (launchedDirectly) {
  const port = Number.parseInt(process.env.PORT ?? "4173", 10);
  createInviteServer().listen(Number.isFinite(port) ? port : 4173, "127.0.0.1");
}
