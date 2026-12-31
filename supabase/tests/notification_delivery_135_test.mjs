import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { execFileSync } from "node:child_process";
import { buildDispatcher } from "../functions/notification-dispatch/handler.mjs";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

const port = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
const verifyPresentation = process.argv.includes("--presentation-138");
const fixture = randomUUID();
const rpc = (user, name, body = {}, status) =>
  call(`/rest/v1/rpc/${name}`, { jwt: user?.jwt, method: "POST", body, status });
const sql = (query, values = {}) => execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1",
  "-p", String(port - 2), "-U", "postgres", "-d", "postgres",
  ...Object.entries(values).flatMap(([k, v]) => ["-v", `${k}=${v}`])],
{ encoding: "utf8", input: query }).trim();

const [owner, member, joiner, outsider] = await Promise.all(
  ["owner", "member", "joiner", "outsider"].map(who => login(`${who}-135-${fixture}@kebab.example`))
);
const token = () => randomBytes(32).toString("hex");
const devices = new Map([owner, member, joiner].map(person => [person.id, { id: randomUUID(), token: token() }]));
for (const user of [owner, member, joiner]) {
  const device = devices.get(user.id);
  await rpc(user, "notification_register_device_135", { p_device: device.id, p_token: device.token });
}
assert.equal((await rpc(owner, "notification_dispatch_135", {}, 403)).code, "42501");
const personal = await createEntry(call, owner, "A personal reminder entry");
const root = await createEntry(call, owner, "Authorized root preview");
const key = () => randomBytes(32).toString("base64url");
const share = await rpc(owner, "multiplayer_share_with_email", {
  p_entry_id: root, p_email: member.email, p_opaque_token: key(), p_mutation_id: randomUUID()
});
const p_opaque_token = key();
await rpc(owner, "multiplayer_create_invitation_114", { p_entry_id: root, p_opaque_token, p_mutation_id: randomUUID() });
const acceptance = { p_opaque_token, p_mutation_id: randomUUID() };
const expected = { state: "accepted", entry_id: root };
assert.deepEqual(await rpc(joiner, "multiplayer_accept_invitation_114", acceptance), expected);
assert.deepEqual(await rpc(joiner, "multiplayer_accept_invitation_114", acceptance), expected);
assert.deepEqual(await rpc(joiner, "multiplayer_accept_invitation_114", { ...acceptance, p_mutation_id: randomUUID() }), expected);

const inbox = user => rpc(user, "multiplayer_activity_page_127");
const joins = async user => (await inbox(user)).filter(row => row.root_id === root &&
  ["member_joined", "invite_accepted"].includes(row.kind));
assert.equal((await joins(owner)).length, 2);
const [memberJoin] = await joins(member);
assert.equal(memberJoin.kind, "member_joined");
assert.equal(memberJoin.actor.person_id, joiner.id);
assert.deepEqual(await joins(joiner), []);
assert.deepEqual(await joins(outsider), []);
assert((await rpc(joiner, "multiplayer_entry_people_130", { p_entry_id: root })).some(row => row.person_id === member.id));
console.log("Direct grant and invitation join deliveries converge without self or replay receipts.");

const reply = async (actor, parent, body) => {
  const id = randomUUID();
  await rpc(actor, "multiplayer_append_reply", {
    p_context_id: share.context_id, p_parent_id: parent,
    p_entry_id: id, p_mutation_id: randomUUID(), p_content: body
  });
  return id;
};
const first = await reply(member, root, "First **comment**");
const second = await reply(joiner, root, "Second comment with 👩🏽‍💻");
const nested = await reply(joiner, first, "Exact nested reply");
const reaction = async (actor, entry, emoji, active = true) => rpc(actor, "set_entry_reaction_127", {
  p_entry_id: entry, p_emoji: emoji, p_active: active, p_mutation_id: randomUUID()
});
await reaction(member, root, "💡");
await reaction(joiner, root, "❤️");
await reaction(joiner, root, "❤️", false);
await reaction(joiner, root, "❤️");
await reaction(joiner, root, "👍");
await reaction(owner, root, "🙌");
await reaction(owner, first, "🙌");

