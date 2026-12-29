// Loopback-only QA. Synthetic invite capabilities appear in the rendered link,
// never in the server's console output or command arguments.
import { execFileSync } from "node:child_process";
import { createServer, request as proxy } from "node:http";
import { randomBytes, randomUUID } from "node:crypto";
import { call, login, createEntry } from "./multiplayer_live_test.mjs";
import { buildShareEmailHandler } from "../functions/multiplayer-share-email/handler.mjs";

const port = 55566;
const backend = "http://127.0.0.1:55540";
const mail = "http://127.0.0.1:55543";
const suffix = randomUUID();
const [author, recipient] = await Promise.all([
  login(`avery-invitation-113-${suffix}@kebab.example`),
  login(`blake-invitation-113-${suffix}@kebab.example`)
]);

async function create(name, title, email) {
  const entry = await createEntry(call, author, title);
  const token = randomBytes(32).toString("base64url");
  const id = await call("/rest/v1/rpc/multiplayer_create_invitation_113", {
    method: "POST", jwt: author.jwt, body: {
      p_entry_id: entry, p_email: email, p_opaque_token: token, p_mutation_id: randomUUID()
    }
  });
  return [name, { entry, token, id }];
}

const offers = Object.fromEntries(await Promise.all([
  create("recipient", "Invitation 113 conversation", recipient.email),
  create("offline", "Invitation 113 offline conversation", recipient.email),
  create("universal", "Invitation 113 HTTPS conversation", null),
  create("new-account", "Invitation 113 welcome conversation", `new-invitation-113-${suffix}@kebab.example`),
  create("expiry", "Expired invitation fixture", recipient.email)
]));
execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538", "-U", "postgres", "-d", "postgres",
  "-v", `id=${offers.expiry.id}`], {
  input: "update kebab_private.multiplayer_entry_invitations set expires_at = now() - interval '1 minute' where id = :'id'::uuid;",
  stdio: ["pipe", "ignore", "ignore"]
});
let offline = false;

const share = buildShareEmailHandler({
  async prepare(authorization, body, invitation) {
    return { id: await call(invitation
      ? "/rest/v1/rpc/multiplayer_prepare_invitation_email_113"
      : "/rest/v1/rpc/multiplayer_prepare_email_share", { method: "POST", jwt: authorization.slice(7), body }) };
  },
  async deliver() {},
  async record(id, invitation) {
    const name = invitation ? "multiplayer_record_invitation_sent_113" : "multiplayer_record_email_share_sent";
    execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538",
      "-U", "postgres", "-d", "postgres", "-v", `id=${id}`], {
      input: `select public.${name}(:'id'::uuid);`, stdio: ["pipe", "ignore", "ignore"]
    });
  }
});

const server = createServer(async (req, res) => {
  try {
    const pathname = new URL(req.url, backend).pathname;
    if (pathname === "/open-universal") {
      res.setHeader("Referrer-Policy", "no-referrer");
      res.setHeader("Content-Type", "text/html; charset=utf-8");
      res.setHeader("Cache-Control", "no-store");
      return res.end(`<!doctype html><meta name="viewport" content="width=device-width"><a href="https://guser4579.github.io/kebab/#${offers.universal.token}">Open universal-link fixture</a>`);
    }
    const match = /^\/open-invitation\/([a-z-]+)$/.exec(pathname);
    if (match && Object.hasOwn(offers, match[1])) {
      const offer = offers[match[1]];
      res.setHeader("Content-Type", "text/html; charset=utf-8");
      res.setHeader("Cache-Control", "no-store");
      res.setHeader("Referrer-Policy", "no-referrer");
      return res.end(`<!doctype html><meta name="viewport" content="width=device-width"><a href="kebab-multiplayer://invite/${offer.token}">Open invitation fixture</a>`);
    }
    if (pathname === "/__test/invitation/revoke") {
      await call("/rest/v1/rpc/multiplayer_revoke_invitation_113", {
        method: "POST", jwt: author.jwt, body: {
          p_invite_id: offers.recipient.id, p_mutation_id: randomUUID()
        }
      });
      return res.end("OK");
    }
    if (pathname === "/__test/invitation/new-email") {
      return res.end(`new-invitation-113-${suffix}@kebab.example`);
    }
    if (pathname === "/__test/network/down" || pathname === "/__test/network/up") {
      offline = pathname.endsWith("/down");
      return res.end("OK");
    }
    if (offline) return req.socket.destroy();
    if (pathname === "/functions/v1/multiplayer-share-email") {
      const chunks = [];
      for await (const chunk of req) chunks.push(chunk);
      const body = Buffer.concat(chunks);
      const response = await share(new Request(backend + pathname, { method: "POST", headers: req.headers, body }));
      res.writeHead(response.status, Object.fromEntries(response.headers));
      return res.end(Buffer.from(await response.arrayBuffer()));
    }
    const target = new URL(req.url, backend);
    const upstream = proxy(target, { method: req.method, headers: req.headers }, upstreamResponse => {
      res.writeHead(upstreamResponse.statusCode, upstreamResponse.headers);
      upstreamResponse.pipe(res);
    });
    upstream.on("error", () => res.writeHead(502).end());
    req.pipe(upstream);
  } catch {
    res.writeHead(503).end();
  }
});

server.listen(port, "127.0.0.1", () => console.log("Synthetic invitation fixtures ready on loopback."));
