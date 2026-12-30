import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { once } from "node:events";
import { createServer } from "node:http";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { call, login, createEntry } from "./multiplayer_live_test.mjs";

export async function runReactionsActivity127({ request, signIn, observeShare, onStage = () => {} }) {
  const id = randomUUID();
  const [owner, reader, observer, outsider] = await Promise.all(
    ["owner", "reader", "observer", "outside"].map(who => signIn(`${who}-reactions-${id}@kebab.example`))
  );
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/${name}`, { jwt: user?.jwt, method: "POST", body, status });
  const inbox = (user) => rpc(user, "multiplayer_activity_page_127");
  const activity = async (user, kind) => (await inbox(user)).filter(row => row.kind === kind);
  const unread = (user) => rpc(user, "multiplayer_activity_has_unread_127");
  const reactions = (user, ...ids) => rpc(user, "entry_reactions_127", { p_entry_ids: ids });
  const change = (user, entry, emoji, active = true, mutation = randomUUID(), status) =>
    rpc(user, "set_entry_reaction_127", { p_entry_id: entry, p_emoji: emoji, p_active: active, p_mutation_id: mutation }, status);
  const state = (user, action, ids, status, extra = {}) => rpc(user, "multiplayer_set_activity_state_127", {
    p_action: action, p_notification_ids: ids, p_mutation_id: randomUUID(), ...extra
  }, status);
  const share = (author, entry, recipient) => rpc(author, "multiplayer_share_with_email", {
    p_entry_id: entry, p_email: recipient.email, p_opaque_token: randomBytes(32).toString("base64url"),
    p_mutation_id: randomUUID()
  });
  const personal = await createEntry(request, owner, "Personal reaction fixture");
  const root = await createEntry(request, owner, "Shared planning fixture");
  const { context_id: context } = await share(owner, root, reader);
  await share(owner, root, observer);
  const comment = randomUUID();
  const nested = randomUUID();
  await rpc(reader, "multiplayer_append_reply", {
    p_entry_id: comment, p_context_id: context, p_parent_id: root,
    p_content: "A comment that receives its own reactions", p_mutation_id: comment
  });
  await rpc(owner, "multiplayer_append_reply", {
    p_entry_id: nested, p_context_id: context, p_parent_id: comment,
    p_content: "A focused comment", p_mutation_id: nested
  });

  onStage("canonical emoji, exact targets, authorized counts and attribution");
  const mutation = randomUUID();
  assert.equal(await change(owner, personal, "❤️", true, mutation), true);
  assert.equal(await change(owner, personal, "❤️", true, mutation), true);
  assert.equal((await reactions(owner, personal))[0].count, 1);
  assert.deepEqual(await activity(owner, "reaction_added"), []);
  assert.deepEqual(await reactions(reader, personal), []);
  await change(outsider, root, "💡", true, randomUUID(), 404);
  await change(owner, personal, "❤️ text", true, randomUUID(), 400);
  assert.deepEqual(await rpc(outsider, "entry_reaction_people_127", { p_entry_id: root, p_emoji: "💡" }), []);
  const confirmSignal = await observeShare?.({ recipient: owner, outsider, subjectID: root, reactionOnly: true });
  await change(reader, root, "💡");
  await confirmSignal?.();
  await change(observer, root, "💡");
  await change(reader, root, "👩🏽‍💻");
  await change(owner, comment, "😂");
  await change(reader, nested, "🙌");
  let aggregates = await reactions(owner, root, comment, nested);
  assert.deepEqual(aggregates.filter(r => r.emoji === "💡").map(r => [r.entry_id, r.count, r.selected]), [[root, 2, false]]);
  assert(aggregates.find(r => r.emoji === "👩🏽‍💻" && r.entry_id === root));
  assert(aggregates.find(r => r.emoji === "😂" && r.entry_id === comment && r.selected));
  assert(aggregates.find(r => r.emoji === "🙌" && r.entry_id === nested && !r.selected));
  assert.deepEqual((await rpc(owner, "entry_reaction_people_127", { p_entry_id: root, p_emoji: "💡" }))
    .map(p => p.person_id).sort(), [reader.id, observer.id].sort());
  assert.equal((await activity(owner, "reaction_added")).length, 4);
  assert.deepEqual((await activity(reader, "reaction_added")).map(r => [r.entry_id, r.root_id, r.is_reply]), [[comment, root, true]]);
  assert.deepEqual(await activity(observer, "reaction_added"), []);
  assert.deepEqual(await inbox(outsider), []);
  assert(!(await rpc(owner, "multiplayer_activity_page_125")).some(r => r.kind === "reaction_added"));

  onStage("deduplicated inbox changes, truthful removal and authorized cursors");
  const ownerReceipts = await activity(owner, "reaction_added");
  const lightbulb = ownerReceipts.find(r => r.emoji === "💡" && r.actor.person_id === reader.id);
  await state(outsider, "read", [lightbulb.id], 404);
  await state(owner, "read", ownerReceipts.map(r => r.id));
  await state(owner, "dismiss", [lightbulb.id]);
  assert((await inbox(owner)).find(r => r.id === lightbulb.id).dismissed_at);
  await state(owner, "restore", [lightbulb.id]);
  const until = new Date(Date.now() + 3600_000).toISOString();
  await state(owner, "snooze", [lightbulb.id], undefined, { p_snoozed_until: until });
  assert((await inbox(owner)).find(r => r.id === lightbulb.id).snoozed_until);
  await state(owner, "unsnooze", [lightbulb.id]);
  await change(reader, root, "💡", false);
  assert(!(await inbox(owner)).some(r => r.id === lightbulb.id));
  aggregates = await reactions(owner, root);
  assert.equal(aggregates.find(r => r.emoji === "💡").count, 1);
  await change(reader, root, "💡");
  assert((await inbox(owner)).find(r => r.id === lightbulb.id).read_at);
  await change(reader, root, "🤔");
  assert((await inbox(owner)).find(r => r.emoji === "🤔").read_at === null);
  assert.equal(await unread(owner), true);
  await change(owner, personal, "❤️", false);
  await change(owner, personal, "❤️", true, mutation);
  assert.deepEqual(await reactions(owner, personal), []);
  await rpc(owner, "set_entry_reaction_127", {
    p_entry_id: personal, p_emoji: "❤️", p_active: true, p_mutation_id: randomUUID(),
    p_expected_user: reader.id
  }, 400);
  const page = await inbox(owner);
  assert(!(await rpc(owner, "multiplayer_activity_page_127", { p_before_id: page[0].id })).some(r => r.id === page[0].id));

  onStage("private due occurrences, offline clear, replacement and stale acknowledgment");
  const now = Date.now();
  const at = offset => new Date(now + offset).toISOString();
  const make = (fireAt, note, createdAt = at(-7200_000)) => ({
    fire_at: fireAt, mode: "scheduled", note, created_at: createdAt
  });
  const write = (user, entry, reminder, timestamp, extra = {}, status) =>
    rpc(user, "write_entry_reminder_127", { p_entry_id: entry, p_changed_at: timestamp, p_reminder: reminder, ...extra }, status);
  const due = (user) => activity(user, "reminder_due");
  const virtual = await createEntry(request, owner, "Will be cleared offline");
  const original = make(at(3600_000), "Only the author can see this");
  await write(owner, root, original, at(-15_000));
  assert.deepEqual(await due(owner), []);
  const privateNote = make(at(-1000), "Only the recipient can see this");
  await write(reader, root, privateNote, at(-11_000));
  const [delivered] = await due(reader);
  assert.equal(delivered.entry_id, root);
  assert.equal(delivered.reminder_note, privateNote.note);
  assert.equal(delivered.root_label, "Shared planning fixture");
  assert.equal(delivered.read_at, null);
  assert.deepEqual(await due(owner), []);
  assert.deepEqual(await due(observer), []);
  assert.equal((await due(reader))[0].id, delivered.id);
  assert.equal((await rpc(reader, "entry_reminders_127"))[0].note, privateNote.note);
  assert.equal((await rpc(owner, "entry_reminders_127"))[0].note, original.note);
  await write(outsider, root, make(at(-1000), "inject"), at(-1000), {}, 404);
  await write(reader, root, null, at(-200), { p_expected_user: owner.id }, 404);

  const outdated = make(at(-2000), "Cancelled before its due time");
  await write(owner, virtual, outdated, at(-10_000));
  assert((await due(owner)).some(r => r.entry_id === virtual));
  await write(owner, virtual, null, at(-3000));
  assert(!(await due(owner)).some(r => r.entry_id === virtual));
  await write(owner, virtual, outdated, at(-10_000));
  assert(!(await rpc(owner, "entry_reminders_127")).some(r => r.entry_id === virtual));
  await write(reader, root, make(at(7200_000), "Next time"), at(-100));
  await write(reader, root, { ...privateNote, acknowledged_at: at(0) }, at(0), { p_schedule_change: false });
  assert.equal((await rpc(reader, "entry_reminders_127"))[0].note, "Next time");
  assert.equal((await due(reader))[0].id, delivered.id);
  await state(reader, "read", [delivered.id]);
  await state(reader, "snooze", [delivered.id], undefined, { p_snoozed_until: until });
  assert.equal((await rpc(reader, "entry_reminders_127"))[0].note, "Next time");

  onStage("revocation removes both kinds of activity, protected reads and writes");
  await rpc(owner, "multiplayer_revoke_member", {
    p_context_id: context, p_user_id: reader.id, p_mutation_id: randomUUID()
  });
  assert.deepEqual(await inbox(reader), []);
  assert.deepEqual(await reactions(reader, root, comment), []);
  assert.deepEqual(await rpc(reader, "entry_reminders_127"), []);
  assert.deepEqual(await rpc(reader, "entry_reaction_people_127", { p_entry_id: root, p_emoji: "💡" }), []);
  await change(reader, root, "💡", true, randomUUID(), 404);
  await state(reader, "restore", [delivered.id], 404);
  await rpc(owner, "multiplayer_delete_entry", {
    p_entry_id: nested, p_expected_revision: 0, p_mutation_id: randomUUID()
  });
  assert(!(await activity(owner, "reaction_added")).some(r => r.entry_id === nested));
  console.log("Reaction and reminder Activity 127 contract passed.");
}

export async function runReactionsNative127({ request, signIn, observeShare, origin, publishable }) {
  const tag = randomUUID();
  const [viewer, actor, outsider] = await Promise.all(["viewer", "actor", "outside"].map(
    name => signIn(`${name}-native-reactions-${tag}@kebab.example`)
  ));
  await Promise.all(Array.from({ length: 9 }, (_, index) =>
    createEntry(request, viewer, `Reaction 127 scrolling fixture ${index + 1}`)
  ));
  const root = await createEntry(request, viewer, "Hosted 127 live reaction");
  await request("/rest/v1/rpc/multiplayer_share_with_email", {
    jwt: viewer.jwt, method: "POST", body: {
      p_entry_id: root, p_email: actor.email, p_opaque_token: randomBytes(32).toString("base64url"),
      p_mutation_id: randomUUID()
    }
  });
  const link = await request("/auth/v1/admin/generate_link", {
    admin: true, method: "POST", body: { type: "magiclink", email: viewer.email }
  });
  let otp = link.email_otp ?? link.properties?.email_otp;
  assert.match(otp, /^\d{6}$/);
  const observe = await observeShare({ recipient: viewer, outsider, subjectID: root, reactionOnly: true });

  let finish;
  let deadline;
  let sent;
  const completed = new Promise((resolve, reject) => {
    finish = resolve;
    deadline = setTimeout(() => reject(new Error("Native reaction test timed out")), 240_000);
  });
  const server = createServer((req, res) => {
    res.setHeader("Content-Type", "application/json");
    res.setHeader("Cache-Control", "no-store");
    if (req.method === "GET" && req.url === "/session" && otp) {
      res.end(JSON.stringify({ email: viewer.email, otp, origin, publishable }));
      otp = undefined;
    } else if (req.method === "POST" && req.url === "/react") {
      sent ??= delay(1300).then(() => request("/rest/v1/rpc/set_entry_reaction_127", {
        jwt: actor.jwt, method: "POST", body: {
          p_entry_id: root, p_emoji: "🚀", p_active: true, p_mutation_id: randomUUID()
        }
      }));
      // The client scrolls during the scheduled write.
      sent.catch(() => {});
      res.end("{}");
    } else if (req.method === "POST" && req.url === "/finish") {
      res.end("{}");
      finish();
    } else {
      res.writeHead(404).end("{}");
    }
  });
  try {
    server.listen(55578, "127.0.0.1");
    await once(server, "listening");
    console.log("Hosted reaction fixture is ready for the native test.");
    await completed;
    assert.equal(await sent, true);
    await observe();
    console.log("Native live reaction and scoped invalidation passed against the hosted project.");
  } finally {
    clearTimeout(deadline);
    server.close();
    server.closeAllConnections();
  }
}

if (fileURLToPath(import.meta.url) === process.argv[1]) {
  await runReactionsActivity127({ request: call, signIn: login, onStage: console.log });
}
