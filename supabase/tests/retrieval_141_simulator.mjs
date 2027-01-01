// Native retrieval QA with synthetic accounts against the local Supabase stack.
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { readFile } from "node:fs/promises";
import { createServer, request as proxy } from "node:http";
process.env.KEBAB_LOCAL_GATEWAY_PORT ??= "55540";
const { call, createEntry, login } = await import("./multiplayer_live_test.mjs");
const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT);
const origin = "http://127.0.0.1:" + gateway;
const searchMotion = process.argv.includes("--search-motion");
const reliability = process.argv.includes("--reliability-146");
const deviceRefinement = process.argv.includes("--device-refinement-147");
const collectionNaming = process.argv.includes("--collection-naming-148");
const tag = randomUUID().slice(0, 8);
const [avery, blake, casey] = await Promise.all(["avery", "blake", "casey"].map(
  name => login(name + "-" + (collectionNaming ? "naming-148" : deviceRefinement ? "device-147" : searchMotion ? "motion-145" : process.argv.includes("--attachment-browse") ? "retrieval-144" : "retrieval-141") + "-" + tag + "@kebab.example")
));
for (const [person, name] of [[avery, "Avery Fixture"], [blake, "Blake Fixture"], [casey, "Casey Fixture"]]) {
  await call("/rest/v1/profiles", {
    method: "POST", jwt: person.jwt, body: { id: person.id, email: person.email, display_name: name }
  });
}
const rpc = (user, name, body) => call("/rest/v1/rpc/multiplayer_" + name, { method: "POST", jwt: user.jwt, body });
const add = (user, text) => createEntry(call, user, text);
const root = await add(avery, "141 Harbor planning. The waterfront route goes from the north ferry terminal to the public gardens.");
const shared = async person => rpc(avery, "share_with_email", {
  p_entry_id: root, p_email: person.email, p_mutation_id: randomUUID(),
  p_opaque_token: randomBytes(32).toString("base64url")
});
const { context_id: context } = await shared(blake);
await shared(casey);
const append = async (user, parent, text) => {
  const id = randomUUID();
  await rpc(user, "append_reply", {
    p_context_id: context, p_entry_id: id, p_parent_id: parent, p_content: text, p_mutation_id: id
  });
  return id;
};
const older = await append(avery, root, "Baltimore marina footbridge plan. Meet by the old tram depot.");
await append(avery, older, "Baltimore marina tide chart. Casey should bring the drawing and the blue notebook.");
const foxen = await add(avery, "141 Foxen workflow. Delegate the recurring tasks so the team can work independently without waiting for a meeting.");
await add(avery, "141 Notebook margin quote. The whole point is to notice what changes on an ordinary walk.");
await add(avery, "141 A memory of the first snowy evening. We brought tea and blankets to the old station.");
const link = await add(avery, "141 Link for later. Read the overview about astronomical navigation before looking at the maps.");
await call("/rest/v1/entries?id=eq." + link, {
  method: "PATCH", jwt: avery.jwt,
  body: { attachments: [{ type: "link", url: "https://example.com/", title: "Astronomy field guide" }] }
});
await add(avery, "141 Weekend errands list before the celebratory dinner.\n- [ ] Find the blue scarf\n- [ ] Get oranges");
const joke = await add(avery, "141 The folding bike has a good joke on its sticker. Take that photo home and show it to the neighbours.");
const photo = process.env.KEBAB_RETRIEVAL_FIXTURE_JPEG ? await readFile(process.env.KEBAB_RETRIEVAL_FIXTURE_JPEG) : null;
const storedPhotos = new Map();
const attach = (id, attachments) => call("/rest/v1/entries?id=eq." + id, {
  method: "PATCH", jwt: avery.jwt, body: { attachments }
});
function fixturePhoto(id, index, bytes) {
  const path = avery.id + "/" + id + "-" + index + ".jpg";
  storedPhotos.set(path, { bytes, token: randomUUID() });
  return { type: "image", url: "editor:" + path };
}
if (photo) await attach(joke, [fixturePhoto(joke, 0, photo)]);
if (process.argv.includes("--attachment-browse")) {
  if (!photo) throw new Error("Pass KEBAB_RETRIEVAL_FIXTURE_JPEG for the attachment browse fixture");
  const secondPhoto = process.env.KEBAB_RETRIEVAL_SECOND_JPEG
    ? await readFile(process.env.KEBAB_RETRIEVAL_SECOND_JPEG) : photo;
  const gallery = await add(avery, "144 Alder trail gallery. Two views of the path around the lake.");
  await attach(gallery, [fixturePhoto(gallery, 0, photo), fixturePhoto(gallery, 1, secondPhoto)]);
  const file = await add(avery, "144 Field trip notes. The checklist is saved with the route.");
  await attach(file, [{ type: "file", url: "editor:" + avery.id + "/" + file + ".pdf",
    file: { path: avery.id + "/" + file + ".pdf", name: "Trail field notes.pdf", mime: "application/pdf", size: 1024, kind: "pdf" }
  }]);
  for (const label of ["Birch", "Cedar", "Elm", "Fir", "Maple", "Oak", "Pine", "Spruce", "Willow"]) {
    const id = await add(avery, "144 " + label + " reference archive");
    await attach(id, [{ type: "link", url: "https://example.com/" + label.toLowerCase(), title: label + " archive" }]);
  }
}
const personal = await add(blake, "141 Basalt private archive note. Make an index for every outcrop along the coast.");
await call("/rest/v1/entries?id=eq." + personal, {
  method: "PATCH", jwt: blake.jwt, body: { created_at: "2020-01-01T00:00:00Z" }
});
const parentID = randomUUID(), childID = randomUUID();
execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", String(gateway - 2),
  "-U", "postgres", "-d", "postgres", "-v", "owner=" + avery.id, "-v", "parent=" + parentID,
  "-v", "child=" + childID, "-v", "root=" + foxen], {
  input: `insert into public.collections(id, name, parent_id, created_by) values
    (:'parent'::uuid, 'Research 141', null, :'owner'::uuid),
    (:'child'::uuid, 'Team Notes 141', :'parent'::uuid, :'owner'::uuid);
    insert into public.collection_members(collection_id, user_id) values
      (:'parent'::uuid, :'owner'::uuid), (:'child'::uuid, :'owner'::uuid);
    insert into public.collection_entries(collection_id, entry_id) values (:'child'::uuid, :'root'::uuid);`,
  stdio: ["pipe", "ignore", "pipe"]
});

