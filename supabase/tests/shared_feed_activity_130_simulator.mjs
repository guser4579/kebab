// Loopback fixture for native feed, exact-read, roster and scrolling tests.
import { createServer, request as proxy } from "node:http";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
const links = process.argv.includes("--share-links-136");
const latency = process.argv.includes("--latency-138");
const smoothness = process.argv.includes("--smoothness-140");
const previews = smoothness || process.argv.includes("--reply-previews");
const counter = process.argv.includes("--new-entry-counter");
const followUp = previews || counter || process.argv.includes("--follow-up");
const port = smoothness ? 55589 : latency ? 55587 : links ? 55586 : counter ? 55585 : previews ? 55584 : followUp ? 55583 : 55582;
const build = smoothness ? 140 : latency ? 138 : links ? 136 : counter ? 134 : previews ? 132 : followUp ? 131 : 130;
const suffix = randomUUID();
const names = [
  ["avery", "Avery Carter — Design Research and Collaboration"],
  ["blake", "Blake Morgan"],
  ["casey", "Casey Ellis"],
  ["devon", "Devon Rivera"],
  ["evan", "Evan Park"]
];
const people = await Promise.all(names.map(async ([role, display_name]) => {
  const user = await login(`${role}-shared-${build}-${suffix}@kebab.example`);
  await call("/rest/v1/profiles?on_conflict=id", {
    jwt: user.jwt, method: "POST", body: { id: user.id, display_name }
  });
  return user;
}));
const [avery, blake, casey, devon, evan] = people;
const rpc = (user, name, body) => call(`/rest/v1/rpc/multiplayer_${name}`, {
  jwt: user.jwt, method: "POST", body
});
const share = (entry, person) => rpc(avery, "share_with_email", {
  p_entry_id: entry, p_email: person.email,
  p_mutation_id: randomUUID(), p_opaque_token: randomBytes(32).toString("base64url")
});
for (let index = 0; index < (counter ? 18 : 7); index++) {
  await createEntry(call, avery, `130 Earlier history ${index}`);
}
await createEntry(call, avery, "130 Older personal entry");
const shared = await createEntry(call, avery, [
  "130 Shared conversation",
  ...Array.from({ length: 38 }, (_, index) => `Line ${index + 1} of the shared project notes.`)
].join("\n"));
let context_id;
if (!links) {
  ({ context_id } = await share(shared, blake));
  for (const user of [casey, devon, evan]) await share(shared, user);
}
let invitedLink;
await createEntry(call, avery, "130 Newer personal entry");
if (followUp) {
  for (const [days, label] of [[2, "131 Last active fixture"], [8, "131 Expired overline fixture"]]) {
    const [entry] = await call("/rest/v1/entries", {
      jwt: avery.jwt, method: "POST", body: {
        user_id: avery.id, content: label,
        created_at: new Date(Date.now() - days * 86400000).toISOString()
      }
    });
    await share(entry.id, blake);
    // Synthetic aged fixtures need genuine aged membership. Entry creation
    // and explicit resurface no longer stand in for collaboration.
    execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", String(gateway - 2),
      "-U", "postgres", "-d", "postgres", "-v", `entry=${entry.id}`], {
      input: `update public.multiplayer_activity_events a set created_at = e.created_at
        from public.entries e where e.id = :'entry'::uuid and a.entry_id = e.id and a.kind = 'member_joined';`,
      stdio: ["pipe", "ignore", "inherit"]
    });
  }
}
if (followUp) {
  const reminder = await createEntry(call, devon, "131 Reminder to review the design");
  await call("/rest/v1/rpc/write_entry_reminder_127", {
    method: "POST", jwt: devon.jwt, body: {
      p_entry_id: reminder, p_changed_at: new Date().toISOString(),
      p_reminder: {
        fire_at: new Date(Date.now() - 60_000).toISOString(), mode: "scheduled",
        created_at: new Date(Date.now() - 600_000).toISOString(),
        note: "Return to this decision with fresh eyes and read the question you left yourself."
      }
    }
  });
  const invited = await createEntry(call, casey, "131 Invitation to design notes");
  const token = randomBytes(32).toString("base64url");
  await rpc(casey, "create_invitation_114", {
    p_entry_id: invited, p_opaque_token: token, p_mutation_id: randomUUID()
  });
  await rpc(devon, "accept_invitation_114", {
    p_opaque_token: token, p_mutation_id: randomUUID()
  });
}
const firstBody = previews ? "Blake’s exact first reply\n**Bring the draft on Tuesday.**" : "Blake’s exact first reply";
const nestedBody = previews ? "Casey’s exact nested reply\nWe can review the figures together. " +
  "Add one final paragraph for the launch follow-up. ".repeat(8) : "Casey’s exact nested reply";
const replyIDs = new Map();
let online = true;
let feedDelay = 0;
let feedRequests = 0;
let offlineFixtureSeeded = false;
let otherDeviceEntry;
async function addReply(author, key, text, parent = shared) {
  if (replyIDs.has(key)) return;
  const id = randomUUID();
  await rpc(author, "append_reply", {
    p_entry_id: id, p_parent_id: parent, p_context_id: context_id,
    p_content: text, p_mutation_id: id
  });
  replyIDs.set(key, id);
}

