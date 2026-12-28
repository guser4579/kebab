import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runClient99Contract({ request, author, recipient, outsider, onboarded }) {
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/multiplayer_${name}`, { jwt: user?.jwt, method: "POST", body, status });
  async function profile(user, name) {
    const path = `/rest/v1/profiles?id=eq.${user.id}`;
    const existing = await request(path, { jwt: user.jwt });
    const updated = existing.length
      ? await request(path, { jwt: user.jwt, method: "PATCH", body: { display_name: name } })
      : await request("/rest/v1/profiles", {
        jwt: user.jwt, method: "POST", body: { id: user.id, email: user.email, display_name: name }
      });
    assert.equal(updated[0]?.display_name, name);
  }
  for (const [user, name] of [[author, "Avery"], [recipient, "Blake"], [onboarded, "Drew"]]) {
    await profile(user, name);
  }
  const privateEntry = await createEntry(request, author, "Avery private notes");
  const root = await createEntry(request, author, `Weekend picnic\nhttps://kebab.example/entry/${privateEntry}`);
  const entry = { p_entry_id: root };
  const rows = (user, id) => request(`/rest/v1/entries?id=eq.${id}&select=id,content,revision,resurface_count,deleted_at,share_context_id`,
    { jwt: user.jwt });

  const link = await rpc(author, "copy_entry_link", entry);
  assert.match(link, /^[0-9a-f]{64}$/);
  assert.equal(await rpc(author, "copy_entry_link", entry), link);
  const linkArg = { p_token: link };
  await rpc(null, "open_entry_link", linkArg, 401);
  await rpc(recipient, "copy_entry_link", entry, 403);
  assert.equal((await rows(author, root))[0].share_context_id, null);
  assert.deepEqual(await rows(recipient, root), []);
  assert.deepEqual(await rpc(recipient, "open_entry_link", linkArg), { state: "locked" });
  assert.deepEqual(await rpc(author, "open_entry_link", linkArg), { state: "available", entry_id: root });
  assert.deepEqual(await rpc(recipient, "open_entry_link", { p_token: root }), { state: "unavailable" });
  assert.deepEqual(await Promise.all([rpc(recipient, "request_entry_link", linkArg),
    rpc(recipient, "request_entry_link", linkArg)]), [{ state: "requested" }, { state: "requested" }]);
  assert.deepEqual(await rpc(outsider, "entry_link_requests"), []);
  const pending = await rpc(author, "entry_link_requests");
  assert.equal(pending.filter((row) => row.entry_id === root).length, 1);
  const approval = { p_request_id: pending[0].id, p_approve: true };
  assert.equal(pending[0].requester_name, "Blake");
  await rpc(outsider, "decide_entry_link", approval, 403);
  await Promise.all([rpc(author, "decide_entry_link", approval), rpc(author, "decide_entry_link", approval)]);
  await rpc(author, "decide_entry_link", { ...approval, p_approve: false }, 409);
  assert.deepEqual(await rpc(recipient, "open_entry_link", linkArg), { state: "available", entry_id: root });
  const [shared] = await rows(recipient, root);
  assert.equal(shared.content, "Weekend picnic\n[Kebab reference]");
  assert.deepEqual(await rows(recipient, privateEntry), []);
  assert.equal((await rpc(recipient, "resolve_references", { p_source_entry_id: root }))[0].target_entry_id, null);
  assert.equal(await rpc(outsider, "entry_attribution", entry), null);

  await rpc(outsider, "request_entry_link", linkArg);
  const denied = (await rpc(author, "entry_link_requests")).find((row) => row.entry_id === root);
  await rpc(author, "decide_entry_link", { p_request_id: denied.id, p_approve: false });
  assert.deepEqual(await rpc(outsider, "open_entry_link", linkArg), { state: "denied" });
  await rpc(author, "revoke_entry_link", entry);
  await rpc(author, "revoke_entry_link", entry);
  assert.deepEqual(await rpc(recipient, "open_entry_link", linkArg), { state: "unavailable" });
  assert.equal((await rows(recipient, root)).length, 1);
  const rotated = await rpc(author, "copy_entry_link", entry);
  assert.notEqual(rotated, link);
  assert.deepEqual(await rpc(outsider, "request_entry_link", { p_token: rotated }), { state: "requested" });
  await rpc(author, "revoke_entry_link", entry);
  assert.deepEqual(await rpc(author, "entry_link_requests"), []);

  assert.deepEqual(await rpc(author, "entry_attribution", entry), { author: "Avery", sharer: null, deleted_by: null });
  assert.deepEqual(await rpc(recipient, "entry_attribution", entry), { author: "Avery", sharer: "Avery", deleted_by: null });
  const context = shared.share_context_id;
  const reply = randomUUID();
  const nested = randomUUID();
  await rpc(recipient, "append_reply", {
    p_context_id: context, p_entry_id: reply, p_parent_id: root, p_mutation_id: reply, p_content: "Blake replies"
  });
  await rpc(author, "append_reply", {
    p_context_id: context, p_entry_id: nested, p_parent_id: reply, p_mutation_id: nested, p_content: "Avery replies"
  });
  assert.deepEqual(await rpc(author, "entry_attribution", { p_entry_id: reply }),
    { author: "Blake", sharer: null, deleted_by: null });
  assert.deepEqual(await rpc(recipient, "entry_attribution", { p_entry_id: nested }),
    { author: "Avery", sharer: null, deleted_by: null });
  await rpc(recipient, "delete_entry", { p_entry_id: reply, p_expected_revision: 0, p_mutation_id: randomUUID() });
  assert.deepEqual(await rpc(author, "entry_attribution", { p_entry_id: reply }),
    { author: "Blake", sharer: null, deleted_by: "Blake" });

  const feedRoot = async (user) => (await rpc(user, "get_feed_page")).find((row) => row.id === root);
  const authorBefore = await feedRoot(author);
  const recipientBefore = await feedRoot(recipient);
  await rpc(recipient, "set_hidden", { p_context_id: context, p_hidden: true, p_mutation_id: randomUUID() });
  assert.equal(await feedRoot(recipient), undefined);
  const resurface = { ...entry, p_mutation_id: randomUUID() };
  await rpc(outsider, "resurface_for_viewer", resurface, 403);
  assert.deepEqual(await Promise.all([rpc(recipient, "resurface_for_viewer", resurface),
    rpc(recipient, "resurface_for_viewer", resurface)]), [1, 1]);
  assert.equal((await feedRoot(recipient)).resurface_count, 1);
  assert(new Date((await feedRoot(recipient)).feed_order_at) > new Date(recipientBefore.feed_order_at));
  assert.equal((await feedRoot(author)).feed_order_at, authorBefore.feed_order_at);
  assert.equal((await feedRoot(author)).resurface_count, authorBefore.resurface_count);
  assert.equal((await rows(recipient, root))[0].revision, shared.revision);
  const personal = `/rest/v1/multiplayer_viewer_resurfaces?context_id=eq.${context}&select=resurface_count`;
  assert.deepEqual(await request(personal, { jwt: author.jwt }), []);
  assert.deepEqual(await request(personal, { jwt: recipient.jwt }), [{ resurface_count: 1 }]);
  assert.equal(await rpc(author, "resurface_for_viewer", { ...entry, p_mutation_id: randomUUID() }), 1);
  assert.equal((await feedRoot(recipient)).resurface_count, 2);
  assert.equal((await feedRoot(author)).resurface_count, 1);

  assert.equal(await rpc(recipient, "has_unread"), true);
  for (const notification of await rpc(recipient, "activity_inbox")) {
    await rpc(recipient, "mark_notification_read", { p_notification_id: notification.id, p_mutation_id: randomUUID() });
  }
  assert.equal(await rpc(recipient, "has_unread"), false);
  await rpc(author, "share_with_email", {
    ...entry, p_email: onboarded.email, p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  });
  assert.equal((await feedRoot(onboarded)).resurface_count, 1);
  const [pinned] = await request("/rest/v1/entries", {
    jwt: author.jwt, method: "POST", body: {
      user_id: author.id, content: "Pinned shared entry", pinned_at: new Date().toISOString()
    }
  });
  await rpc(author, "share_with_email", {
    p_entry_id: pinned.id, p_email: onboarded.email,
    p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  });
  const pinnedResurface = { p_entry_id: pinned.id, p_mutation_id: randomUUID() };
  assert.equal(await rpc(author, "resurface_for_viewer", pinnedResurface), 1);
  assert.equal(await rpc(author, "resurface_for_viewer", pinnedResurface), 1);
  assert.equal((await rows(author, pinned.id))[0].resurface_count, 0);
  const ownerPinned = (await rpc(author, "get_feed_page")).find((row) => row.id === pinned.id);
  assert.equal(ownerPinned.resurface_count, 1);
  assert(ownerPinned.pinned_at);
  assert.equal((await rpc(onboarded, "get_feed_page")).find((row) => row.id === pinned.id).resurface_count, 0);
  console.log("Client 99 HTTP contract passed for links, private references, attribution, viewer-only resurface and unread state.");
  return { root, reply, nested, context };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const visual = process.argv.includes("--seed-visual");
  const prefix = randomUUID().slice(0, 8);
  const [author, recipient, outsider, onboarded] = await Promise.all(
    ["avery", "blake", "casey", "drew"].map((name) => login(`${name}-${visual ? "visual" : "99"}-${prefix}@kebab.example`))
  );
  const result = await runClient99Contract({ request: call, author, recipient, outsider, onboarded });
  if (visual) {
    const rpc = (user, name, body) => call(`/rest/v1/rpc/multiplayer_${name}`, { jwt: user.jwt, method: "POST", body });
    for (const [user, content] of [[author, "Avery adds napkins"], [onboarded, "A collaborator who later retired"]]) {
      const id = randomUUID();
      await rpc(user, "append_reply", {
        p_context_id: result.context, p_entry_id: id, p_parent_id: result.root, p_content: content, p_mutation_id: id
      });
    }
    await rpc(onboarded, "prepare_account_deletion", { p_mutation_id: randomUUID() });
    await createEntry(call, author, "Share and Reminder comparison");
    console.log(JSON.stringify({ author: author.email, recipient: recipient.email, root: result.root }));
  }
}
