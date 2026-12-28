import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath } from "node:url";

const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55440);
const base = `http://127.0.0.1:${gateway}`;
const mail = `http://127.0.0.1:${gateway + 3}`;
const key = process.env.KEBAB_MULTIPLAYER_SUPABASE_KEY;
const token = () => randomBytes(32).toString("base64url");

export async function call(path, { jwt, method = "GET", body, status } = {}) {
  const headers = { "Content-Type": "application/json", Prefer: "return=representation" };
  if (key) headers.apikey = key;
  if (jwt) headers.Authorization = `Bearer ${jwt}`;
  const response = await fetch(base + path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await response.text();
  const result = text ? JSON.parse(text) : null;
  if (status) assert.equal(response.status, status, `${method} ${path} (${result?.code ?? ""})`);
  else assert(response.ok, `${method} ${path}: ${response.status} ${result?.code ?? ""} ${result?.message ?? ""}`);
  return result;
}

export async function login(email) {
  const start = new Date();
  await call("/auth/v1/otp", { method: "POST", body: { email, create_user: true } });
  for (let attempt = 0; attempt < 30; attempt++) {
    const inbox = await (await fetch(`${mail}/api/v1/messages`)).json();
    const mailRow = inbox.messages.find((row) => row.To.some((to) => to.Address === email) &&
      new Date(row.Created).getTime() >= start.getTime() - 1500);
    if (mailRow) {
      const message = await (await fetch(`${mail}/api/v1/message/${mailRow.ID}`)).json();
      const code = (message.Text ?? "").match(/sign-in code:\s*(\d{6})/)?.[1] ??
        (message.HTML ?? "").match(/sign-in code:\s*(\d{6})/)?.[1];
      if (code) {
        const { user, access_token } = await call("/auth/v1/verify", {
          method: "POST", body: { email, token: code, type: "email" }
        });
        return { id: user.id, jwt: access_token, email };
      }
      throw new Error("Local email is missing the OTP template code");
    }
    await delay(250);
  }
  throw new Error("Mailpit did not receive the local sign-in code");
}

export async function createEntry(request, user, content, parent) {
  const [row] = await request("/rest/v1/entries", {
    jwt: user.jwt, method: "POST",
    body: { user_id: user.id, content, ...(parent ? { parent_id: parent, root_id: parent, depth: 1 } : {}) }
  });
  return row.id;
}

export async function runMultiplayerContract({
  request, signIn, verifyMedia, verifyProjections = false, observeShare, onStage = () => {}
}) {
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/multiplayer_${name}`, { jwt: user?.jwt, method: "POST", body, status });
  const rows = (user, id) =>
    request(`/rest/v1/entries?id=eq.${id}&select=id,content,revision,deleted_at,share_context_id`, { jwt: user.jwt });
  const create = (user, content, parent) => createEntry(request, user, content, parent);
  const prefix = randomUUID().slice(0, 8);
  const email = (name) => `${name}-${prefix}@kebab.example`;
  const a = await signIn(email("avery"));
  const b = await signIn(email("blake"));
  const c = await signIn(email("casey"));
  const privateEntry = await create(a, "Private reference text");
  const root = await create(a, `Picnic plan\nhttps://kebab.example/entry/${privateEntry}`);
  const existing = await create(a, "Already in the thread", root);
  onStage("standalone sharing, feed and Activity Center");
  assert.deepEqual(await rows(b, root), []);
  assert.deepEqual(await rows(c, root), []);

  const share = { p_entry_id: root, p_email: email("blake"), p_opaque_token: token(), p_mutation_id: randomUUID() };
  const confirmShare = await observeShare?.({ recipient: b, outsider: c });
  const grant = await rpc(a, "share_with_email", share);
  await confirmShare?.();
  assert.equal(grant.outcome, "shared");
  assert.deepEqual(await rpc(a, "share_with_email", share), grant);
  assert.equal((await rpc(a, "share_with_email", { ...share, p_email: email("casey") }, 409)).code, "23505");
  assert.equal((await rows(b, root))[0].content, "Picnic plan\n[Kebab reference]");
  assert.deepEqual(await rows(b, privateEntry), []);
  assert.deepEqual(await rows(c, root), []);
  assert.deepEqual((await request(`/rest/v1/multiplayer_share_members?context_id=eq.${grant.context_id}&select=user_id`,
    { jwt: b.jwt })).map((row) => row.user_id), [b.id]);
  assert((await rpc(b, "get_feed_page")).some((row) => row.id === root && row.comment_count === 1));
  assert.deepEqual((await rpc(b, "get_thread", { p_root_entry_id: root })).map((row) => row.id), [root, existing]);
  const activity = await rpc(b, "activity_inbox");
  assert.equal(activity.filter((row) => row.kind === "entry_shared" && row.entry_id === root).length, 1);
  assert(!JSON.stringify(activity).includes("Picnic"));
  await rpc(b, "mark_notification_read", { p_notification_id: activity[0].id, p_mutation_id: randomUUID() });
  assert((await rpc(b, "activity_inbox"))[0].read_at);

  onStage("private reference access request and author approval");
  const references = await rpc(b, "resolve_references", { p_source_entry_id: root });
  assert.equal(references[0].access_state, "locked");
  assert.equal(references[0].target_entry_id, null);
  assert.deepEqual(await rpc(c, "resolve_references", { p_source_entry_id: root }), []);
  const accessRequest = await rpc(b, "request_access", {
    p_reference_id: references[0].reference_id, p_mutation_id: randomUUID()
  });
  assert((await rpc(a, "activity_inbox")).some((row) => row.kind === "access_requested"));
  if (verifyProjections) {
    assert.deepEqual(await rpc(b, "incoming_access_requests"), []);
    assert.deepEqual(await rpc(c, "incoming_access_requests"), []);
    assert((await rpc(a, "incoming_access_requests")).some((row) =>
      row.request_id === accessRequest && row.target_entry_id === privateEntry));
    const decision = { p_request_id: accessRequest, p_approve: true, p_mutation_id: randomUUID() };
    assert.equal((await rpc(c, "resolve_access_request", decision, 403)).code, "42501");
    assert.equal(await rpc(a, "resolve_access_request", decision), "approved");
    assert.equal((await rpc(b, "resolve_references", { p_source_entry_id: root }))[0].target_entry_id, privateEntry);
    assert.equal((await rows(b, privateEntry)).length, 1);
    assert.deepEqual(await rows(c, privateEntry), []);
  }
  const confirmMediaRevocation = await verifyMedia?.({ author: a, member: b, outsider: c, root });

  onStage("concurrent idempotent replies, outsider denial and legacy reply routing");
  const reply = { p_entry_id: randomUUID(), p_context_id: grant.context_id, p_parent_id: existing,
    p_content: "Blake’s comment", p_mutation_id: randomUUID() };
  await rpc(c, "append_reply", reply, 403);
  assert.deepEqual(await Promise.all([rpc(b, "append_reply", reply), rpc(b, "append_reply", reply)]),
    [reply.p_entry_id, reply.p_entry_id]);
  assert.equal((await rpc(b, "append_reply", { ...reply, p_content: "Changed retry" }, 409)).code, "23505");
  assert.equal((await rpc(a, "activity_inbox")).filter((row) => row.entry_id === reply.p_entry_id).length, 1);
  await request("/rest/v1/entries", { jwt: a.jwt, method: "POST", status: 403, body: {
    user_id: a.id, parent_id: root, root_id: root, depth: 1, content: "Old reply route"
  } });
  onStage("author-only revision-checked edits and comment tombstones");
  const edit = { p_entry_id: reply.p_entry_id, p_expected_revision: 0,
    p_content: "Updated comment", p_mutation_id: randomUUID() };
  await rpc(a, "update_entry", edit, 403);
  assert.equal(await rpc(b, "update_entry", edit), 1);
  assert.equal((await rpc(b, "update_entry", { ...edit, p_mutation_id: randomUUID() },
    verifyProjections ? 409 : 500)).code, verifyProjections ? "PT409" : "40001");
  const descendant = { ...reply, p_entry_id: randomUUID(), p_parent_id: reply.p_entry_id,
    p_content: "Preserved descendant", p_mutation_id: randomUUID() };
  await rpc(a, "append_reply", descendant);
  const deletion = { p_entry_id: reply.p_entry_id, p_expected_revision: 1, p_mutation_id: randomUUID() };
  await rpc(a, "delete_entry", deletion, 403);
  if (verifyProjections) {
    assert.equal((await rpc(b, "delete_entry", { ...deletion, p_expected_revision: 0, p_mutation_id: randomUUID() },
      409)).code, "PT409");
  }
  assert.equal(await rpc(b, "delete_entry", deletion), 2);
  assert.equal((await rows(b, reply.p_entry_id))[0].content, "");
  assert((await rows(b, reply.p_entry_id))[0].deleted_at);
  assert.equal((await rows(b, descendant.p_entry_id))[0].content, descendant.p_content);
  assert.equal(await rpc(a, "resurface_entry", { p_entry_id: root, p_mutation_id: randomUUID() }), 1);
  await rpc(b, "resurface_entry", { p_entry_id: root, p_mutation_id: randomUUID() }, 403);

  onStage("per-user hide and leave");
  await rpc(b, "set_hidden", { p_context_id: grant.context_id, p_hidden: true, p_mutation_id: randomUUID() });
  assert(!(await rpc(b, "get_feed_page")).some((row) => row.id === root));
  assert.deepEqual(await rpc(b, "feed_visibility", { p_entry_ids: [root] }), [{ id: root, visible: false }]);
  assert.equal((await rows(b, root)).length, 1);
  assert((await rpc(a, "get_feed_page")).some((row) => row.id === root));
  await rpc(b, "leave_context", { p_context_id: grant.context_id, p_mutation_id: randomUUID() });
  assert.deepEqual(await rows(b, root), []);
  assert.deepEqual(await rows(b, reply.p_entry_id), []);
  assert.deepEqual(await rpc(b, "activity_inbox"), []);
  await confirmMediaRevocation?.();

  onStage("email-bound signup claim and revoke");
  const link = { ...share, p_email: email("new"), p_opaque_token: token(), p_mutation_id: randomUUID() };
  assert.equal((await rpc(a, "share_with_email", link)).outcome, "onboarding");
  const claim = { p_opaque_token: link.p_opaque_token, p_mutation_id: randomUUID() };
  await rpc(c, "claim_onboarding", claim, 403);
  const newUser = await signIn(email("new"));
  assert.deepEqual(await rows(newUser, root), []);
  assert.equal(await rpc(newUser, "claim_onboarding", claim), root);
  assert.equal(await rpc(newUser, "claim_onboarding", claim), root);
  assert.equal((await rpc(newUser, "activity_inbox")).filter((row) => row.entry_id === root).length, 1);
  await rpc(a, "revoke_member", {
    p_context_id: grant.context_id, p_user_id: newUser.id, p_mutation_id: randomUUID()
  });
  assert.deepEqual(await rows(newUser, root), []);
  await rpc(newUser, "claim_onboarding", claim, 403);
  return { author: a, recipient: b, outsider: c, onboarded: newUser, root };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (process.argv[2] === "--seed-ui") {
    await login("blake@kebab.example");
    const avery = await login("avery@kebab.example");
    const privateEntry = await createEntry(call, avery, "Avery's private preparation notes");
    const root = await createEntry(call, avery, `Picnic plan for Saturday\nhttps://kebab.example/entry/${privateEntry}`);
    await createEntry(call, avery, "Bring a blanket", root);
    console.log("Seeded Avery and Blake accounts and Avery’s private thread");
  } else {
    await runMultiplayerContract({
      request: call, signIn: login, verifyProjections: process.argv.includes("--verify-projections")
    });
    console.log("Live multiplayer HTTP assertions passed for four GoTrue accounts");
  }
}
