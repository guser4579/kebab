// Loopback QA: Supabase reads and share RPCs use the real local contracts.
// Mail goes to Mailpit and the supplied JPEG stands in for hosted Storage.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { readFile } from "node:fs/promises";
import { createServer, request as proxyRequest } from "node:http";
import { buildShareEmailHandler, inviteEmail } from "../functions/multiplayer-share-email/handler.mjs";
import { runClient101Contract } from "./multiplayer_client_101_test.mjs";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
const loopback = `http://127.0.0.1:${gateway}`;
const proxyPort = Number(process.env.KEBAB_VISUAL_PROXY_PORT ?? gateway + 12);
const mail = `http://127.0.0.1:${gateway + 3}`;
const feedPageRPCs = new Set([
  "/rest/v1/rpc/multiplayer_feed_page_with_identity",
  "/rest/v1/rpc/multiplayer_feed_page_102",
  "/rest/v1/rpc/multiplayer_feed_page_130",
  "/rest/v1/rpc/multiplayer_scoped_page_102",
]);
const psql = (sql) => execFileSync("psql", ["-XAt", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1",
  "-p", String(gateway - 2), "-U", "postgres", "-d", "postgres", "-c", sql], { encoding: "utf8" }).trim();

function rpc(user, name, body) {
  return call(`/rest/v1/rpc/multiplayer_${name}`, { method: "POST", jwt: user.jwt, body });
}

async function profile(user, displayName, avatar = null) {
  await call("/rest/v1/profiles", {
    method: "POST", jwt: user.jwt,
    body: { id: user.id, email: user.email, display_name: displayName, avatar_url: avatar }
  });
}

async function seedVisual(build = 101) {
  const suffix = randomUUID().slice(0, 8);
  const [author, recipient] = await Promise.all(
    ["avery", "blake"].map(name => login(`${name}-visual-${build}-${suffix}@kebab.example`))
  );
  const avatar = `${author.id}/avatar-${randomUUID()}.jpg`;
  const oldURL = "https://bjhyaqjimicxtgulvnrl.supabase.co/storage/v1/object/public/entry-images/" + avatar;
  await profile(author, build >= 102 ? "Avery Calderón Montgomery Rivera" : "Avery Fox", build >= 102 ? oldURL : avatar);
  await profile(recipient, "Blake Woods");
  const older = Array.from({ length: 84 }, (_, index) => ({
    user_id: author.id, content: `Build ${build} history item ${String(index + 1).padStart(2,"0")}`
  }));
  await call("/rest/v1/entries", { jwt: author.jwt, method: "POST", body: older });
  if (build >= 102) {
    const media = await createEntry(call, author, `Build ${build} media context`);
    await call(`/rest/v1/entries?id=eq.${media}`, { method: "PATCH", jwt: author.jwt,
      body: { attachments: [{ type: "image", url: avatar }] } });
    await createEntry(call, author, "A reply to the private photo", media);
  }
  const title = build >= 102 ? `Build ${build} shared checklist` : "Weekend checklist";
  const root = await createEntry(call, author, title + "\n- [ ] Water\n- [x] Map");
  const { context_id } = await rpc(author, "share_with_email", {
    p_entry_id: root, p_email: recipient.email, p_opaque_token: randomBytes(32).toString("base64url"),
    p_mutation_id: randomUUID()
  });
  async function append(user, parent, content) {
    const id = randomUUID();
    await rpc(user, "append_reply", {
      p_context_id: context_id, p_entry_id: id, p_parent_id: parent, p_content: content, p_mutation_id: id
    });
    return id;
  }
  const comment = await append(recipient, root, build >= 102
    ? "Blake’s long comment\nAn equipment list should keep its replies attached, even when the body wraps over several lines at larger text sizes."
    : "Blake’s comment");
  const reply = await append(author, comment, "Avery’s nested reply");
  if (build >= 103) {
    const deep = await append(recipient, reply, "Blake’s third level reply");
    const deeper = await append(author, deep, "Avery’s fourth level reply");
    await append(recipient, deeper, "Blake’s fifth level reply");
    await append(recipient, comment, "Blake’s nested sibling");
    await append(author, root, "Avery’s top-level sibling");
  }
  const personal = await createEntry(call, author, `Build ${build} personal post`);
  if (build >= 102) {
    await call("/rest/v1/entry_reminders", { method: "POST", jwt: author.jwt, body: {
      entry_id: personal, user_id: author.id, mode: "scheduled",
      fire_at: new Date(Date.now() + 86_400_000).toISOString()
    } });
  }
  await createEntry(call, recipient, `Build ${build} initials post`);
  console.log(JSON.stringify({ author: author.email, recipient: recipient.email, root }));
}

