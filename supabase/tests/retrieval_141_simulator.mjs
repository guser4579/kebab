// Native retrieval QA with synthetic accounts against the local Supabase stack.
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { readFile } from "node:fs/promises";
import { createServer, request as proxy } from "node:http";
process.env.KEBAB_LOCAL_GATEWAY_PORT ??= "55540";
const { call, createEntry, login } = await import("./multiplayer_live_test.mjs");
const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT);
const origin = "http://127.0.0.1:" + gateway;
const tag = randomUUID().slice(0, 8);
const [avery, blake, casey] = await Promise.all(["avery", "blake", "casey"].map(
  name => login(name + "-retrieval-141-" + tag + "@kebab.example")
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
const photoPath = avery.id + "/" + joke + "-0.jpg";
const photoToken = randomUUID();
if (photo) {
  await call("/rest/v1/entries?id=eq." + joke, { method: "PATCH", jwt: avery.jwt,
    body: { attachments: [{ type: "image", url: "editor:" + photoPath }] } });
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

let offline = false;
let delay = 0;
const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, origin);
    if (url.pathname === "/__test/network/down" || url.pathname === "/__test/network/up") {
      offline = url.pathname.endsWith("/down");
      return res.end("OK");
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
    if (photo && url.pathname === "/storage/v1/object/sign/entry-files/" + photoPath && req.method === "POST") {
      const jwt = /^Bearer (\S+)$/.exec(req.headers.authorization ?? "")?.[1];
      if (!jwt) return res.writeHead(401).end();
      const viewer = await call("/auth/v1/user", { jwt });
      if (viewer.id !== avery.id) return res.writeHead(403).end();
      return res.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify({
        signedURL: "/object/sign/retrieval-fixture/" + photoToken
      }));
    }
    if (photo && url.pathname === "/storage/v1/object/sign/retrieval-fixture/" + photoToken && req.method === "GET") {
      return res.writeHead(200, { "Content-Type": "image/jpeg" }).end(photo);
    }
    if (url.pathname.endsWith("/multiplayer_search_page_118") && delay) {
      await new Promise(resolve => setTimeout(resolve, delay));
      if (res.destroyed) return;
    }
    if (url.pathname.endsWith("/get_my_collections") && req.headers.authorization) {
      const user = await call("/auth/v1/user", { jwt: req.headers.authorization.slice(7) });
      const now = new Date().toISOString();
      res.setHeader("Content-Type", "application/json");
      return res.end(JSON.stringify(user.id === avery.id ? [
        { id: parentID, name: "Research 141", parent_id: null, item_count: 1, updated_at: now },
        { id: childID, name: "Team Notes 141", parent_id: parentID, item_count: 1, updated_at: now }
      ] : []));
    }
    const upstream = proxy(url, { method: req.method, headers: req.headers }, response => {
      res.writeHead(response.statusCode, response.headers);
      response.pipe(res);
    });
    upstream.on("error", () => res.writeHead(502).end());
    req.pipe(upstream);
  } catch {
    res.writeHead(503).end();
  }
});
server.listen(55592, "127.0.0.1", () => console.log("Retrieval 141 native fixture ready on loopback."));
