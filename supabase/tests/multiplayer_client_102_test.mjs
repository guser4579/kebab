import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runClient102({ request, author, recipient, outsider, observeChecklist, verifyAvatar }) {
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/multiplayer_${name}`, { jwt: user?.jwt, method: "POST", body, status });
  const one = (user, id) => request(
    `/rest/v1/multiplayer_entries_102?id=eq.${id}&select=id,content,identity,revision,viewer_resurface_count`,
    { jwt: user.jwt }
  );
  async function profile(user, avatar_url) {
    const path = `/rest/v1/profiles?id=eq.${user.id}`;
    const body = { id: user.id, avatar_url, display_name: "Avery with a long author name" };
    const current = await request(path, { jwt: user.jwt });
    return current.length
      ? (await request(path, { jwt: user.jwt, method: "PATCH", body }))[0]
      : (await request("/rest/v1/profiles", { jwt: user.jwt, method: "POST", body }))[0];
  }
  const authorAvatar = `${author.id}/avatar-${randomUUID()}.jpg`;
  const legacyURL = `https://bjhyaqjimicxtgulvnrl.supabase.co/storage/v1/object/public/entry-images/${authorAvatar}`;
  const initialProfile = await profile(author, legacyURL);
  assert.equal(initialProfile.avatar_url, legacyURL);
  await verifyAvatar?.({ phase: "upload", author, recipient, avatar: authorAvatar, outsider });

  const root = await createEntry(request, author, "Packing list\n- [ ] Water\n\t- [X] Map");
  const privateRoot = await createEntry(request, author, "Private resurface check");
  const entry = { p_entry_id: root };
  const { context_id } = await rpc(author, "share_with_email", {
    ...entry, p_email: recipient.email, p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  });
  const comment = randomUUID();
  await rpc(author, "append_reply", {
    p_context_id: context_id, p_entry_id: comment, p_parent_id: root,
    p_mutation_id: comment, p_content: "A comment that stays counted"
  });
  const shared = (await one(recipient, root))[0];
  assert.equal(shared.identity.author.avatar_path, authorAvatar);
  assert.equal(shared.identity.author.person_id, author.id);
  assert.equal(shared.identity.author.avatar_revision, initialProfile.avatar_revision);
  assert.equal((await one(recipient, comment))[0].identity.author.avatar_path, authorAvatar);
  assert.equal((await rpc(outsider, "entry_identity", entry)), null);
  assert.equal(await rpc(recipient, "can_read_avatar", { p_path: authorAvatar }), true);
  assert.equal(await rpc(outsider, "can_read_avatar", { p_path: authorAvatar }), false);
  const act = await rpc(recipient, "activity_with_identity");
  assert(act.some(row => row.actor?.avatar_path === authorAvatar));
  await verifyAvatar?.({ phase: "verify", author, recipient, avatar: authorAvatar, outsider });

  const firstState = await rpc(recipient, "checklist_state", entry);
  const args = (item, checked) => ({
    ...entry, p_item_id: item.id, p_checked: checked,
    p_expected_revision: item.revision, p_mutation_id: randomUUID()
  });
  const water = args(firstState.items[0], true);
  const map = args(firstState.items[1], false);
  await rpc(outsider, "set_checklist_item_102", water, 403);
  await rpc(recipient, "set_checklist_item_102", { ...water, p_entry_id: privateRoot }, 403);
  const afterRealtime = await observeChecklist?.({ recipient, outsider, subjectID: root, checklistOnly: true });
  const [a, b] = await Promise.all([
    rpc(author, "set_checklist_item_102", water), rpc(recipient, "set_checklist_item_102", map)
  ]);
  await afterRealtime?.();
  assert.equal(a.shape_key, firstState.shape_key);
  assert.equal(a.shape_key, b.shape_key);
  assert.notEqual(a.entry_revision, b.entry_revision);
  const newest = a.entry_revision > b.entry_revision ? a : b;
  assert.deepEqual(newest.items.map(item => item.checked), [true, false]);
  assert.deepEqual(await rpc(author, "set_checklist_item_102", water), newest);
  await rpc(recipient, "set_checklist_item_102", args(firstState.items[0], false), 409);
  const updatedFeed = await rpc(recipient, "feed_page_102");
  assert.equal(updatedFeed.find(row => row.id === root).comment_count, 1);
  assert.deepEqual(await rpc(recipient, "checklist_state", entry), newest);
  const structuralEdit = await rpc(author, "update_entry", {
    ...entry, p_content: "Packing list\n- [ ] Snacks\n- [x] Water",
    p_expected_revision: newest.entry_revision, p_mutation_id: randomUUID()
  });
  const reshaped = await rpc(recipient, "checklist_state", entry);
  assert.notEqual(reshaped.shape_key, firstState.shape_key);
  assert(reshaped.entry_revision >= structuralEdit);

  // The existing author move persists. Neither viewer counts anyone else's
  // resurface, and replay doesn't add another increment.
  const ownerMove = { ...entry, p_mutation_id: randomUUID() };
  assert.equal(await rpc(author, "resurface_102", ownerMove), 1);
  assert.equal(await rpc(author, "resurface_102", ownerMove), 1);
  assert.equal((await one(recipient, root))[0].viewer_resurface_count, 0);
  const personal = { ...entry, p_mutation_id: randomUUID() };
  assert.equal(await rpc(recipient, "resurface_102", personal), 1);
  assert.equal(await rpc(recipient, "resurface_102", personal), 1);
  assert.equal(await rpc(recipient, "resurface_102", { ...entry, p_mutation_id: randomUUID() }), 2);
  assert.equal((await rpc(author, "feed_page_102")).find(row => row.id === root).viewer_resurface_count, 1);
  assert.equal((await rpc(recipient, "feed_page_102")).find(row => row.id === root).viewer_resurface_count, 2);
  await rpc(outsider, "resurface_102", { ...entry, p_mutation_id: randomUUID() }, 403);

  const privateMove = { p_entry_id: privateRoot, p_mutation_id: randomUUID() };
  assert.equal(await rpc(author, "resurface_102", privateMove), 1);
  assert.equal(await rpc(author, "resurface_102", privateMove), 1);
  await rpc(recipient, "resurface_102", privateMove, 403);

  const newerPath = `${author.id}/avatar-${randomUUID()}.jpg`;
  const newProfile = await profile(author, newerPath);
  const newer = (await one(recipient, root))[0].identity.author;
  assert.equal(newer.avatar_path, newerPath);
  assert.equal(newer.avatar_revision, newProfile.avatar_revision);
  assert(newer.avatar_revision > shared.identity.author.avatar_revision);
  assert.equal(await rpc(recipient, "can_read_avatar", { p_path: authorAvatar }), false);
  const removed = await profile(author, null);
  const after = (await one(recipient, root))[0].identity.author;
  assert.equal(after.avatar_path, null);
  assert.equal(after.avatar_revision, removed.avatar_revision);
  assert(after.avatar_revision > newer.avatar_revision);
  console.log("Client 102 passed targeted checklist receipts, concurrent toggles, per-viewer resurfacing, legacy avatar normalization and explicit avatar removal.");
}

if (process.argv[1] && import.meta.url === new URL(process.argv[1], "file:").href) {
  const suffix = randomUUID().slice(0, 8);
  const [author, recipient, outsider] = await Promise.all(
    ["avery", "blake", "casey"].map(name => login(`${name}-102-${suffix}@kebab.example`))
  );
  await runClient102({ request: call, author, recipient, outsider });
}
