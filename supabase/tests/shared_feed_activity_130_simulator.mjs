// Loopback fixture for native feed, exact-read, roster and scrolling tests.
import { connect } from "node:net";
import { createServer, request as proxy } from "node:http";
import { randomBytes, randomUUID } from "node:crypto";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
const port = 55582;
const suffix = randomUUID();
const names = [
  ["avery", "Avery Carter — Design Research and Collaboration"],
  ["blake", "Blake Morgan"],
  ["casey", "Casey Ellis"],
  ["devon", "Devon Rivera"],
  ["evan", "Evan Park"]
];
const people = await Promise.all(names.map(async ([role, display_name]) => {
  const user = await login(`${role}-shared-130-${suffix}@kebab.example`);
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
for (let index = 0; index < 7; index++) {
  await createEntry(call, avery, `130 Earlier history ${index}`);
}
await createEntry(call, avery, "130 Older personal entry");
const shared = await createEntry(call, avery, [
  "130 Shared conversation",
  ...Array.from({ length: 38 }, (_, index) => `Line ${index + 1} of the shared project notes.`)
].join("\n"));
const { context_id } = await share(shared, blake);
for (const user of [casey, devon, evan]) await share(shared, user);
await createEntry(call, avery, "130 Newer personal entry");
const replyIDs = new Map();
let online = true;
const channels = new Set();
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
  const { pathname } = new URL(req.url, `http://127.0.0.1:${port}`);
  const answer = result => res.writeHead(200, { "content-type": "application/json" }).end(JSON.stringify(result));
  if (pathname.startsWith("/__test/")) {
    try {
      if (pathname.endsWith("/first")) {
        await addReply(blake, "first", "Blake’s exact first reply");
      } else if (pathname.endsWith("/second")) {
        await addReply(casey, "second", "Casey’s exact nested reply", replyIDs.get("first"));
      } else if (pathname.endsWith("/during-drag")) {
        setTimeout(() => addReply(blake, "first", "Blake’s exact first reply").catch(err => console.error(err.message)), 750);
      } else if (pathname.endsWith("/revoke")) {
        await rpc(avery, "revoke_member", { p_context_id: context_id, p_user_id: evan.id, p_mutation_id: randomUUID() });
      } else if (pathname.endsWith("/offline-setup")) {
        const root = await createEntry(call, avery, "130 Offline shared root");
        await share(root, blake);
        await createEntry(call, avery, "130 Offline personal checkpoint");
      } else if (pathname.endsWith("/down")) {
        online = false;
        for (const channel of channels) channel.destroy();
      } else if (pathname.endsWith("/up")) {
        online = true;
      } else if (pathname.endsWith("/receipts")) {
        const receipts = await rpc(avery, "activity_reply_receipts_130", {});
        return answer(receipts);
      }
      return answer({ ok: true });
    } catch (error) {
      console.error(error.message);
      return res.writeHead(500).end();
    }
  }
  if (!online) return req.socket.destroy();
  const forwarded = proxy(`http://127.0.0.1:${gateway}${req.url}`, {
    method: req.method, headers: req.headers
  }, upstream => {
    res.writeHead(upstream.statusCode, upstream.headers);
    upstream.pipe(res);
  });
  forwarded.on("error", () => res.writeHead(502).end());
  req.pipe(forwarded);
});

server.on("upgrade", (req, client, head) => {
  if (!online) return client.destroy();
  const upstream = connect(gateway, "127.0.0.1", () => {
    const header = req.rawHeaders.reduce((lines, value, index) =>
      index % 2 ? lines + value + "\r\n" : lines + value + ": ", "");
    upstream.write(`GET ${req.url} HTTP/1.1\r\n${header}\r\n`);
    upstream.write(head);
    client.pipe(upstream).pipe(client);
  });
  channels.add(upstream);
  upstream.on("close", () => { channels.delete(upstream); client.destroy(); });
  upstream.on("error", () => client.destroy());
  client.on("close", () => upstream.destroy());
  client.on("error", () => upstream.destroy());
});
server.listen(port, "127.0.0.1", () => console.log(`Shared Feed fixture ready on ${port}`));
