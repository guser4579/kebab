import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runSharedFeedActivity130({ request, signIn, observeSignal, verifyNotificationDelivery = false, onStage = () => {} }) {
  const suffix = randomUUID();
  const [owner, member, third, outsider] = await Promise.all(
    ["owner", "member", "third", "outsider"].map(role => signIn(`${role}-130-${suffix}@kebab.example`))
  );
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/${name}`, { jwt: user?.jwt, method: "POST", body, status });
  const feed = user => rpc(user, "multiplayer_feed_page_130");
  const receipts = user => rpc(user, "multiplayer_activity_reply_receipts_130");
  const inbox = user => rpc(user, "multiplayer_activity_page_127");
  const bell = user => rpc(user, "multiplayer_activity_has_unread_127");
  const older = await createEntry(request, owner, "Personal before the share");
  const shared = await createEntry(request, owner, "Canonical shared root");
  const target = { p_entry_id: shared };
  const share = user => rpc(owner, "multiplayer_share_with_email", {
    ...target, p_email: user.email, p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  });
  const { context_id } = await share(member);
  if (verifyNotificationDelivery) {
    const token = randomBytes(32).toString("base64url");
    await rpc(owner, "multiplayer_create_invitation_114", {
      ...target, p_opaque_token: token, p_mutation_id: randomUUID()
    });
    const accept = { p_opaque_token: token, p_mutation_id: randomUUID() };
    const join = await rpc(third, "multiplayer_accept_invitation_114", accept);
    assert.equal(join.entry_id, shared);
    assert.deepEqual(await rpc(third, "multiplayer_accept_invitation_114", accept), join);
  } else {
    await share(third);
  }
  const newer = await createEntry(request, owner, "Personal after the share");
  const roster = user => rpc(user, "multiplayer_entry_people_130", target);
  const filterIDs = page => page.map(r => r.id).filter(id => [newer, shared, older].includes(id));
  const args = (parent, content) => ({
    p_context_id: context_id, p_parent_id: parent, p_entry_id: randomUUID(), p_mutation_id: randomUUID(), p_content: content
  });
  const write = (user, reply) => rpc(user, "multiplayer_append_reply", reply);
  const exactReplies = (user, ids) => request(
    `/rest/v1/multiplayer_entries_102?select=id,parent_id,root_id,content&id=in.(${ids.join(",")})`,
    { jwt: user.jwt }
  );
  const unread = async user => (await receipts(user)).filter(r => r.root_id === shared);
  const touch = (user, ids) => rpc(user, "multiplayer_set_activity_state_127", {
    p_notification_ids: ids, p_action: "read", p_mutation_id: randomUUID()
  });

  // This contract isolates the unread reply-family assertions below.
  const joins = async user => (await inbox(user)).filter(row =>
    row.root_id === shared && ["member_joined", "invite_accepted"].includes(row.kind));
  const initialJoins = await joins(owner);
  if (verifyNotificationDelivery) {
    onStage("canonical membership transitions, participant receipts, and exact target isolation");
    assert.equal(initialJoins.length, 2);
    assert(initialJoins.every(row => row.kind === "member_joined" && row.entry_id === shared));
    assert.deepEqual(new Set(initialJoins.map(row => row.actor.person_id)), new Set([member.id, third.id]));
    const memberJoins = await joins(member);
    assert.equal(memberJoins.length, 1);
    assert.equal(memberJoins[0].actor.person_id, third.id);
    assert.deepEqual(await joins(third), []);
    assert.deepEqual(await joins(outsider), []);
    const resolve = user => rpc(user, "notification_resolve_receipt_135", { p_receipt: initialJoins[0].id });
    assert.equal((await resolve(owner))[0].entry_id, shared);
    assert.deepEqual(await resolve(member), []);
    assert.deepEqual(await resolve(outsider), []);
    const unreadSubjects = await rpc(owner, "notification_unread_subjects_135");
    assert.deepEqual(new Set(unreadSubjects.map(row => row.notification_id)), new Set(initialJoins.map(row => row.id)));
    console.log("Direct and invite joins verified with isolated recipient receipts and no replay or self receipt.");
  }
  if (initialJoins.length) await touch(owner, initialJoins.map(row => row.id));

  onStage("roster authorization, initial creation order, exact keyset");
  assert.deepEqual(await roster(outsider), null);
  const people = await roster(member);
  assert.equal(people[0].person_id, owner.id);
  assert.deepEqual(new Set(people.map(p => p.person_id)), new Set([owner.id, member.id, third.id]));
  assert.deepEqual(filterIDs(await feed(owner)), [newer, shared, older]);
  assert.deepEqual(await unread(owner), []);
  const fetchOlder = (user, row) => rpc(user, "multiplayer_feed_page_130", {
    p_limit: 50, p_before_order_at: row.feed_order_at, p_before_id: row.id
  });
  const preActivity = (await feed(owner)).find(row => row.id === newer);
  assert(filterIDs(await fetchOlder(owner, preActivity)).includes(shared));

  onStage("canonical movement, immutable replay, no duplicates, precise receipts and read stability");
  const first = args(shared, "A meaningful collaborator reply");
  const seeReply = await observeSignal?.({ recipient: owner, outsider, subjectID: first.p_entry_id });
  await write(member, first);
  await seeReply?.();
  await write(member, first);
  const firstMove = (await feed(owner)).find(row => row.id === shared);
  const firstReceipt = (await unread(owner))[0];
  assert.equal(firstReceipt.entry_id, first.p_entry_id);
  assert.deepEqual(await unread(member), []);
  assert.deepEqual(filterIDs(await feed(owner)), [shared, newer, older]);
  assert(!filterIDs(await fetchOlder(owner, preActivity)).includes(shared));
  const nested = args(first.p_entry_id, "A meaningful nested reply");
  await write(third, nested);
  const laterPage = await feed(owner);
  const moved = laterPage.find(row => row.id === shared);
  assert.deepEqual(filterIDs(laterPage), [shared, newer, older]);
  assert.equal(moved.created_at, firstMove.created_at);
  assert(moved.feed_order_at > firstMove.feed_order_at);
  assert.equal((await unread(owner)).length, 2);
  assert.deepEqual(new Set((await inbox(owner)).filter(row => row.kind === "reply_added").map(row => row.id)),
    new Set((await unread(owner)).map(row => row.notification_id)));
  assert.equal(await bell(owner), true);
  onStage("authorized exact reply previews and three independent receipts");
  const targets = [first.p_entry_id, nested.p_entry_id];
  const ownerReplies = new Map((await exactReplies(owner, targets)).map(row => [row.id, row]));
  assert.equal(ownerReplies.get(first.p_entry_id).content, first.p_content);
  assert.equal(ownerReplies.get(nested.p_entry_id).content, nested.p_content);
  assert.equal(ownerReplies.get(nested.p_entry_id).parent_id, first.p_entry_id);
  assert.equal(ownerReplies.get(nested.p_entry_id).root_id, shared);
  assert.deepEqual(await exactReplies(outsider, targets), []);
  const memberNested = (await unread(member)).find(row => row.entry_id === nested.p_entry_id);
  assert(memberNested);
  const resolveNested = user => rpc(user, "notification_resolve_receipt_135", { p_receipt: memberNested.notification_id });
  if (verifyNotificationDelivery) {
    assert.equal((await resolveNested(member))[0].entry_id, nested.p_entry_id);
    assert.deepEqual(await resolveNested(outsider), []);
  }
  assert(!(await unread(third)).some(row => row.entry_id === nested.p_entry_id));
  const seeRead = await observeSignal?.({ recipient: owner, outsider, marker: "reply_receipt_only" });
  const thirdFirst = (await unread(third)).find(row => row.entry_id === first.p_entry_id);
  assert(thirdFirst && thirdFirst.notification_id !== firstReceipt.notification_id);
  await touch(owner, [firstReceipt.notification_id]);
  await seeRead?.();
  assert((await unread(third)).some(row => row.notification_id === thirdFirst.notification_id));
  await touch(third, [thirdFirst.notification_id]);
  assert(!(await unread(third)).some(row => row.notification_id === thirdFirst.notification_id));
  await touch(owner, [firstReceipt.notification_id]);
  assert.equal((await inbox(owner)).find(row => row.id === firstReceipt.notification_id).entry_id, first.p_entry_id);
  assert((await inbox(owner)).find(row => row.id === firstReceipt.notification_id).read_at);
  const [remaining] = await unread(owner);
  assert.equal(remaining.entry_id, nested.p_entry_id);
  await touch(owner, [remaining.notification_id]);
  assert.equal(await bell(owner), false);
  assert.deepEqual(await unread(owner), []);
  assert((await unread(member)).some(row => row.notification_id === memberNested.notification_id));
  assert.equal((await feed(owner)).find(row => row.id === shared).feed_order_at, moved.feed_order_at);

  onStage("reaction independence and explicit viewer resurface");
  const newest = await createEntry(request, owner, "Chronological checkpoint");
  await rpc(owner, "set_entry_reaction_127", {
    ...target, p_emoji: "💡", p_active: true, p_mutation_id: randomUUID()
  });
  assert.equal((await feed(owner))[0].id, newest);
  assert.equal((await feed(owner)).find(row => row.id === shared).feed_order_at, moved.feed_order_at);
  await rpc(owner, "multiplayer_resurface_102", { ...target, p_mutation_id: randomUUID() });
  assert.equal((await feed(owner))[0].id, shared);
  assert.equal((await feed(owner)).filter(row => row.id === shared).length, 1);
  assert.deepEqual(await unread(owner), []);
  assert.equal(await bell(owner), false);
  const ownReply = args(shared, "My own meaningful reply");
  await write(owner, ownReply);
  assert.deepEqual(await unread(owner), []);
  assert((await unread(member)).some(row => row.entry_id === ownReply.p_entry_id));

  onStage("hide, deletion, revocation and outsider isolation");
  await rpc(owner, "multiplayer_set_hidden", { p_context_id: context_id, p_hidden: true, p_mutation_id: randomUUID() });
  assert.deepEqual(await roster(owner), null);
  assert.deepEqual(await unread(owner), []);
  assert(!(await feed(owner)).some(row => row.id === shared));
  assert(!(await inbox(owner)).some(row => row.kind === "reply_added" && row.root_id === shared));
  await rpc(owner, "multiplayer_set_hidden", { p_context_id: context_id, p_hidden: false, p_mutation_id: randomUUID() });
  const seeRoster = await observeSignal?.({ recipient: third, outsider, subjectID: shared, marker: "roster_only" });
  await rpc(owner, "multiplayer_revoke_member", {
    p_context_id: context_id, p_user_id: member.id, p_mutation_id: randomUUID()
  });
  await seeRoster?.();
  assert.deepEqual(await roster(member), null);
  if (verifyNotificationDelivery) assert.deepEqual(await resolveNested(member), []);
  assert.deepEqual(await exactReplies(member, [nested.p_entry_id]), []);
  assert.deepEqual(await unread(member), []);
  assert(!(await feed(member)).some(row => row.id === shared));
  assert(!(await inbox(member)).some(row => row.root_id === shared));
  assert(!(await roster(owner)).some(person => person.person_id === member.id));
  assert.deepEqual(await feed(outsider), []);
  assert.deepEqual(await unread(outsider), []);
  await write(third, args(shared, "Activity after revocation"));
  assert.deepEqual(await unread(member), []);
  const revision = (await feed(owner)).find(row => row.id === shared).revision;
  await rpc(owner, "multiplayer_delete_entry", {
    ...target, p_expected_revision: revision, p_mutation_id: randomUUID()
  });
  assert.deepEqual(await roster(owner), null);
  assert.deepEqual(await unread(owner), []);
  assert(!(await inbox(owner)).some(row => row.kind === "reply_added" && row.root_id === shared));
  console.log("Build 130 chronological feed, receipt and roster contracts passed.");
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  await runSharedFeedActivity130({ request: call, signIn: login, onStage: console.log });
}
