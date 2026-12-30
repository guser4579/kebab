import { createServer, request as proxy } from "node:http";
import { randomBytes, randomUUID } from "node:crypto";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

const rootGateway = "http://127.0.0.1:55540";
const tag = randomUUID();
const rpc = (user, name, body) => call(`/rest/v1/rpc/multiplayer_${name}`, {
  method: "POST", jwt: user.jwt, body
});
const share = (author, target, root) => rpc(author, "share_with_email", {
  p_entry_id: root, p_email: target.email,
  p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
});

for (const appearance of ["light", "dark", "large"]) {
  const viewer = await login(`viewer-activity-125-${appearance}-${tag}@kebab.example`);
  const author = await login(`author-activity-125-${appearance}-${tag}@kebab.example`);
  const root = await createEntry(call, author, "Activity 125 weekend plan\n- [ ] Pack the book");
  const { context_id } = await share(author, viewer, root);
  const append = async (parent, content) => {
    const id = randomUUID();
    return rpc(author, "append_reply", {
      p_entry_id: id, p_context_id: context_id, p_parent_id: parent,
      p_content: content, p_mutation_id: id
    });
  };
  const first = await append(root, "Activity 125 first reply");
  await append(first, "Activity 125 nested reply");
  const locked = await createEntry(call, viewer, "Activity 125 private reference fixture");
  const requestRoot = await createEntry(call, viewer, `Activity 125 plan reference\nhttps://kebab.example/entry/${locked}`);
  await share(viewer, author, requestRoot);
  const [reference] = await rpc(author, "resolve_references", { p_source_entry_id: requestRoot });
  await rpc(author, "request_access", {
    p_reference_id: reference.reference_id, p_mutation_id: randomUUID()
  });
}

let offline = false;
createServer((req, res) => {
  if (req.url === "/__test/network/down" || req.url === "/__test/network/up") {
    offline = req.url.endsWith("/down");
    res.end("OK");
    return;
  }
  if (offline) {
    res.writeHead(503, { "Content-Type": "application/json" }).end('{"message":"Offline fixture"}');
    return;
  }
  const upstream = proxy(new URL(req.url, rootGateway), {
    method: req.method, headers: { ...req.headers, host: "127.0.0.1:55540" }
  }, (upstreamResponse) => {
    res.writeHead(upstreamResponse.statusCode, upstreamResponse.headers);
    upstreamResponse.pipe(res);
  });
  upstream.on("error", () => res.writeHead(502).end());
  req.pipe(upstream);
}).listen(55576, "127.0.0.1", () => console.log("Activity Center fixture ready."));