const groupRows = JSON.parse(sql(`
select coalesce(json_agg(g order by g.family), '[]') from kebab_private.notification_groups_135 g
where g.user_id = :'viewer'::uuid;`, { viewer: owner.id }));
assert.deepEqual(groupRows.map(row => row.family), ["comments", "joins", "reactions", "replies"]);
const idsByFamily = new Map(groupRows.map(row => [row.family, row.id]));
assert.equal(Number(sql(`
select count(*) from kebab_private.notification_group_items_135 where group_id = :'group'::uuid;
`, { group: idsByFamily.get("reactions") })), 3);
assert.equal(sql(`
select count(*) from kebab_private.notification_groups_135
where user_id = :'viewer'::uuid and closes_at - (expires_at - interval '5 minutes') = interval '45 seconds';
`, { viewer: owner.id }), "4");
console.log("Comment, nested reply, reaction and join windows isolate compatible targets and keep receipts.");

const memberReplies = (await inbox(member)).filter(row => row.entry_id === nested);
assert.equal(memberReplies.length, 1);
const [before] = await rpc(member, "notification_resolve_receipt_135", { p_receipt: memberReplies[0].id });
assert.equal(before.entry_id, nested);
assert.deepEqual(await rpc(outsider, "notification_resolve_receipt_135", { p_receipt: before.id }), []);
const reactionRow = (await inbox(member)).find(row => row.kind === "reaction_added" && row.entry_id === first);
assert(reactionRow?.is_reply);
if (verifyPresentation) {
  const presentation = (actor, id) => rpc(actor, "notification_presentation_138", { p_receipt: id });
  const context = await presentation(member, before.id);
  assert.equal(context.receipt.entry_id, nested);
  assert.deepEqual(context.entries.map(item => item.id), [nested, first]);
  assert.equal(await presentation(outsider, before.id), null);
  assert.equal((await presentation(member, reactionRow.id)).entries[0].id, first);
  assert.equal((await presentation(member, memberJoin.id)).entries[0].id, root);
}
await rpc(owner, "multiplayer_revoke_member", { p_context_id: share.context_id, p_user_id: member.id,
  p_mutation_id: randomUUID() });
assert.deepEqual(await rpc(member, "notification_resolve_receipt_135", { p_receipt: before.id }), []);
assert.deepEqual(await rpc(member, "notification_resolve_receipt_135", { p_receipt: reactionRow.id }), []);
assert.deepEqual(await joins(member), []);
if (verifyPresentation) assert.equal(await rpc(member, "notification_presentation_138", { p_receipt: before.id }), null);

sql(`
update kebab_private.notification_groups_135 set closes_at = now() - interval '1 second'
where user_id in (:'owner'::uuid, :'member'::uuid, :'joiner'::uuid);
`, { owner: owner.id, member: member.id, joiner: joiner.id });
const serviceClaim = () => JSON.parse(sql(
  "select coalesce(json_agg(d), '[]') from public.notification_dispatch_135() d;"));
const deliveries = serviceClaim();
assert(deliveries.some(row => row.group_id === idsByFamily.get("comments")));
assert(deliveries.every(row => row.token !== devices.get(member.id).token));
assert.deepEqual(serviceClaim(), []);
const claim = (user, group, device = devices.get(user.id).id) => rpc(user, "notification_claim_group_135", {
  p_group: group, p_device: device
});
const comments = await claim(owner, idsByFamily.get("comments"));
assert.deepEqual(comments.map(row => row.entry_id), [second, first]);
assert.equal(new Set(comments.map(row => row.actor.person_id)).size, 2);
assert.deepEqual(await claim(owner, idsByFamily.get("comments")), []);
assert.deepEqual(await claim(outsider, idsByFamily.get("joins"), devices.get(owner.id).id), []);
const reactions = await claim(owner, idsByFamily.get("reactions"));
assert.deepEqual(new Set(reactions.map(row => row.emoji)), new Set(["👍"]));
assert(reactions.every(row => row.entry_id === root && row.actor.person_id !== owner.id));
assert.equal((await claim(owner, idsByFamily.get("replies")))[0].entry_id, nested);
assert.equal((await claim(owner, idsByFamily.get("joins"))).length, 2);