let reference;
async function prepareReminderNote() {
  await call("/rest/v1/rpc/write_entry_reminder_127", {
    method: "POST", jwt: avery.jwt, body: {
      p_entry_id: reference, p_changed_at: new Date().toISOString(), p_reminder: {
        fire_at: new Date(Date.now() - 60_000).toISOString(), mode: "scheduled",
        created_at: new Date(Date.now() - 600_000).toISOString(),
        note: "Read the introduction again and compare the winding path with the original plan."
      }
    }
  });
}
if (searchMotion) {
  reference = await add(avery, "145 Motion reference entry");
  await prepareReminderNote();
  await append(blake, root, "The first update follows the northern path and the long stretch along the promenade.");
  await append(casey, root, "The second update makes sure every line stays readable as the child rows appear.");
}

let dueRoot;
if (reliability) {
  [dueRoot] = await call("/rest/v1/entries", { method: "POST", jwt: avery.jwt, body: {
    user_id: avery.id, content: "146 Return to this route", created_at: new Date(Date.now() - 86400000).toISOString()
  }});
  await add(avery, "146 Private leaf to remove");
  const threaded = await add(avery, "146 Threaded entry to redact");
  await createEntry(call, avery, "146 The surviving private reply", threaded);
  const legacy = await add(avery, "146 Legacy image to reattach");
  await attach(legacy, [{ type: "image", url: "https://example.com/storage/v1/object/public/entry-images/old.jpg" }]);
  await add(avery, "146 Text-only link fixture");
}

let link147, reminder147;
const avatar147 = deviceRefinement && process.env.KEBAB_RETRIEVAL_FIXTURE_JPEG
  ? `${blake.id}/avatar-${randomUUID()}.jpg` : null;