const server = createServer(async (req, res) => {
  const { pathname, searchParams } = new URL(req.url, `http://127.0.0.1:${port}`);
  const answer = result => res.writeHead(200, { "content-type": "application/json" }).end(JSON.stringify(result));
  if (pathname.startsWith("/__test/")) {
    try {
      if (latency && pathname.endsWith("/latency-reset")) {
        feedDelay = Math.max(0, Math.min(2500, Number(searchParams.get("delay") ?? 0)));
        feedRequests = 0;
      } else if (latency && pathname.endsWith("/latency-count")) {
        return answer({ feedRequests });
      } else if (links && pathname.endsWith("/create-link")) {
        invitedLink = randomBytes(32).toString("base64url");
        await rpc(avery, "create_invitation_114", {
          p_entry_id: shared, p_opaque_token: invitedLink, p_mutation_id: randomUUID()
        });
      } else if (links && pathname.endsWith("/join-link")) {
        await rpc(blake, "accept_invitation_114", { p_opaque_token: invitedLink, p_mutation_id: randomUUID() });
      } else if (previews && pathname.endsWith("/badge-baseline")) {
        for (const [name, author] of [["second", casey], ["first", blake]]) {
          const id = replyIDs.get(name);
          if (id) {
            await rpc(author, "delete_entry", { p_entry_id: id, p_expected_revision: 0, p_mutation_id: randomUUID() });
            replyIDs.delete(name);
          }
        }
        const existing = await rpc(avery, "activity_page_127", {});
        const unread = existing.filter(row => !row.read_at).map(row => row.id);
        if (unread.length) await rpc(avery, "set_activity_state_127", {
          p_notification_ids: unread, p_action: "read", p_mutation_id: randomUUID()
        });
      } else if (pathname.endsWith("/first")) {
        await addReply(blake, "first", firstBody);
      } else if (pathname.endsWith("/second")) {
        await addReply(casey, "second", nestedBody, replyIDs.get("first"));
      } else if (counter && pathname.endsWith("/new-root")) {
        otherDeviceEntry ??= await createEntry(call, avery, "134 New root from another device");
      } else if (counter && pathname.endsWith("/delete-new-root") && otherDeviceEntry) {
        await call(`/rest/v1/entries?id=eq.${otherDeviceEntry}`, { jwt: avery.jwt, method: "DELETE" });
      } else if (pathname.endsWith("/during-drag")) {
        setTimeout(() => addReply(blake, "first", firstBody).catch(err => console.error(err.message)), 750);
      } else if (pathname.endsWith("/revoke")) {
        await rpc(avery, "revoke_member", { p_context_id: context_id, p_user_id: evan.id, p_mutation_id: randomUUID() });
      } else if (pathname.endsWith("/offline-setup")) {
        if (!offlineFixtureSeeded) {
          const root = await createEntry(call, avery, "130 Offline shared root");
          await share(root, blake);
          await createEntry(call, avery, "130 Offline personal checkpoint");
          offlineFixtureSeeded = true;
        }
      } else if (pathname.endsWith("/down")) {
        online = false;
      } else if (pathname.endsWith("/up")) {
        online = true;
      } else if (pathname.endsWith("/receipts")) {
        const viewer = (new URL(req.url, `http://127.0.0.1:${port}`)).searchParams.get("viewer");
        const account = { avery, blake, casey, devon, evan }[viewer] ?? avery;
        const receipts = await rpc(account, "activity_reply_receipts_130", {});
        return answer(receipts);
      }
      return answer({ ok: true });
    } catch (error) {
      console.error(error.message);
      return res.writeHead(500).end();
    }
  }
  if (!online) return req.socket.destroy();
  if (smoothness && pathname.endsWith("/multiplayer_entries_102")) {
    await new Promise(resolve => setTimeout(resolve, 3200));
    if (!online || req.destroyed) return;
  }
  const isMeasuredFeed = latency && pathname.endsWith("/multiplayer_feed_page_130");
  const start = performance.now();
  if (isMeasuredFeed) {
    feedRequests++;
    if (feedDelay) await new Promise(resolve => setTimeout(resolve, feedDelay));
    if (!online || req.destroyed) return;
  }
  const forwarded = proxy(`http://127.0.0.1:${gateway}${req.url}`, {
    method: req.method, headers: req.headers
  }, upstream => {
    res.writeHead(upstream.statusCode, upstream.headers);
    upstream.pipe(res);
    if (isMeasuredFeed) {
      res.once("finish", () => console.log(JSON.stringify({
        stage: "feedResponse", at: new Date().toISOString(),
        elapsedMs: Math.round(performance.now() - start), status: upstream.statusCode
      })));
    }
  });
  forwarded.on("error", () => res.writeHead(502).end());
  req.pipe(forwarded);
});

server.listen(port, "127.0.0.1", () => console.log(`Shared Feed fixture ready on ${port}`));
