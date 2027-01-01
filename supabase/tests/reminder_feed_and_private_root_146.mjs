import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runReliability146({ request, signIn, onStage = () => {} }) {
  onStage("versioned reminder chronology and private root deletion");
  const suffix = randomUUID().slice(0, 10);
  const [owner, collaborator] = await Promise.all([
    signIn(`owner-146-${suffix}@kebab.example`),
    signIn(`collaborator-146-${suffix}@kebab.example`)
  ]);
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/${name}`, { jwt: user.jwt, method: "POST", body, status });
  const before = new Date(Date.now() - 86_400_000).toISOString();
  const due = new Date(Date.now() - 30_000).toISOString();
  const future = new Date(Date.now() + 86_400_000).toISOString();

  async function root(content) {
    const [entry] = await request("/rest/v1/entries", {
      jwt: owner.jwt, method: "POST", body: { user_id: owner.id, content, created_at: before }
    });
    return entry.id;
  }
  async function schedule(user, id, fireAt) {
    return rpc(user, "write_entry_reminder_127", {
      p_entry_id: id, p_changed_at: new Date().toISOString(),
      p_reminder: fireAt && { fire_at: fireAt, mode: "scheduled", created_at: before, note: "Private context" }
    });
  }
  const personal = await root("Due personal entry");
  const futureRoot = await root("Future personal entry");
  const touched = await createEntry(request, owner, "Most recently created entry");
  await schedule(owner, personal, due);
  await schedule(owner, futureRoot, future);
  let page = await rpc(owner, "multiplayer_feed_page_146", { p_limit: 50 });
  assert.equal(page[0].id, touched);
  assert.equal(page[1].id, personal);
  assert.equal(new Date(page[1].reminder_resurfaced_at).getTime(), Date.parse(due));
  assert.equal(page.filter(row => row.id === personal).length, 1);
  assert.equal(page.find(row => row.id === futureRoot).reminder_resurfaced_at, null);
  assert.equal(Object.hasOwn(page[1], "note"), false);
  const older = await rpc(owner, "multiplayer_feed_page_146", {
    p_limit: 50, p_before_order_at: page[1].feed_order_at, p_before_id: personal
  });
  assert(!older.some(row => row.id === personal || row.id === touched));
  assert((await rpc(collaborator, "viewer_reminder_feed_order_146")).every(row => row.entry_id !== personal));
  await schedule(owner, personal, null);
  page = await rpc(owner, "multiplayer_feed_page_146");
  assert.equal(new Date(page.find(row => row.id === personal).reminder_resurfaced_at).getTime(), Date.parse(due));

  const shared = await root("Collaborative root");
  await rpc(owner, "multiplayer_share_with_email", {
    p_entry_id: shared, p_email: collaborator.email, p_mutation_id: randomUUID(),
    p_opaque_token: randomBytes(32).toString("base64url")
  });
  await schedule(collaborator, shared, due);
  assert.equal((await rpc(collaborator, "multiplayer_feed_page_146")).find(row => row.id === shared).reminder_resurfaced_at !== null, true);
  assert.equal((await rpc(owner, "multiplayer_feed_page_146")).find(row => row.id === shared).reminder_resurfaced_at, null);

  const leaf = await root("Private leaf");
  const deletion = { p_entry_id: leaf, p_mutation_id: randomUUID() };
  await rpc(collaborator, "delete_private_root_146", deletion, 403);
  assert.equal(await rpc(owner, "delete_private_root_146", deletion), "removed");
  assert.equal(await rpc(owner, "delete_private_root_146", deletion), "removed");
  const leafRead = await request(`/rest/v1/entries?id=eq.${leaf}`, { jwt: owner.jwt });
  assert.deepEqual(leafRead, []);

  const threaded = await root("Private content to redact");
  const reply = await createEntry(request, owner, "Keep this reply", threaded);
  assert.equal(await rpc(owner, "delete_private_root_146", {
    p_entry_id: threaded, p_mutation_id: randomUUID()
  }), "tombstone");
  const [tombstone] = await request(`/rest/v1/entries?id=eq.${threaded}`, { jwt: owner.jwt });
  assert(tombstone.deleted_at);
  assert.equal(tombstone.content, "");
  assert.equal(tombstone.attachments, null);
  assert.equal((await request(`/rest/v1/entries?id=eq.${reply}`, { jwt: owner.jwt }))[0].content, "Keep this reply");
  assert.deepEqual(await request(`/rest/v1/entries?id=eq.${threaded}`, { jwt: collaborator.jwt }), []);
  await request(`/rest/v1/entries?id=eq.${threaded}`, {
    jwt: owner.jwt, method: "PATCH", body: { content: "Stale author write" }, status: 403
  });
  await request("/rest/v1/entries", {
    jwt: owner.jwt, method: "POST",
    body: { user_id: owner.id, parent_id: threaded, root_id: threaded, depth: 1, content: "Late comment" }, status: 403
  });
  await rpc(owner, "delete_private_root_146", { p_entry_id: shared, p_mutation_id: randomUUID() }, 403);
  const sharedRow = (await rpc(owner, "multiplayer_feed_page_146")).find(row => row.id === shared);
  await rpc(owner, "multiplayer_delete_entry", {
    p_entry_id: shared, p_expected_revision: sharedRow.revision, p_mutation_id: randomUUID()
  });
  const sharedTombstone = (await rpc(collaborator, "multiplayer_feed_page_146")).find(row => row.id === shared);
  assert(sharedTombstone.deleted_at);
  assert.equal(sharedTombstone.reminder_resurfaced_at, null);
  onStage("private and shared reminder ordering, cursor, cancellation, actor isolation, durable deletion and tombstone authorization passed");
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  await runReliability146({ request: call, signIn: login, onStage: value => console.log(value) });
}