function buildGateway(avatar) {
  const sent = new Set();
  const imageTickets = new Set();
  const stats = { historyPages: 0, avatarSignatures: 0, rowIdentityRequests: 0, entryReads: 0, checklistWrites: 0, checklistReceipts: 0 };
  let offline = false;
  let avatarMode = "normal";
  let checklistDelay = false;
  const emailShare = buildShareEmailHandler({
    async prepare(authorization, body) {
      const response = await fetch(loopback + "/rest/v1/rpc/multiplayer_prepare_email_share", {
        method: "POST", headers: { Authorization: authorization, "Content-Type": "application/json" },
        body: JSON.stringify(body)
      });
      const data = await response.json();
      return response.ok ? { id: data } : { error: data.code };
    },
    async deliver({ id, email, opaqueToken }) {
      if (sent.has(id)) return;
      const message = inviteEmail({
        from: "local@kebab.example", email, opaqueToken, inviteURL: "https://guser4579.github.io/kebab/"
      });
      execFileSync("mailpit", ["sendmail", "-S", `127.0.0.1:${gateway + 4}`, "-f", message.from, email], {
        input: `From: ${message.from}\r\nTo: ${email}\r\nSubject: ${message.subject}\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n${message.text}`
      });
      sent.add(id);
    },
    async record(id) {
      assert.match(id, /^[a-f\d-]{36}$/i);
      assert.equal(psql(`select public.multiplayer_record_email_share_sent('${id}'::uuid)`), "t");
    }
  });

  return createServer(async (req, res) => {
    const path = new URL(req.url, loopback).pathname;
    if (path === "/__test/stats") return res.end(JSON.stringify(stats));
    if (path === "/__test/network/up" || path === "/__test/network/down") {
      offline = path.endsWith("/down");
      return res.end("OK");
    }
    if (["/normal", "/delay", "/fail"].some(mode => path === "/__test/avatars" + mode)) {
      avatarMode = path.split("/").at(-1);
      return res.end("OK");
    }
    if (["/delay", "/normal"].some(mode => path === "/__test/checklists" + mode)) {
      checklistDelay = path.endsWith("/delay");
      return res.end("OK");
    }
    if (offline) return req.socket.destroy();
    if (path.endsWith("/multiplayer_entries_102") && new URL(req.url, loopback).searchParams.has("id")) stats.entryReads++;
    const checklist = path.endsWith("/rpc/multiplayer_set_checklist_item_102");
    if (checklist) stats.checklistWrites++;
    if (feedPageRPCs.has(path)) {
      let cursorRequest = "";
      req.on("data", chunk => { cursorRequest += chunk; });
      req.on("end", () => {
        if (cursorRequest.includes('"p_before_order_at"')) stats.historyPages++;
      });
    }
    if (path.endsWith("/rpc/multiplayer_entry_identity")) stats.rowIdentityRequests++;
    try {
      if (path === "/functions/v1/multiplayer-share-email") {
        const chunks = [];
        for await (const chunk of req) chunks.push(chunk);
        const result = await emailShare(new Request(loopback + path, {
          method: req.method, headers: req.headers, body: Buffer.concat(chunks)
        }));
        res.writeHead(result.status, Object.fromEntries(result.headers));
        return res.end(await result.text());
      }
      if (path.startsWith("/storage/v1/object/sign/entry-images/") && req.method === "POST") {
        stats.avatarSignatures++;
        const object = path.slice("/storage/v1/object/sign/entry-images/".length);
        const authorized = await fetch(loopback + "/rest/v1/rpc/multiplayer_can_read_avatar", {
          method: "POST", headers: { Authorization: req.headers.authorization, "Content-Type": "application/json" },
          body: JSON.stringify({ p_path: object })
        });
        if (!authorized.ok || !await authorized.json() || avatarMode === "fail") {
          res.writeHead(404, { "Content-Type": "application/json" });
          return res.end(JSON.stringify({ message: "Object not found" }));
        }
        if (avatarMode === "delay") await new Promise(resolve => setTimeout(resolve, 2500));
        const ticket = randomUUID();
        imageTickets.add(ticket);
        res.setHeader("Content-Type", "application/json");
        return res.end(JSON.stringify({ signedURL: `/object/sign/101/${ticket}` }));
      }
      if (path.startsWith("/storage/v1/object/sign/101/") && imageTickets.delete(path.split("/").at(-1))) {
        res.writeHead(200, { "Content-Type": "image/jpeg" });
        return res.end(avatar);
      }
      const upstream = proxyRequest({ hostname: "127.0.0.1", port: gateway, method: req.method, path: req.url,
        headers: req.headers }, response => {
        const deliverResponse = () => {
          if (checklist && response.statusCode === 200) stats.checklistReceipts++;
          res.writeHead(response.statusCode, response.headers);
          response.pipe(res);
        };
        if (checklist && checklistDelay) setTimeout(deliverResponse, 5000);
        else deliverResponse();
      });
      upstream.on("error", () => { res.writeHead(502); res.end(); });
      req.pipe(upstream);
    } catch {
      if (!res.headersSent) res.writeHead(500);
      res.end();
    }
  });
}

