import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { once } from "node:events";
import { createServer } from "node:http";
import { createEntry } from "./multiplayer_live_test.mjs";

// Used only by the explicitly requested native hosted QA run. The bridge
// carries a one-time code for a disposable recipient and triggers the other
// fixture's reply through the same RPC used by the iOS client.
export async function runHostedFocus({ request, signIn, observeShare, origin, publishable }) {
  const tag = randomUUID();
  const [author, recipient, outsider] = await Promise.all(
    ["avery", "blake", "outsider"].map(name => signIn(`${name}-focus-${tag}@kebab.example`))
  );
  const root = await createEntry(request, author, "Hosted focused-thread fixture");
  const { context_id } = await request("/rest/v1/rpc/multiplayer_share_with_email", {
    jwt: author.jwt, method: "POST", body: {
      p_entry_id: root, p_email: recipient.email, p_opaque_token: randomBytes(32).toString("base64url"),
      p_mutation_id: randomUUID()
    }
  });
  async function append(user, id, parent, text) {
    return request("/rest/v1/rpc/multiplayer_append_reply", {
      jwt: user.jwt, method: "POST", body: {
        p_context_id: context_id, p_entry_id: id, p_parent_id: parent, p_content: text, p_mutation_id: id
      }
    });
  }

  const focus = randomUUID();
  const incoming = randomUUID();
  await append(recipient, focus, root, "A comment to focus");
  const generated = await request("/auth/v1/admin/generate_link", {
    admin: true, method: "POST", body: { type: "magiclink", email: recipient.email }
  });
  let otp = generated.email_otp ?? generated.properties?.email_otp;
  assert.match(otp, /^\d{6}$/);

  let sent;
  let finish;
  let timeout;
  const completed = new Promise((resolve, reject) => {
    finish = resolve;
    timeout = setTimeout(() => reject(new Error("Native focused-thread test timed out")), 240_000);
  });
  const server = createServer(async (req, res) => {
    res.setHeader("Content-Type", "application/json");
    res.setHeader("Cache-Control", "no-store");
    const path = req.url;
    if (req.method === "GET" && path === "/session" && otp) {
      res.end(JSON.stringify({ email: recipient.email, otp, origin, publishable }));
      otp = undefined;
    } else if (req.method === "POST" && path === "/reply") {
      sent ??= (async () => {
        const checkSignal = await observeShare({ recipient, outsider, subjectID: incoming });
        await append(author, incoming, focus, "A reply delivered live");
        return checkSignal;
      })();
      try {
        await sent;
        res.end("{}");
      } catch {
        res.writeHead(502).end("{}");
      }
    } else if (req.method === "POST" && path === "/finish") {
      res.end("{}");
      finish();
    } else {
      res.writeHead(404).end("{}");
    }
  });
  try {
    server.listen(55591, "127.0.0.1");
    await once(server, "listening");
    console.log("Hosted focused-thread fixture is ready for the native test.");
    await completed;
    assert(sent, "Native test did not deliver the fixture reply");
    await (await sent)();
    const replies = await request(`/rest/v1/multiplayer_entries_102?id=eq.${incoming}`, { jwt: recipient.jwt });
    assert.equal(replies.length, 1);
    assert.equal(replies[0].parent_id, focus);
    console.log("The focused reply and scoped Realtime signal were confirmed against the hosted project.");
  } finally {
    clearTimeout(timeout);
    server.close();
    server.closeAllConnections();
  }
}