if (deviceRefinement) {
  if (avatar147) await call("/rest/v1/profiles?id=eq." + blake.id, {
    method: "PATCH", jwt: blake.jwt, body: { avatar_url: avatar147 }
  });
  link147 = await add(avery, "147 Public link with a preview");
  await attach(link147, [{ type: "link", url: "https://example.org/archive", title: "Garden archive field guide",
    image_url: "https://example.org/guide.jpg" }]);
  const single = await add(avery, "147 Standalone activity context");
  const sharing = await rpc(avery, "share_with_email", {
    p_entry_id: single, p_email: blake.email, p_mutation_id: randomUUID(),
    p_opaque_token: randomBytes(32).toString("base64url")
  });
  const replyID = randomUUID();
  await rpc(blake, "append_reply", {
    p_context_id: sharing.context_id, p_entry_id: replyID, p_parent_id: single,
    p_mutation_id: replyID, p_content: "147 The garden opens again after the rain. The second path is much quieter in the evening."
  });
  const other = await add(avery, "147 One-line activity context");
  const otherShare = await rpc(avery, "share_with_email", {
    p_entry_id: other, p_email: blake.email, p_mutation_id: randomUUID(),
    p_opaque_token: randomBytes(32).toString("base64url")
  });
  const shortReply = randomUUID();
  await rpc(blake, "append_reply", { p_context_id: otherShare.context_id, p_entry_id: shortReply,
    p_parent_id: other, p_mutation_id: shortReply, p_content: "147 Short reply." });

  reminder147 = await add(avery, "147 Older reminded entry");
  execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", String(gateway - 2),
    "-U", "postgres", "-d", "postgres", "-v", "owner=" + avery.id, "-v", "entry=" + reminder147], {
    input: `insert into public.entry_reminders(entry_id,user_id,fire_at,mode,note,created_at)
      values (:'entry', :'owner', '2026-12-30T08:15:00.654321Z', 'scheduled',
        '147 Read this original note again.', '2026-12-14T10:30:00.987654Z');`,
    stdio: ["pipe", "ignore", "pipe"]
  });
}