async function contract() {
  const suffix = randomUUID().slice(0, 8);
  const [owner, collaborator, outsider] = await Promise.all(
    ["author", "collaborator", "outsider"].map(name => login(`${name}-101-${suffix}@kebab.example`))
  );
  await profile(owner, "Avery Fox");
  const email = `newcomer-101-${suffix}@kebab.example`;
  await runClient101Contract({
    request: async (path, options = {}) => {
      if (!path.startsWith("/functions/")) return call(path, options);
      const response = await fetch(`http://127.0.0.1:${proxyPort}` + path, {
        method: options.method, body: JSON.stringify(options.body),
        headers: options.jwt ? { Authorization: `Bearer ${options.jwt}` } : {}
      });
      assert.equal(response.status, options.status);
      return response.json();
    },
    owner, collaborator, outsider, email, createRecipient: login,
    verifyReceipt: async ({ p_opaque_token }) => {
      const { messages } = await (await fetch(mail + "/api/v1/messages")).json();
      const [message] = messages.filter(row => row.To.some(to => to.Address === email));
      assert.equal(messages.filter(row => row.To.some(to => to.Address === email)).length, 1);
      const content = await (await fetch(mail + "/api/v1/message/" + message.ID)).json();
      assert(content.Text.includes("#" + p_opaque_token));
      assert(content.Text.includes("create a Kebab account"));
    }
  });
  console.log("Client 101 loopback identity, real share RPC, SMTP delivery, one receipt and recipient-only claim passed.");
}

const mode = process.argv[2];
if (mode === "--seed-visual") {
  const build = process.argv[3]?.match(/^--client-(10[1-4])$/)?.[1];
  await seedVisual(build ? Number(build) : 101);
} else if (mode === "--serve") {
  const avatar = await readFile(process.argv[3]);
  buildGateway(avatar).listen(proxyPort, "127.0.0.1", () => console.log(`Multiplayer UI verification gateway at port ${proxyPort}`));
} else {
  await contract();
}