const latest = comments[0];
await rpc(owner, "multiplayer_set_activity_state_127", {
  p_notification_ids: [latest.id], p_action: "read", p_mutation_id: randomUUID()
});
assert((await rpc(owner, "notification_resolve_receipt_135", { p_receipt: latest.id }))[0].read_at);
if (verifyPresentation) assert.equal(await rpc(owner, "notification_presentation_138", { p_receipt: latest.id }), null);
assert.equal((await rpc(owner, "notification_resolve_receipt_135", { p_receipt: comments[1].id }))[0].read_at, null);
assert((await inbox(owner)).some(row => row.entry_id === comments[1].entry_id));
assert(!(await inbox(outsider)).some(row => row.entry_id === personal));
console.log("Authorized claim, exact tap, revocation-before-dispatch, batching, and isolated read state passed.");

const secret = randomUUID();
const wakeups = [];
const diagnostics = [];
const emitter = buildDispatcher({
  secret,
  config: () => ({ endpoint: "https://api.sandbox.push.apple.com", topic: "com.sean.kebab", bearer: "fixture" }),
  claim: () => deliveries,
  invalidate: () => assert.fail("no token should be invalidated"),
  trace: event => diagnostics.push(event),
  send: async request => {
    wakeups.push(await request.json());
    assert.equal(request.headers.get("apns-push-type"), "background");
    assert.equal(request.headers.get("apns-priority"), "5");
    assert(request.headers.get("apns-collapse-id").startsWith("kebab:"));
    return new Response(null, { status: 200 });
  }
});
const invoke = bearer => emitter(new Request("http://localhost/fixture", {
  method: "POST", headers: { authorization: `Bearer ${bearer}` }
}));
assert.equal((await invoke("wrong")).status, 401);
assert.equal((await (await invoke(secret)).json()).accepted, deliveries.length);
assert.equal(wakeups.length, deliveries.length);
for (const wake of wakeups) assert.deepEqual(Object.keys(wake).sort(), ["aps", "kebab.activity.group"]);
assert.equal(diagnostics.filter(row => row.stage === "apns_request").length, deliveries.length);
assert.equal(diagnostics.filter(row => row.stage === "apns_response" && row.status === 200).length, deliveries.length);
for (const row of diagnostics) {
  assert.match(row.requestID, /^[a-f0-9-]{36}$/);
  assert(!("token" in row) && !("group_id" in row) && !("preview" in row));
  if (row.stage === "apns_response") assert(diagnostics.some(item =>
    item.stage === "apns_request" && item.requestID === row.requestID));
}
if (verifyPresentation) {
  const sample = deliveries[0];
  const unregisteredAt = Date.parse(sample.expires_at) - 310_000;
  let cutoff;
  const unattributed = buildDispatcher({
    secret,
    config: () => ({ endpoint: "https://api.sandbox.push.apple.com", topic: "com.sean.kebab", bearer: "fixture" }),
    claim: () => [sample],
    invalidate: (_, before) => { cutoff = before; },
    send: () => Response.json({ reason: "Unregistered", timestamp: unregisteredAt }, { status: 410 })
  });
  await unattributed(new Request("http://localhost/fixture", {
    method: "POST", headers: { authorization: `Bearer ${secret}` }
  }));
  assert.equal(cutoff, new Date(unregisteredAt).toISOString());
  console.log("Authorized notification context, revoked and read suppression, and provider invalidation cutoff passed.");
}
for (const user of [owner, member, joiner]) {
  await rpc(user, "notification_unregister_device_135", { p_device: devices.get(user.id).id });
}
console.log("APNs fixture verified private wake payload, expiry, priority, collapse, and worker authentication.");
