import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { once } from "node:events";
import { createServer } from "node:http";
import { createEntry } from "./multiplayer_live_test.mjs";

export async function runActivityAuthorizationGate({ request, signIn, observeShare, onStage, native }) {
  const tag = randomUUID();
  const rpc = (user, name, body = {}, status) => request(`/rest/v1/rpc/multiplayer_${name}`, {
    jwt: user.jwt, method: "POST", body, status
  });
  const source = (user, id) => request(`/rest/v1/multiplayer_entries_102?id=eq.${id}&select=id`, { jwt: user.jwt });
  const inboxes = (user) => Promise.all([
    rpc(user, "activity_inbox"), rpc(user, "activity_with_identity")
  ]);
  const assertTarget = async (user, kind, id) => {
    const [base, enriched] = await inboxes(user);
    const match = (row) => row.kind === kind && row.entry_id === id;
    assert.equal(base.filter(match).length, 1);
    assert.equal(enriched.filter(match).length, 1);
    const row = enriched.find(match);
    assert.equal(row.id, base.find(match).id);
    assert(row.actor);
    return row;
  };
  const grant = (author, user, root) => rpc(author, "share_with_email", {
    p_entry_id: root, p_email: user.email,
    p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  });
  const reply = (user, context, parent, id) => rpc(user, "append_reply", {
    p_entry_id: id, p_context_id: context, p_parent_id: parent,
    p_content: "Synthetic Activity Center authorization reply", p_mutation_id: randomUUID()
  });

  onStage("creating three isolated Activity Center accounts");
  const [owner, departing, collaborator] = await Promise.all(
    ["owner", "departing", "collaborator"].map((role) => signIn(`${role}-activity-${tag}@kebab.example`))
  );
  const root = await createEntry(request, owner, "Synthetic Activity Center authorization entry");
  const secondRoot = await createEntry(request, owner, "Synthetic Activity Center leave entry");

  onStage("direct share, new collaborator and authorized identity");
  assert.deepEqual(await inboxes(departing), [[], []]);
  assert.deepEqual(await inboxes(collaborator), [[], []]);
  const { outcome, context_id: context } = await grant(owner, departing, root);
  assert.equal(outcome, "shared");
  const receipt = await assertTarget(departing, "entry_shared", root);
  assert.deepEqual(await inboxes(collaborator), [[], []]);
  assert.deepEqual(await source(collaborator, root), []);
  assert.equal((await grant(owner, collaborator, root)).context_id, context);
  await assertTarget(collaborator, "entry_shared", root);
  assert.deepEqual(await source(collaborator, root), [{ id: root }]);
  const priorReply = randomUUID();
  await reply(departing, context, root, priorReply);
  await assertTarget(owner, "reply_added", priorReply);
  await assertTarget(collaborator, "reply_added", priorReply);

  onStage("hide from All retains entry permission and Activity");
  await rpc(departing, "set_hidden", { p_context_id: context, p_hidden: true, p_mutation_id: randomUUID() });
  assert.deepEqual(await rpc(departing, "feed_visibility", { p_entry_ids: [root] }), [{ id: root, visible: false }]);
  assert.deepEqual(await source(departing, root), [{ id: root }]);
  await assertTarget(departing, "entry_shared", root);

  onStage("revoked member is denied entry, thread and notification action");
  const revoke = () => rpc(owner, "revoke_member", {
    p_context_id: context, p_user_id: departing.id, p_mutation_id: randomUUID()
  });
  if (native) await verifyNativeRevocation({ request, departing, revoke, ...native });
  else await revoke();
  const [revokedBase, revokedEnriched] = await inboxes(departing);
  console.log(`After revoke, base inbox ${revokedBase.length}, identity inbox ${revokedEnriched.length}, generic identity rows ${revokedEnriched.filter(row => !row.entry_id && !row.actor).length}.`);
  assert.deepEqual(await source(departing, root), []);
  assert.deepEqual(await source(departing, priorReply), []);
  assert.deepEqual(await rpc(departing, "get_thread", { p_root_entry_id: root }), []);
  const deniedReceipt = await rpc(departing, "mark_notification_read", {
    p_notification_id: receipt.id, p_mutation_id: randomUUID()
  }, 500);
  assert.equal(deniedReceipt.code, "P0002");
  assert.equal(await rpc(departing, "has_unread"), false);
  const priorSignals = await request(
    `/rest/v1/multiplayer_realtime_signals?context_id=eq.${context}&kind=in.(activity,content_changed)&select=id`,
    { jwt: departing.jwt }
  );
  console.log(`Previously delivered activity/content signals readable after revoke: ${priorSignals.length}.`);
  const accessSignals = await request(
    `/rest/v1/multiplayer_realtime_signals?context_id=eq.${context}&kind=eq.membership_changed&select=subject_id`,
    { jwt: departing.jwt }
  );
  const hasEvictionSignal = accessSignals.some((signal) => signal.subject_id === root);

  onStage("remaining collaborator sends a reply after revocation");
  const nextReply = randomUUID();
  const checkSignal = await observeShare?.({
    recipient: owner, outsider: departing, subjectID: nextReply, outsiderOwnSignals: true
  });
  await reply(collaborator, context, root, nextReply);
  await checkSignal?.();
  await assertTarget(owner, "reply_added", nextReply);
  await assertTarget(collaborator, "reply_added", priorReply);
  assert.deepEqual(await source(collaborator, nextReply), [{ id: nextReply }]);
  assert.deepEqual(await source(departing, nextReply), []);

  onStage("voluntary leave and inbox authorization parity");
  const { context_id: secondContext } = await grant(owner, departing, secondRoot);
  await assertTarget(departing, "entry_shared", secondRoot);
  await rpc(departing, "leave_context", { p_context_id: secondContext, p_mutation_id: randomUUID() });
  const [leftBase, leftEnriched] = await inboxes(departing);
  console.log(`After leave, base inbox ${leftBase.length}, identity inbox ${leftEnriched.length}.`);
  assert.deepEqual(await source(departing, secondRoot), []);
  assert.equal(await rpc(departing, "has_unread"), false);
  assert.equal(revokedBase.length, 0, "base inbox contains revoked events");
  assert.equal(revokedEnriched.length, 0, "identity inbox contains revoked events");
  assert.equal(leftBase.length, 0, "base inbox contains left events");
  assert.equal(leftEnriched.length, 0, "identity inbox contains left events");
  assert.equal(priorSignals.length, 0, "expired membership can still read previous activity signals");
  assert(hasEvictionSignal, "the former member needs an entry-scoped cache invalidation");
  console.log("Hosted Activity Center authorization verified with three isolated accounts.");
}

