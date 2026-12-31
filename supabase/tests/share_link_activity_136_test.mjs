import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runShareLinkActivity136({ request, signIn, observeSignal, onStage = () => {} }) {
  const fixture = randomUUID();
  const [owner, first, second, outsider] = await Promise.all(
    ["owner", "member", "third", "outsider"].map(role => signIn(`${role}-136-${fixture}@kebab.example`))
  );
  const rpc = (actor, name, body = {}) =>
    request(`/rest/v1/rpc/${name}`, { jwt: actor.jwt, method: "POST", body });
  const feed = actor => rpc(actor, "multiplayer_feed_page_130");
  const inbox = actor => rpc(actor, "multiplayer_activity_page_127");
  const root = await createEntry(request, owner, "An existing thought shared by invitation");
  const newer = await createEntry(request, owner, "A newer personal thought");
  const args = { p_entry_id: root };
  const readOwnRoot = async () => {
    const rows = await feed(owner);
    assert.equal(rows.filter(row => row.id === root).length, 1);
    return [rows, rows.find(row => row.id === root)];
  };
  const [, baseline] = await readOwnRoot();

  async function assertQuietLink() {
    const [rows, current] = await readOwnRoot();
    assert.equal(current.meaningful_activity_at, null);
    assert.equal(current.feed_order_at, baseline.feed_order_at);
    assert.deepEqual(rows.map(row => row.id), [newer, root]);
    for (const person of [owner, first, second, outsider]) assert.deepEqual(await inbox(person), []);
  }

  onStage("copy, copy again, revoke and regenerate an unopened access link");
  const copy = await rpc(owner, "multiplayer_copy_entry_link", args);
  await assertQuietLink();
  assert.equal(await rpc(owner, "multiplayer_copy_entry_link", args), copy);
  await assertQuietLink();
  await rpc(owner, "multiplayer_revoke_entry_link", args);
  assert.equal((await rpc(outsider, "multiplayer_open_entry_link", { p_token: copy })).state, "unavailable");
  await assertQuietLink();
  assert.notEqual(await rpc(owner, "multiplayer_copy_entry_link", args), copy);
  await assertQuietLink();

  const create = async () => {
    const token = randomBytes(32).toString("base64url");
    await rpc(owner, "multiplayer_create_invitation_114", {
      ...args, p_opaque_token: token, p_mutation_id: randomUUID()
    });
    return token;
  };

  onStage("reusable invitation creation and regeneration before any participant joins");
  await create();
  await assertQuietLink();
  const invite = await create();
  await assertQuietLink();
  assert.deepEqual(await feed(outsider), []);
  assert.deepEqual(await feed(first), []);

  onStage("first acceptance, replay, chronological movement and exact recipient");
  const seen = await observeSignal?.({ recipient: owner, outsider });
  const accept = { p_opaque_token: invite, p_mutation_id: randomUUID() };
  const accepted = await rpc(first, "multiplayer_accept_invitation_114", accept);
  assert.deepEqual(accepted, { state: "accepted", entry_id: root });
  await seen?.();
  assert.deepEqual(await rpc(first, "multiplayer_accept_invitation_114", accept), accepted);
  assert.deepEqual(await rpc(first, "multiplayer_accept_invitation_114", { ...accept, p_mutation_id: randomUUID() }), accepted);
  const [afterFirst, moved] = await readOwnRoot();
  assert.deepEqual(afterFirst.map(row => row.id), [root, newer]);
  assert(moved.meaningful_activity_at > baseline.feed_order_at);
  assert.equal(moved.feed_order_at, moved.meaningful_activity_at);
  const [ownerFirst] = await inbox(owner);
  assert.equal((await inbox(owner)).length, 1);
  assert.equal(ownerFirst.kind, "member_joined");
  assert.equal(ownerFirst.actor.person_id, first.id);
  assert.equal(ownerFirst.entry_id, root);
  assert.equal(ownerFirst.read_at, null);
  assert.deepEqual(await inbox(first), []);

  onStage("second acceptance, old participant receipt, outsider isolation and revocation");
  const seenAgain = await observeSignal?.({ recipient: first, outsider });
  await rpc(second, "multiplayer_accept_invitation_114", { ...accept, p_mutation_id: randomUUID() });
  await seenAgain?.();
  const [afterSecond, movedAgain] = await readOwnRoot();
  assert.deepEqual(afterSecond.map(row => row.id), [root, newer]);
  assert(movedAgain.meaningful_activity_at > moved.meaningful_activity_at);
  assert.equal(movedAgain.feed_order_at, movedAgain.meaningful_activity_at);
  const ownerJoins = await inbox(owner);
  assert.deepEqual(ownerJoins.map(row => row.actor.person_id), [second.id, first.id]);
  const [firstJoin] = await inbox(first);
  assert.equal((await inbox(first)).length, 1);
  assert.equal(firstJoin.kind, "member_joined");
  assert.equal(firstJoin.actor.person_id, second.id);
  assert.equal(firstJoin.read_at, null);
  assert.deepEqual(await inbox(second), []);
  assert.deepEqual(await inbox(outsider), []);
  assert.deepEqual(await feed(outsider), []);
  const roster = await rpc(second, "multiplayer_entry_people_130", args);
  assert.deepEqual(new Set(roster.map(person => person.person_id)), new Set([owner.id, first.id, second.id]));
  await rpc(owner, "multiplayer_set_activity_state_127", {
    p_notification_ids: [ownerJoins[0].id], p_action: "read", p_mutation_id: randomUUID()
  });
  assert.equal((await inbox(first))[0].read_at, null);
  await rpc(owner, "multiplayer_revoke_member", {
    p_context_id: afterSecond[0].share_context_id, p_user_id: first.id, p_mutation_id: randomUUID()
  });
  assert.deepEqual(await inbox(first), []);
  assert.deepEqual(await feed(first), []);
  assert.deepEqual(await inbox(second), []);
  console.log("Share links, meaningful joins, canonical feed chronology, and per-user authorization passed.");
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  await runShareLinkActivity136({ request: call, signIn: login, onStage: console.log });
}
