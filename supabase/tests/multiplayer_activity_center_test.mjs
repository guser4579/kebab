import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { createEntry } from "./multiplayer_live_test.mjs";

export async function runActivityCenterContract({ request, signIn, onStage = () => {}, fileInCollection = false }) {
  const tag = randomUUID();
  const [author, reader, outsider] = await Promise.all(["owner", "reader", "outside"].map(
    (name) => signIn(`${name}-center-${tag}@kebab.example`)
  ));
  const rpc = (user, name, body = {}, status) => request(`/rest/v1/rpc/multiplayer_${name}`,
    { jwt: user.jwt, method: "POST", body, status });
  const inbox = () => rpc(reader, "activity_page_125");
  const cues = () => rpc(reader, "activity_reply_cues_125");
  const root = await createEntry(request, author, "Activity Center test checklist\n- [ ] Read the plan");
  if (fileInCollection) {
    onStage("filing the shared root in a collection with a fixture viewer");
    const created = await request("/rest/v1/rpc/create_collection", {
      method: "POST", jwt: author.jwt, body: { p_name: "Synthetic Activity collection" }
    });
    const collection = Array.isArray(created) ? created[0] : created;
    assert(collection?.id);
    await request("/rest/v1/rpc/move_entry_to_collection", {
      method: "POST", jwt: author.jwt, body: { p_entry_id: root, p_collection_id: collection.id }
    });
    // The collection membership is a fixture. Entry access still requires the
    // normal share grant below, separate from membership in the collection.
    await request("/rest/v1/collection_members", {
      method: "POST", admin: true, body: { collection_id: collection.id, user_id: reader.id, role: "viewer" }
    });
    const [member] = await request(`/rest/v1/collections?id=eq.${collection.id}&select=id`, { jwt: reader.jwt });
    assert.equal(member.id, collection.id);
    assert.deepEqual(await request(`/rest/v1/multiplayer_entries_102?id=eq.${root}&select=id`, { jwt: reader.jwt }), []);
  }
  const { context_id: context } = await rpc(author, "share_with_email", {
    p_entry_id: root, p_email: reader.email, p_opaque_token: randomBytes(32).toString("base64url"),
    p_mutation_id: randomUUID()
  });
  const append = async (parent, content) => {
    const id = randomUUID();
    return rpc(author, "append_reply", {
      p_entry_id: id, p_context_id: context, p_parent_id: parent, p_content: content, p_mutation_id: id
    });
  };

  onStage("authorized root summaries and exact reply cues");
  const first = await append(root, "First reply");
  const nested = await append(first, "Nested reply");
  const initial = await inbox();
  assert.equal(initial.length, 3);
  assert(initial.every((row) => row.root_id === root && row.root_label === "Activity Center test checklist"));
  assert(initial.every((row) => row.actor?.person_id === author.id));
  const last = initial.find((row) => row.entry_id === nested);
  const earlier = initial.find((row) => row.entry_id === first);
  assert.deepEqual(await cues(), [{ root_id: root, notification_id: last.id, entry_id: nested }]);
  assert.deepEqual(await rpc(outsider, "activity_page_125"), []);
  assert.deepEqual(await rpc(outsider, "activity_reply_cues_125"), []);
  assert(!(await rpc(reader, "activity_page_125", { p_before_id: last.id })).some((row) => row.id === last.id));
  assert.deepEqual(await rpc(outsider, "activity_page_125", { p_before_id: last.id }), []);

  onStage("persistent read, per-user reversible controls and idempotence");
  const change = (action, ids, until) => ({
    p_action: action, p_notification_ids: ids, p_mutation_id: randomUUID(),
    ...(until ? { p_snoozed_until: until } : {})
  });
  const read = change("read", [last.id]);
  await rpc(outsider, "set_activity_state_125", read, 404);
  assert.equal((await inbox()).find((row) => row.id === last.id).read_at, null);
  assert.equal(await rpc(reader, "set_activity_state_125", read), true);
  const readAt = (await inbox()).find((row) => row.id === last.id).read_at;
  assert(readAt);
  assert.equal(await rpc(reader, "set_activity_state_125", read), true);
  assert.equal((await inbox()).find((row) => row.id === last.id).read_at, readAt);
  assert.deepEqual(await cues(), [{ root_id: root, notification_id: earlier.id, entry_id: first }]);
  await rpc(reader, "set_activity_state_125", change("read", [earlier.id, randomUUID()]), 404);
  assert.equal((await inbox()).find((row) => row.id === earlier.id).read_at, null);

  const until = new Date(Date.now() + 86_400_000).toISOString();
  await rpc(reader, "set_activity_state_125", change("snooze", [earlier.id], until));
  assert.equal(new Date((await inbox()).find((row) => row.id === earlier.id).snoozed_until).toISOString(), until);
  assert.deepEqual(await cues(), []);
  await rpc(reader, "set_activity_state_125", change("unsnooze", [earlier.id]));
  assert.equal((await cues())[0].entry_id, first);
  await rpc(reader, "set_activity_state_125", change("dismiss", [earlier.id]));
  assert((await inbox()).find((row) => row.id === earlier.id).dismissed_at);
  assert.deepEqual(await cues(), []);
  await rpc(reader, "set_activity_state_125", change("restore", [earlier.id]));
  assert.equal((await inbox()).find((row) => row.id === earlier.id).dismissed_at, null);
  assert.equal((await cues())[0].entry_id, first);
  assert.deepEqual(await request(`/rest/v1/multiplayer_entries_102?id=eq.${first}&select=id`, { jwt: author.jwt }), [{ id: first }]);

  onStage("hidden feed cue, tombstone and revoked page");
  await rpc(reader, "set_hidden", { p_context_id: context, p_hidden: true, p_mutation_id: randomUUID() });
  assert.deepEqual(await cues(), []);
  assert.equal((await inbox()).length, 3);
  await rpc(reader, "set_hidden", { p_context_id: context, p_hidden: false, p_mutation_id: randomUUID() });
  assert.equal((await cues())[0].entry_id, first);
  await rpc(author, "delete_entry", { p_entry_id: first, p_expected_revision: 0, p_mutation_id: randomUUID() });
  assert.deepEqual(await cues(), []);
  const tombstone = (await inbox()).find((row) => row.id === earlier.id);
  assert.equal(tombstone.entry_id, null);
  assert.equal(tombstone.actor, null);
  await rpc(author, "revoke_member", { p_context_id: context, p_user_id: reader.id, p_mutation_id: randomUUID() });
  assert.deepEqual(await inbox(), []);
  assert.deepEqual(await cues(), []);
  await rpc(reader, "set_activity_state_125", change("restore", [earlier.id]), 404);
  console.log(`Activity Center page, exact cues, reversible state, atomic receipt and revocation passed${fileInCollection ? " for an entry filed in a shared collection" : ""}.`);
}