async function verifyNativeRevocation({ request, departing, revoke, origin, publishable }) {
  const generated = await request("/auth/v1/admin/generate_link", {
    admin: true, method: "POST", body: { type: "magiclink", email: departing.email }
  });
  let otp = generated.email_otp ?? generated.properties?.email_otp;
  assert.match(otp, /^\d{6}$/);
  let complete;
  const finished = new Promise((resolve) => { complete = resolve; });
  let revocation;
  const server = createServer(async (req, res) => {
    res.setHeader("Content-Type", "application/json");
    res.setHeader("Cache-Control", "no-store");
    if (req.method === "GET" && req.url === "/session" && otp) {
      res.end(JSON.stringify({ email: departing.email, otp, origin, publishable }));
      otp = undefined;
    } else if (req.method === "POST" && req.url === "/revoke") {
      revocation ??= revoke();
      try { await revocation; res.end("{}"); }
      catch { res.writeHead(502).end("{}"); }
    } else if (req.method === "POST" && req.url === "/finish") {
      res.end("{}");
      complete();
    } else {
      res.writeHead(404).end("{}");
    }
  });

  const deadline = AbortSignal.timeout(160_000);
  try {
    server.listen(55574, "127.0.0.1");
    await once(server, "listening");
    console.log("The hosted Activity revocation fixture is ready for the native test.");
    await Promise.race([finished, once(deadline, "abort").then(() => {
      throw new Error("Native Activity revocation timed out");
    })]);
    assert(revocation, "Native test did not revoke the grant");
    await revocation;
    console.log("Native Activity detail and cached inbox cleared after a hosted revocation.");
  } finally {
    server.close();
    server.closeAllConnections();
  }
}
