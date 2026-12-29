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
  login(`avery-invitation-114-${suffix}@kebab.example`),
  login(`blake-invitation-114-${suffix}@kebab.example`)
]);

async function create(name, title) {
  const entry = await createEntry(call, author, title);
  const token = randomBytes(32).toString("base64url");
  await call("/rest/v1/rpc/multiplayer_create_invitation_114", {
    method: "POST", jwt: author.jwt, body: {
      p_entry_id: entry, p_opaque_token: token, p_mutation_id: randomUUID()
    }
  });
  return [name, { entry, token }];
}

const offers = Object.fromEntries(await Promise.all([
  create("recipient", "First invitation teaser. " + "A longer synthetic entry. ".repeat(22)),
  create("second", "Invitation 114 second conversation"),
  create("offline", "Invitation 114 offline conversation"),
  create("universal", "Invitation 114 HTTPS conversation"),
  create("new-account", "Invitation 114 welcome conversation"),
  create("expiry", "Expired invitation fixture")
]));
const extendedActivity = process.argv.includes("--extended-activity");
const collectionFixtureID = randomUUID();
if (extendedActivity) {
  // Real inbox rows let the native test scroll before pushing and popping.
  execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538",
    "-U", "postgres", "-d", "postgres", "-v", `owner=${author.id}`, "-v", `id=${collectionFixtureID}`], {
    input: "insert into public.collections(id, name, created_by) values (:'id'::uuid, 'Sheet fixture', :'owner'::uuid);",
    stdio: ["pipe", "ignore", "ignore"]
  });
  for (let index = 0; index < 28; index++) {
    const root = await createEntry(call, author, `Activity navigation fixture ${index}`);
    await call("/rest/v1/rpc/multiplayer_share_with_email", {
      method: "POST", jwt: author.jwt, body: {
        p_entry_id: root, p_email: recipient.email, p_mutation_id: randomUUID(),
        p_opaque_token: randomBytes(32).toString("base64url")
      }
    });
  }
}
execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538", "-U", "postgres", "-d", "postgres",
  "-v", `entry=${offers.expiry.entry}`], {
  input: `update kebab_private.multiplayer_reusable_invitations i set expires_at = now() - interval '1 minute'
    from public.multiplayer_share_contexts c where c.id = i.context_id and c.root_entry_id = :'entry'::uuid;`,
  stdio: ["pipe", "ignore", "ignore"]
});
let offline = false;
let failActivity = false;

const share = buildShareEmailHandler({
  async prepare(authorization, body, invitation) {
    const name = invitation === 114 ? "multiplayer_prepare_invitation_email_114"
      : invitation === 113 ? "multiplayer_prepare_invitation_email_113" : "multiplayer_prepare_email_share";
    return { id: await call(`/rest/v1/rpc/${name}`, { method: "POST", jwt: authorization.slice(7), body }) };
  },
  async deliver() {},
  async record(id, invitation) {
    const name = invitation === 114 ? "multiplayer_record_invitation_sent_114"
      : invitation === 113 ? "multiplayer_record_invitation_sent_113" : "multiplayer_record_email_share_sent";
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
    if (pathname === "/__test/invitation/new-email") {
      return res.end(`new-invitation-114-${suffix}@kebab.example`);
    }
    if (pathname === "/__test/network/down" || pathname === "/__test/network/up") {
      offline = pathname.endsWith("/down");
      return res.end("OK");
    }
    if (offline) return req.socket.destroy();
    const activityFixture = /^\/__test\/activity\/(slow-failure|normal)$/.exec(pathname);
    if (extendedActivity && activityFixture) {
      failActivity = activityFixture[1] === "slow-failure";
      return res.end("OK");
    }
    if (extendedActivity && failActivity && pathname === "/rest/v1/rpc/multiplayer_activity_with_identity") {
      await new Promise(resolve => setTimeout(resolve, 2200));
      res.writeHead(503, { "Content-Type": "application/json" });
      return res.end(JSON.stringify({ code: "PGRST000", message: "Temporary fixture outage" }));
    }
    let editorUpdate;
    if (extendedActivity && pathname === "/rest/v1/rpc/kebab_editor_update_107") {
      const chunks = [];
      for await (const chunk of req) chunks.push(chunk);
      editorUpdate = Buffer.concat(chunks);
      if (JSON.parse(editorUpdate).p_content?.includes("Conflict fixture, Build 115")) {
        res.writeHead(409, { "Content-Type": "application/json" });
        return res.end(JSON.stringify({ code: "PT409", message: "Fixture revision conflict" }));
      }
    }
    if (extendedActivity && pathname === "/rest/v1/rpc/get_my_collections" && req.headers.authorization) {
      // The local schema's stub lacks the two computed production fields.
      const viewer = await call("/auth/v1/user", { jwt: req.headers.authorization.slice(7) });
      const rows = viewer.id === author.id ? [{
        id: collectionFixtureID, name: "Sheet fixture", parent_id: null,
        item_count: 0, updated_at: new Date().toISOString()
      }] : [];
      res.setHeader("Content-Type", "application/json");
      return res.end(JSON.stringify(rows));
    }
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
    if (editorUpdate) upstream.end(editorUpdate);
    else req.pipe(upstream);
  } catch {
    res.writeHead(503).end();
  }
});

server.listen(port, "127.0.0.1", () => console.log("Synthetic invitation fixtures ready on loopback."));
