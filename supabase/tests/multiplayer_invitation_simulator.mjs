// Loopback-only QA. Synthetic invite capabilities appear in the rendered link,
// never in the server's console output or command arguments.
import { execFileSync } from "node:child_process";
import { createServer, request as proxy } from "node:http";
import { readFile } from "node:fs/promises";
import { randomBytes, randomUUID } from "node:crypto";
import { call, login, createEntry } from "./multiplayer_live_test.mjs";
import { buildShareEmailHandler } from "../functions/multiplayer-share-email/handler.mjs";

const collectionNavigation = process.argv.includes("--collection-navigation");
const smoothness = process.argv.includes("--smoothness-140");
const reactionActivity = process.argv.includes("--reactions-127");
const finalPolish = process.argv.includes("--polish-129");
const activityPolish = finalPolish || process.argv.includes("--activity-128");
const port = smoothness ? 55588 : finalPolish ? 55581 : activityPolish ? 55579 : reactionActivity ? 55568 : collectionNavigation ? 55567 : 55566;
const fixtureName = smoothness ? "smoothness-140" : finalPolish ? "polish-129" : activityPolish ? "activity-128" : reactionActivity ? "reactions-127" : collectionNavigation ? "collection-126" : "invitation-114";
const backend = "http://127.0.0.1:55540";
const mail = "http://127.0.0.1:55543";
const suffix = randomUUID();
const [author, recipient] = await Promise.all([
  login(`avery-${fixtureName}-${suffix}@kebab.example`),
  login(`blake-${fixtureName}-${suffix}@kebab.example`)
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
const client122 = process.argv.includes("--client-122");
const collectionFixtureID = randomUUID();
if (extendedActivity) {
  // Real inbox rows let the native test scroll before pushing and popping.
  execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538",
    "-U", "postgres", "-d", "postgres", "-v", `owner=${author.id}`, "-v", `id=${collectionFixtureID}`], {
    input: "insert into public.collections(id, name, created_by) values (:'id'::uuid, 'Sheet fixture', :'owner'::uuid);",
    stdio: ["pipe", "ignore", "ignore"]
  });
  if (client122) {
    const body = ["End of feed clearance fixture", ...Array.from({ length: 20 }, (_, index) =>
      `Line ${index + 1} remains readable here.`)].join("\n");
    const entry = await createEntry(call, author, body);
    execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538",
      "-U", "postgres", "-d", "postgres", "-v", `owner=${author.id}`, "-v", `id=${collectionFixtureID}`,
      "-v", `entry=${entry}`], {
      input: `insert into public.collection_members(collection_id, user_id) values (:'id'::uuid, :'owner'::uuid);
        insert into public.collection_entries(collection_id, entry_id) values (:'id'::uuid, :'entry'::uuid);`,
      stdio: ["pipe", "ignore", "ignore"]
    });
  }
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
const navigationCollections = [];
if (collectionNavigation || finalPolish) {
  const seedCollection = (name, parent, entry) => {
    const id = randomUUID();
    const parentID = parent?.id ?? null;
    execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538",
      "-U", "postgres", "-d", "postgres", "-v", `owner=${author.id}`, "-v", `id=${id}`,
      "-v", `name=${name}`, "-v", `parent=${parentID ?? ""}`, "-v", `entry=${entry ?? ""}`], {
      input: `insert into public.collections(id, name, parent_id, created_by)
        values (:'id'::uuid, :'name', nullif(:'parent', '')::uuid, :'owner'::uuid);
        insert into public.collection_members(collection_id, user_id) values (:'id'::uuid, :'owner'::uuid);
        insert into public.collection_entries(collection_id, entry_id)
          select :'id'::uuid, nullif(:'entry', '')::uuid where :'entry' <> '';`,
      stdio: ["pipe", "ignore", "pipe"]
    });
    const collection = { id, name, parent_id: parentID, item_count: entry ? 1 : 0, updated_at: new Date().toISOString() };
    navigationCollections.push(collection);
    return collection;
  };
  if (finalPolish) {
    const parentEntry = await createEntry(call, author, "129 parent edit");
    const childEntry = await createEntry(call, author, "129 child edit");
    const parent = seedCollection("129 Research", null, parentEntry);
    seedCollection("129 Notes", parent, childEntry);
    await call(`/rest/v1/entries?id=eq.${childEntry}`, { jwt: author.jwt, method: "PATCH", body: {
      attachments: [{ type: "link", url: "https://example.com/", title: "129 retained source" }]
    }});
  } else {
    const longParentEntry = await createEntry(call, author, "126 parent destination");
    const longChildEntry = await createEntry(call, author, "126 long child destination");
    const childEntry = await createEntry(call, author, "126 child destination");
    const family = seedCollection("Family", null);
    seedCollection("Calvin", family);
    seedCollection("Jay", family, childEntry);
    seedCollection("Vacation Planning for the Whole Family", family);
    seedCollection("Inbox", null);
    for (const name of ["Letters", "Maps", "Notes", "Places", "Recipes", "Reading", "Sites", "Tools", "Trips"]) {
      seedCollection(name, null);
    }
    const longParent = seedCollection("Work Design and Technology Archive", null, longParentEntry);
    seedCollection("AI", longParent);
    seedCollection("Artificial Intelligence Planning Archive", longParent, longChildEntry);
  }
}
if (reactionActivity) {
  const shared = await createEntry(call, author, "Reaction 127 shared thought");
  const { context_id: context } = await call("/rest/v1/rpc/multiplayer_share_with_email", {
    method: "POST", jwt: author.jwt, body: {
      p_entry_id: shared, p_email: recipient.email, p_mutation_id: randomUUID(),
      p_opaque_token: randomBytes(32).toString("base64url")
    }
  });
  const comment = randomUUID();
  await call("/rest/v1/rpc/multiplayer_append_reply", {
    method: "POST", jwt: author.jwt, body: {
      p_entry_id: comment, p_context_id: context, p_parent_id: shared,
      p_content: "Reaction 127 exact comment", p_mutation_id: comment
    }
  });
  if (smoothness) {
    const anchor = randomUUID();
    await call("/rest/v1/rpc/multiplayer_append_reply", {
      method: "POST", jwt: author.jwt, body: {
        p_entry_id: anchor, p_context_id: context, p_parent_id: shared,
        p_content: "Smoothness fixture second reply", p_mutation_id: anchor
      }
    });
    await call("/rest/v1/rpc/set_entry_reaction_127", {
      method: "POST", jwt: author.jwt, body: {
        p_entry_id: comment, p_emoji: "💡", p_active: true, p_mutation_id: randomUUID()
      }
    });
  }
  const personal = await createEntry(call, author, "Reaction 127 personal thought");
  if (smoothness) {
    await call("/rest/v1/rpc/set_entry_reaction_127", {
      method: "POST", jwt: author.jwt, body: {
        p_entry_id: personal, p_emoji: "💡", p_active: true, p_mutation_id: randomUUID()
      }
    });
  }
  await call("/rest/v1/rpc/write_entry_reminder_127", {
    method: "POST", jwt: author.jwt, body: {
      p_entry_id: personal, p_changed_at: new Date().toISOString(),
      p_reminder: { fire_at: new Date(Date.now() - 60_000).toISOString(), mode: "scheduled",
        created_at: new Date(Date.now() - 600_000).toISOString(), note: "Read the first sentence again." }
    }
  });
}
if (activityPolish) {
  const rows = [
    ["128 candidate · historical", "HISTORICAL NOTE", "2026-12-30T13:48:21.000Z"],
    ["128 candidate · with note", "Review the photos and return to the question you wanted to think through before deciding what to send next.", "2026-12-30T13:48:23.000Z"],
    ["128 candidate · no note", null, "2026-12-30T13:48:24.000Z"],
    ["128 candidate · future", "FUTURE NOTE", "2036-12-30T13:50:00.000Z"]
  ];
  for (const [title, note, fire_at] of rows) {
    const id = await createEntry(call, author, title);
    await call("/rest/v1/rpc/write_entry_reminder_127", {
      jwt: author.jwt, method: "POST", body: {
        p_entry_id: id, p_changed_at: new Date().toISOString(),
        p_reminder: { fire_at, mode: "scheduled", created_at: "2026-09-01T12:00:00Z", note }
      }
    });
  }
}
if (finalPolish) {
  const single = await createEntry(call, author, "129 single reaction");
  const root = await createEntry(call, author, "129 attachment and wrapped reactions\nTen reactions form a group with more than one row.");
  const comment = await createEntry(call, author,
    "129 multiline comment\nThe same reaction spacing works with multiple lines of text and a second sentence.", root);
  await call(`/rest/v1/entries?id=eq.${root}`, { jwt: author.jwt, method: "PATCH", body: {
    attachments: [{ type: "link", url: "https://example.com/", title: "129 reaction attachment" }]
  }});
  for (const [entry, symbols] of [[single, ["💡"]], [root, ["❤️", "👍", "😂", "🙌", "🤔", "👩🏽‍💻", "🎉", "✨", "👀", "🚀"]],
    [comment, ["💡", "🙌", "❤️"]]]) {
    for (const emoji of symbols) {
      await call("/rest/v1/rpc/set_entry_reaction_127", { jwt: author.jwt, method: "POST", body: {
        p_entry_id: entry, p_emoji: emoji, p_active: true, p_mutation_id: randomUUID()
      }});
    }
  }
}
let editDelay = false;
let profileResponse = "normal";
const firstExperience = process.argv.includes("--first-experience");
// The photo gateway accepts entry attachments only. Keep profile images
// in memory for the duration of a local, authenticated synthetic run.
const avatars = new Map();
const avatarTickets = new Map();
const avatarStats = { uploads: 0, removals: 0 };
const avatarKey = /^[0-9a-f-]{36}\/avatar-[0-9a-f-]{36}\.jpg$/;
async function handleFixtureAvatar(req, res, pathname) {
  const ticket = /^\/storage\/v1\/object\/sign\/fixture-avatar\/([0-9a-f-]{36})$/.exec(pathname);
  if (ticket) {
    const bytes = avatars.get(avatarTickets.get(ticket[1]));
    avatarTickets.delete(ticket[1]);
    if (!bytes || profileResponse === "image-down") return res.writeHead(404).end();
    return res.writeHead(200, { "Content-Type": "image/jpeg" }).end(bytes);
  }
  const path = /^\/storage\/v1\/object\/(sign\/)?entry-images\/(.+)$/.exec(pathname);
  const remove = req.method === "DELETE" && pathname === "/storage/v1/object/entry-images";
  if (!remove && (!path || !avatarKey.test(path[2]) || req.method !== "POST")) return false;
  const viewer = await call("/auth/v1/user", { jwt: req.headers.authorization?.slice(7) });
  const owns = key => avatarKey.test(key) && key.startsWith(viewer.id + "/");
  if (!/^arrival-fe-[a-f0-9-]+@kebab\.example$/.test(viewer.email)) return res.writeHead(403).end();
  res.setHeader("Content-Type", "application/json");
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  const body = Buffer.concat(chunks);
  if (remove) {
    const { prefixes } = JSON.parse(body);
    if (!prefixes?.every(owns)) return res.writeHead(403).end();
    const removed = prefixes.filter(key => avatars.delete(key));
    avatarStats.removals += removed.length;
    return res.end(JSON.stringify(removed.map(name => ({ name, id: randomUUID() }))));
  }
  const key = path[2];
  if (!owns(key)) return res.writeHead(403).end();
  if (path[1]) {
    if (!avatars.has(key)) return res.writeHead(404).end();
    const id = randomUUID();
    avatarTickets.set(id, key);
    return res.end(JSON.stringify({ signedURL: "/object/sign/fixture-avatar/" + id }));
  }
  const contentType = req.headers["content-type"] ?? "";
  const bytes = contentType.startsWith("multipart/form-data")
    ? Buffer.from(await (await new Response(body, { headers: { "Content-Type": contentType } }).formData()).get("").arrayBuffer())
    : body;
  if (bytes[0] !== 255 || bytes[1] !== 216 || avatars.has(key)) return res.writeHead(400).end();
  avatarStats.uploads++;
  avatars.set(key, bytes);
  return res.end(JSON.stringify({ Key: "entry-images/" + key, Id: randomUUID() }));
}
const attempts = { create: 0, deliver: 0 };
const firstCollections = new Map();
let activity128Response = "normal";
let activity128Requests = 0;
let activity128Aborts = 0;
const client118 = process.argv.includes("--client-118");
if (client118) {
  const old = { user_id: author.id, content: "Basalt archival thought", created_at: "2020-01-01T00:00:00Z" };
  const history = Array.from({ length: 90 }, (_, index) => ({
    user_id: author.id,
    content: index === 15
      ? ["Build 120 long historical thought", ...Array.from({ length: 18 }, (_, line) =>
        `Notebook line ${line + 1} is long enough to fold when the historical entry opens in the feed.`)].join("\n")
      : `Build 118 history thought ${index + 1}`,
    created_at: new Date(Date.now() - (index + 2) * 60000).toISOString()
  }));
  await call("/rest/v1/entries", { jwt: author.jwt, method: "POST", body: [old, ...history] });
  await createEntry(call, author, "Build 118 checklist\n- [ ] Bring the compass");
  const image = await readFile(process.env.KEBAB_118_FIXTURE_JPEG);
  for (const [key, body] of [["photo", "Build 118 shared attachment"], ["pendingPhoto", "Build 118 share a photo"]]) {
    const entry = await createEntry(call, author, body);
    const path = `${author.id}/${randomUUID()}-0.jpg`;
    const upload = await fetch(`http://127.0.0.1:55562/storage/v1/object/entry-files/${path}`, {
      method: "POST", headers: { Authorization: `Bearer ${author.jwt}`, "Content-Type": "image/jpeg" }, body: image
    });
    if (!upload.ok) throw new Error(`Photo fixture upload returned ${upload.status}`);
    await call(`/rest/v1/entries?id=eq.${entry}`, { jwt: author.jwt, method: "PATCH", body: {
      attachments: [{ type: "image", url: `editor:${path}` }]
    }});
    if (key === "photo") {
      const token = randomBytes(32).toString("base64url");
      await call("/rest/v1/rpc/multiplayer_create_invitation_114", {
        method: "POST", jwt: author.jwt, body: {
          p_entry_id: entry, p_opaque_token: token, p_mutation_id: randomUUID()
        }
      });
      offers.photo = { entry, token };
    }
  }
  await createEntry(call, author, ["Build 118 long thought", ...Array.from({ length: 18 }, (_, index) =>
    `This notebook line ${index + 1} has enough text to show why the page needs a longer reading path.`),
    "Final expansion sentence"].join("\n"));
}
execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538", "-U", "postgres", "-d", "postgres",
  "-v", `entry=${offers.expiry.entry}`], {
  input: `update kebab_private.multiplayer_reusable_invitations i set expires_at = now() - interval '1 minute'
    from public.multiplayer_share_contexts c where c.id = i.context_id and c.root_entry_id = :'entry'::uuid;`,
  stdio: ["pipe", "ignore", "ignore"]
});
let offline = false;
let failActivity = false;
let failInvitation = false;
let slowFeed = false;
let unavailableReactions = false;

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
    if (firstExperience) {
      if (pathname === "/__test/avatars") return res.end(JSON.stringify({ ...avatarStats, active: avatars.size }));
      if (pathname.startsWith("/storage/") && await handleFixtureAvatar(req, res, pathname)) return;
      // The loopback schema lacks the three collection mutation RPCs.
      // Emulate only the QA user's two synthetic destinations, never a hosted call.
      const mutation = pathname.match(/^\/rest\/v1\/rpc\/(create_collection|create_subcollection|add_entry_to_collection)$/);
      if (mutation && req.method === "POST" && req.headers.authorization) {
        const viewer = await call("/auth/v1/user", { jwt: req.headers.authorization.slice(7) });
        if (!/^arrival-fe-[a-f0-9-]+@kebab\.example$/.test(viewer.email)) return res.writeHead(403).end();
        const chunks = [];
        for await (const chunk of req) chunks.push(chunk);
        const body = JSON.parse(Buffer.concat(chunks));
        const rows = firstCollections.get(viewer.id) ?? [];
        const filing = mutation[1] === "add_entry_to_collection";
        const parent = body.p_parent_id?.toLowerCase() ?? null;
        if (parent && !rows.some(row => row.id === parent && !row.parent_id)) return res.writeHead(403).end();
        if (filing && !rows.some(row => row.id === body.p_collection_id?.toLowerCase())) return res.writeHead(403).end();
        if (!filing && !["Coast", "Ferries"].includes(body.p_name)) return res.writeHead(400).end();
        const id = filing ? body.p_collection_id : randomUUID();
        const args = ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538",
          "-U", "postgres", "-d", "postgres", "-v", "owner=" + viewer.id, "-v", "id=" + id,
          "-v", "parent=" + (parent ?? ""), "-v", "entry=" + (body.p_entry_id ?? ""), "-v", "name=" + (body.p_name ?? "")];
        const dbResult = execFileSync("psql", args, {
          input: filing ? "insert into public.collection_entries(collection_id,entry_id) select :'id'::uuid,id from public.entries where user_id=:'owner'::uuid and id=:'entry'::uuid returning 1;" :
            "begin; insert into public.collections(id,name,parent_id,created_by) values (:'id'::uuid,:'name',nullif(:'parent','')::uuid,:'owner'::uuid); insert into public.collection_members(collection_id,user_id) values (:'id'::uuid,:'owner'::uuid); commit;",
          stdio: ["pipe", "pipe", "pipe"], encoding: "utf8"
        });
        if (filing) return res.writeHead(dbResult.trim() === "1" ? 204 : 403).end();
        const row = { id, name: body.p_name, parent_id: parent, item_count: 0, updated_at: new Date().toISOString() };
        rows.push(row);
        firstCollections.set(viewer.id, rows);
        res.setHeader("Content-Type", "application/json");
        return res.end(JSON.stringify([row]));
      }
      if (pathname.startsWith("/__test/profile/")) {
        profileResponse = pathname.split("/").at(-1);
        return res.end("OK");
      }
      if (pathname === "/__test/attempts") return res.end(JSON.stringify(attempts));
      if (pathname === "/rest/v1/rpc/multiplayer_create_invitation_114") attempts.create++;
      if (pathname === "/functions/v1/multiplayer-share-email") attempts.deliver++;
      if (pathname === "/rest/v1/profiles") {
        if (profileResponse === "slow") await new Promise(resolve => setTimeout(resolve, 3500));
        if (profileResponse === "unavailable" || (profileResponse === "reject" && req.method === "POST")) {
          return res.writeHead(503, { "Content-Type": "application/json" }).end("{}");
        }
      }
    }
    if (smoothness && pathname.startsWith("/__test/reactions/")) {
      unavailableReactions = pathname.endsWith("/unavailable");
      return res.end("OK");
    }
    if (smoothness && pathname.endsWith("/entry_reactions_127")) {
      if (unavailableReactions) return res.writeHead(503).end();
      await new Promise(resolve => setTimeout(resolve, 4000));
      if (res.destroyed) return;
    }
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
    if (client118 && pathname.startsWith("/__test/invitation-failure/")) {
      failInvitation = pathname.endsWith("/on");
      return res.end("OK");
    }
    if (client118 && pathname.startsWith("/__test/feed-delay/")) {
      slowFeed = pathname.endsWith("/on");
      return res.end("OK");
    }
    if (finalPolish && pathname.startsWith("/__test/editor/")) {
      editDelay = pathname.endsWith("/slow");
      return res.end("OK");
    }
    if (activityPolish && pathname.startsWith("/__test/inbox/")) {
      const mode = pathname.split("/").at(-1);
      if (mode === "stats") return res.end(JSON.stringify({ requests: activity128Requests, aborts: activity128Aborts }));
      activity128Response = mode;
      return res.end("OK");
    }
    if (activityPolish && pathname === "/rest/v1/rpc/multiplayer_activity_page_127") {
      activity128Requests++;
      const mode = activity128Response;
      if (mode === "slow") {
        res.on("close", () => { if (!res.writableFinished) activity128Aborts++; });
        await new Promise(resolve => setTimeout(resolve, 17_000));
        if (res.destroyed) return;
      } else if (mode === "malformed" || mode === "failure") {
        res.writeHead(mode === "failure" ? 503 : 200, { "Content-Type": "application/json" });
        return res.end(mode === "failure" ? '{"code":"fixture","message":"Temporary outage"}' : '[{"id":"invalid-id"}]');
      }
    }
    if (offline) return req.socket.destroy();
    if (failInvitation && pathname === "/rest/v1/rpc/multiplayer_create_invitation_114") {
      res.writeHead(503, { "Content-Type": "application/json" });
      return res.end(JSON.stringify({ code: "PGRST000", message: "Temporary fixture outage" }));
    }
    if (slowFeed && pathname === "/rest/v1/rpc/multiplayer_feed_page_102") {
      await new Promise(resolve => setTimeout(resolve, 900));
    }
    const activityFixture = /^\/__test\/activity\/(slow-failure|normal)$/.exec(pathname);
    if (extendedActivity && activityFixture) {
      failActivity = activityFixture[1] === "slow-failure";
      return res.end("OK");
    }
    if (extendedActivity && failActivity && [
      "/rest/v1/rpc/multiplayer_activity_with_identity",
      "/rest/v1/rpc/multiplayer_activity_page_127",
    ].includes(pathname)) {
      await new Promise(resolve => setTimeout(resolve, 2200));
      res.writeHead(503, { "Content-Type": "application/json" });
      return res.end(JSON.stringify({ code: "PGRST000", message: "Temporary fixture outage" }));
    }
    if (finalPolish && editDelay && pathname === "/rest/v1/rpc/kebab_editor_update_107") {
      await new Promise(resolve => setTimeout(resolve, 3200));
      if (res.destroyed) return;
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
    if ((extendedActivity || collectionNavigation || finalPolish) && pathname === "/rest/v1/rpc/get_my_collections" && req.headers.authorization) {
      // The local schema's stub lacks the two computed production fields.
      const viewer = await call("/auth/v1/user", { jwt: req.headers.authorization.slice(7) });
      const sheetFixture = extendedActivity ? [{
        id: collectionFixtureID, name: "Sheet fixture", parent_id: null,
        item_count: client122 ? 1 : 0, updated_at: new Date().toISOString()
      }] : [];
      const rows = viewer.id === author.id ? [...sheetFixture, ...navigationCollections] : firstCollections.get(viewer.id) ?? [];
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
    const target = new URL(req.url,
      client118 && pathname.startsWith("/storage/") ? "http://127.0.0.1:55562" : backend);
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