let offline = false;
let delay = 0;
let previewDelay = 0;
const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, origin);
    if (url.pathname === "/__test/network/down" || url.pathname === "/__test/network/up") {
      offline = url.pathname.endsWith("/down");
      return res.end("OK");
    }
    if (searchMotion && url.pathname === "/__test/reminder/rearm") {
      await prepareReminderNote();
      return res.end("OK");
    }
    if (reliability && url.pathname === "/__test/reminder/arm") {
      const now = new Date();
      await call("/rest/v1/rpc/write_entry_reminder_127", {
        method: "POST", jwt: avery.jwt, body: {
          p_entry_id: dueRoot.id, p_changed_at: now.toISOString(),
          p_reminder: { fire_at: new Date(now.getTime() + 18000).toISOString(), created_at: now.toISOString(),
            mode: "scheduled", note: "Remember the turn by the lake." }
        }
      });
      return res.end("OK");
    }
    if (reliability && url.pathname === "/__test/activity/delay-previews") {
      previewDelay = Number(url.searchParams.get("ms") ?? 0);
      return res.end("OK");
    }
    if (deviceRefinement && url.pathname === "/__test/reminder/147-state") {
      const rows = await call("/rest/v1/rpc/entry_reminders_127", { method: "POST", jwt: avery.jwt, body: {} });
      const row = rows.find(item => item.entry_id === reminder147);
      return res.end(row?.note_dismissed_at && row?.acknowledged_at ? "acknowledged" : "unacknowledged");
    }
    if (deviceRefinement && url.pathname === "/__test/reminder/147-renew") {
      const now = new Date();
      await call("/rest/v1/rpc/write_entry_reminder_127", { method: "POST", jwt: avery.jwt, body: {
        p_entry_id: reminder147, p_changed_at: now.toISOString(), p_reminder: {
          fire_at: new Date(now.getTime() - 2000).toISOString(), created_at: now.toISOString(),
          mode: "scheduled", note: "147 A different reminder occurrence."
        }
      } });
      return res.end("OK");
    }
    if (deviceRefinement && url.pathname === "/__test/share/147-capability") {
      // Record the exact Copy Link request from the owner’s local fixture.
      return res.end(recipientInvitation ?? "");
    }
    if (url.pathname === "/__test/delay") {
      delay = Math.min(4000, Math.max(0, parseInt(url.searchParams.get("ms") ?? 0, 10)));
      return res.end("OK");
    }
    if (url.pathname === "/__test/revoke") {
      const recipient = url.searchParams.get("viewer") === "casey" ? casey : blake;
      await rpc(avery, "revoke_member", { p_context_id: context, p_user_id: recipient.id, p_mutation_id: randomUUID() });
      return res.end("OK");
    }
    if (offline) return req.socket.destroy();
    if (avatar147 && req.method === "POST" && url.pathname === "/storage/v1/object/sign/entry-images/" + avatar147) {
      const jwt = /^Bearer (\S+)$/.exec(req.headers.authorization ?? "")?.[1];
      if (!jwt) return res.writeHead(401).end();
      const viewer = await call("/auth/v1/user", { jwt });
      if (![avery.id, blake.id, casey.id].includes(viewer.id)) return res.writeHead(403).end();
      return res.writeHead(200, { "Content-Type": "application/json" })
        .end(JSON.stringify({ signedURL: "/object/sign/device-avatar/" + avatar147 }));
    }
    if (avatar147 && req.method === "GET" && url.pathname === "/storage/v1/object/sign/device-avatar/" + avatar147) {
      return res.writeHead(200, { "Content-Type": "image/jpeg" }).end(photo);
    }
    const signPrefix = "/storage/v1/object/sign/entry-files/";
    const signPhoto = storedPhotos.get(url.pathname.slice(signPrefix.length));
    if (url.pathname.startsWith(signPrefix) && signPhoto && req.method === "POST") {
      const jwt = /^Bearer (\S+)$/.exec(req.headers.authorization ?? "")?.[1];
      if (!jwt) return res.writeHead(401).end();
      const viewer = await call("/auth/v1/user", { jwt });
      if (viewer.id !== avery.id) return res.writeHead(403).end();
      return res.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify({
        signedURL: "/object/sign/retrieval-fixture/" + signPhoto.token
      }));
    }
    const photoPrefix = "/storage/v1/object/sign/retrieval-fixture/";
    if (url.pathname.startsWith(photoPrefix) && req.method === "GET") {
      const token = url.pathname.slice(photoPrefix.length);
      const stored = [...storedPhotos.values()].find(object => object.token === token);
      if (stored) return res.writeHead(200, { "Content-Type": "image/jpeg" }).end(stored.bytes);
    }
    if (previewDelay && url.pathname.endsWith("/multiplayer_entries_102")
        && url.searchParams.get("id")?.startsWith("in.")) {
      await new Promise(resolve => setTimeout(resolve, previewDelay));
      if (res.destroyed) return;
    }
    if (url.pathname.endsWith("/multiplayer_search_page_118") && delay) {
      await new Promise(resolve => setTimeout(resolve, delay));
      if (res.destroyed) return;
    }
    if (url.pathname.endsWith("/get_my_collections") && req.headers.authorization) {
      if (collectionNaming) {
        // Only the disposable schema needs a differently named read
        // projection because it already has a stub with another return type.
        url.pathname += "_148_fixture";
      } else {
        const user = await call("/auth/v1/user", { jwt: req.headers.authorization.slice(7) });
        const now = new Date().toISOString();
        res.setHeader("Content-Type", "application/json");
        return res.end(JSON.stringify(user.id === avery.id ? [
          { id: parentID, name: "Research 141", parent_id: null, item_count: 1, updated_at: now },
          { id: childID, name: "Team Notes 141", parent_id: parentID, item_count: 1, updated_at: now }
        ] : []));
      }
    }
    const captureInvite = deviceRefinement && req.method === "POST" &&
      url.pathname.endsWith("/multiplayer_create_invitation_114");
    const chunks = [];
    if (captureInvite) req.on("data", chunk => chunks.push(chunk));
    const upstream = proxy(url, { method: req.method, headers: req.headers }, response => {
      if (captureInvite && response.statusCode >= 200 && response.statusCode < 300) {
        const body = JSON.parse(Buffer.concat(chunks).toString());
        if (body.p_entry_id?.toLowerCase() === link147) recipientInvitation = body.p_opaque_token;
      }
      res.writeHead(response.statusCode, response.headers);
      response.pipe(res);
    });
    upstream.on("error", () => res.writeHead(502).end());
    req.pipe(upstream);
  } catch {
    res.writeHead(503).end();
  }
});
let recipientInvitation;
server.listen(searchMotion ? 55593 : 55592, "127.0.0.1", () => console.log("Retrieval native fixture ready on loopback."));
