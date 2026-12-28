import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runClient100Contract({ request, author, recipient, outsider, observeChecklist, verifyAvatar, otherSharedRoot, onStage = () => {} }) {
  // Build 102 adds versioned avatar fields to the existing JSON contract.
  const byline = ({ name, avatar_path }) => ({ name, avatar_path });
  const legacyIdentity = ({ author, sharer }) => ({ author: byline(author), sharer: sharer && byline(sharer) });
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/multiplayer_${name}`, { jwt: user?.jwt, method: "POST", body, status });
  const persisted = (user, id) => request(
    `/rest/v1/entries?id=eq.${id}&select=id,content,revision,deleted_at`, { jwt: user.jwt }
  );
  async function setProfile(user, name, avatar) {
    const path = `/rest/v1/profiles?id=eq.${user.id}`;
    const existing = await request(path, { jwt: user.jwt });
    const updated = existing.length
      ? await request(path, { jwt: user.jwt, method: "PATCH", body: { display_name: name, avatar_url: avatar } })
      : await request("/rest/v1/profiles", {
        jwt: user.jwt, method: "POST",
        body: { id: user.id, email: user.email, display_name: name, avatar_url: avatar }
      });
    assert.equal(updated[0]?.display_name, name);
  }
  onStage("client 100 private identity and link lifecycle");
  const avatar = `${author.id}/avatar-${randomUUID()}.jpg`;
  await setProfile(author, "Avery", avatar);
  await setProfile(recipient, "Blake", null);
  const root = await createEntry(request, author,
    "Weekend checklist\n- [ ] Water\n  - [X] Map\n- [ ] Snacks\nFooter **bold** : 🧭");
  const privateEntry = await createEntry(request, author, "- [ ] Private packing list");
  const entry = { p_entry_id: root };
  assert.deepEqual(legacyIdentity(await rpc(author, "entry_identity", { p_entry_id: privateEntry })),
    { author: { name: "Avery", avatar_path: avatar }, sharer: null });
  assert.equal(await rpc(recipient, "entry_identity", { p_entry_id: privateEntry }), null);
  assert.equal(await rpc(author, "checklist_state", { p_entry_id: privateEntry }), null);
  assert.equal(await rpc(outsider, "can_read_avatar", { p_path: avatar }), false);
  assert.equal(await rpc(author, "has_entry_link", entry), false);
  const token = await rpc(author, "copy_entry_link", entry);
  assert.equal(await rpc(author, "has_entry_link", entry), true);
  assert.equal(await rpc(recipient, "has_entry_link", entry), false);
  assert.deepEqual(await rpc(recipient, "open_entry_link", { p_token: token }), { state: "locked" });
  await rpc(author, "revoke_entry_link", entry);
  assert.equal(await rpc(author, "has_entry_link", entry), false);
  assert.deepEqual(await rpc(recipient, "open_entry_link", { p_token: token }), { state: "unavailable" });

  onStage("client 100 shared identity and Activity Center");
  const grant = await rpc(author, "share_with_email", {
    ...entry, p_email: recipient.email, p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  });
  const identity = { name: "Avery", avatar_path: avatar };
  assert.deepEqual(legacyIdentity(await rpc(recipient, "entry_identity", entry)), { author: identity, sharer: identity });
  assert.equal(await rpc(outsider, "entry_identity", entry), null);
  assert.equal(await rpc(recipient, "can_read_avatar", { p_path: avatar }), true);
  assert.equal(await rpc(recipient, "can_read_avatar", { p_path: `${author.id}/other.jpg` }), false);
  assert.equal(await rpc(outsider, "can_read_avatar", { p_path: avatar }), false);
  assert(await rpc(recipient, "activity_with_identity").then(rows =>
    rows.some(row => row.entry_id === root && row.actor?.avatar_path === avatar && row.actor?.name === "Avery")));
  onStage("client 100 authenticated avatar transfer");
  await verifyAvatar?.({ author, recipient, avatar });

  onStage("client 100 collaborative checklist reads and authorization");
  const state = () => rpc(recipient, "checklist_state", entry);
  const [water, map, snacks] = (await state()).items;
  assert.deepEqual([water, map, snacks].map(row => row.checked), [false, true, false]);
  assert.equal(await rpc(outsider, "checklist_state", entry), null);

  const change = (item, checked) => ({
    ...entry, p_item_id: item.id, p_expected_revision: item.revision, p_checked: checked, p_mutation_id: randomUUID()
  });
  const ownerToggle = change(water, true);
  const inviteeToggle = change(snacks, true);
  await rpc(outsider, "set_checklist_item", ownerToggle, 403);
  await rpc(recipient, "set_checklist_item", { ...ownerToggle, p_entry_id: privateEntry }, 403);
  const signals = await observeChecklist?.({ author, recipient, outsider, subjectID: root });
  const [ownerRevision, inviteeRevision] = await Promise.all([
    rpc(author, "set_checklist_item", ownerToggle),
    rpc(recipient, "set_checklist_item", inviteeToggle)
  ]);
  await signals?.();
  assert.notEqual(ownerRevision, inviteeRevision);
  assert.equal(await rpc(recipient, "set_checklist_item", inviteeToggle), inviteeRevision);
  assert.equal((await rpc(recipient, "set_checklist_item", { ...inviteeToggle, p_checked: false }, 409)).code, "23505");

  const checked = await state();
  assert.deepEqual(checked.items.map(item => item.id), [water.id, map.id, snacks.id]);
  assert.deepEqual(checked.items.map(item => item.checked), [true, true, true]);
  assert.equal((await persisted(author, root))[0].content,
    "Weekend checklist\n- [x] Water\n  - [X] Map\n- [x] Snacks\nFooter **bold** : 🧭");
  assert.equal((await rpc(author, "set_checklist_item", change(water, false), 409)).code, "PT409");

  const sameItem = checked.items[0];
  const results = await Promise.allSettled([
    rpc(author, "set_checklist_item", change(sameItem, false)),
    rpc(recipient, "set_checklist_item", change(sameItem, false))
  ]);
  assert.equal(results.filter(result => result.status === "fulfilled").length, 1);
  assert.match(String(results.find(result => result.status === "rejected")?.reason), /409/);
  assert.equal((await state()).items[0].revision, 2);

  const beforeEdit = await state();
  await rpc(author, "update_entry", {
    ...entry, p_expected_revision: beforeEdit.entry_revision, p_mutation_id: randomUUID(),
    p_content: "Weekend checklist\n- [x] Snacks\n- [ ] Water\n- [ ] Duplicate\n- [ ] Duplicate"
  });
  const reordered = await state();
  assert.deepEqual(reordered.items.slice(0, 2).map(item => item.id), [snacks.id, water.id]);
  assert.equal((await rpc(recipient, "set_checklist_item", change(map, false), 409)).code, "PT409");
  await rpc(author, "update_entry", {
    ...entry, p_expected_revision: reordered.entry_revision, p_mutation_id: randomUUID(),
    p_content: "Weekend checklist\n- [x] Snacks\n- [ ] Water\n- [ ] Duplicate"
  });
  assert.equal((await rpc(recipient, "set_checklist_item", change(reordered.items[2], true), 409)).code, "PT409");
  await rpc(author, "delete_entry", {
    ...entry, p_expected_revision: reordered.entry_revision, p_mutation_id: randomUUID()
  }, 409);

  const comment = randomUUID();
  const nested = randomUUID();
  for (const [writer, id, parent, content] of [
    [recipient, comment, root, "Blake’s comment\n- [ ] Bring coffee"],
    [author, nested, comment, "Avery’s nested reply\n- [ ] Bring mugs"]
  ]) {
    await rpc(writer, "append_reply", {
      p_context_id: grant.context_id, p_entry_id: id, p_parent_id: parent, p_mutation_id: id, p_content: content
    });
  }
  assert.deepEqual(legacyIdentity(await rpc(author, "entry_identity", { p_entry_id: comment })),
    { author: { name: "Blake", avatar_path: null }, sharer: null });
  assert.deepEqual(legacyIdentity(await rpc(recipient, "entry_identity", { p_entry_id: nested })),
    { author: identity, sharer: null });
  const [mugs] = (await rpc(recipient, "checklist_state", { p_entry_id: nested })).items;
  await rpc(recipient, "set_checklist_item", { ...change(mugs, true), p_entry_id: nested });
  assert.match((await persisted(author, nested))[0].content, /- \[x\] Bring mugs/);
  await rpc(author, "revoke_member", { p_context_id: grant.context_id, p_user_id: recipient.id, p_mutation_id: randomUUID() });
  assert.equal(await rpc(recipient, "checklist_state", entry), null);
  if (otherSharedRoot) {
    const stillVisible = await rpc(recipient, "entry_identity", { p_entry_id: otherSharedRoot });
    assert.deepEqual(byline(stillVisible.author), identity);
  }
  assert.equal(await rpc(recipient, "can_read_avatar", { p_path: avatar }), Boolean(otherSharedRoot));
  assert.equal(await rpc(recipient, "entry_identity", entry), null);
  await rpc(recipient, "set_checklist_item", inviteeToggle, 403);
  console.log("Client 100 contract passed: checklist concurrency, retry and conflicts, entry and activity identity, avatar scope, link lifecycle and revocation.");
  return { root, comment, nested, avatar };
}

async function seedVisual(author, recipient) {
  async function rpc(user, name, body) {
    return call(`/rest/v1/rpc/multiplayer_${name}`, { jwt: user.jwt, method: "POST", body });
  }
  for (const [user, name] of [[author, "Avery"], [recipient, "Blake"]]) {
    await call("/rest/v1/profiles", {
      jwt: user.jwt, method: "POST", body: { id: user.id, email: user.email, display_name: name }
    });
  }
  const privateEntry = await createEntry(call, author, "Private preparation notes for Build 100");
  const root = await createEntry(call, author,
    `Weekend checklist\n- [ ] Water\n  - [x] Map\n- [ ] Snacks\n\nhttps://kebab.example/entry/${privateEntry}`);
  const { context_id: context } = await rpc(author, "share_with_email", {
    p_entry_id: root, p_email: recipient.email, p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  });
  const comment = randomUUID();
  const nested = randomUUID();
  for (const [writer, id, parent, content] of [
    [recipient, comment, root, "Blake’s comment"],
    [author, nested, comment, "Avery’s nested reply"]
  ]) {
    await rpc(writer, "append_reply", {
      p_context_id: context, p_entry_id: id, p_parent_id: parent, p_content: content, p_mutation_id: id
    });
  }
  await createEntry(call, author, "Build 100 personal post");
  console.log(JSON.stringify({ author: author.email, recipient: recipient.email, root }));
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const visual = process.argv.includes("--seed-visual");
  const prefix = randomUUID().slice(0, 8);
  const emails = ["avery", "blake", "casey"];
  const [author, recipient, outsider] = await Promise.all(
    (visual ? emails.slice(0, 2) : emails).map((name) =>
      login(`${name}-${visual ? "visual-100" : "100"}-${prefix}@kebab.example`))
  );
  if (visual) await seedVisual(author, recipient);
  else await runClient100Contract({ request: call, author, recipient, outsider });
}
