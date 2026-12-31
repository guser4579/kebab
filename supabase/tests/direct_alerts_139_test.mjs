import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";
import { buildDirectDispatcher, directAlertRequest } from "../functions/notification-dispatch/direct.mjs";

const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
const sql = (query, params = {}) => execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1",
  "-h", "127.0.0.1", "-p", String(gateway - 2), "-U", "postgres", "-d", "postgres",
  ...Object.entries(params).flatMap(([key, value]) => ["-v", `${key}=${value}`])],
{ encoding: "utf8", input: query }).trim();
const seed = randomUUID();
const [owner, member, other] = await Promise.all(
  ["owner", "member", "other"].map(name => login(`${name}-direct-139-${seed}@kebab.example`))
);
const rpc = (user, name, params = {}, status) =>
  call(`/rest/v1/rpc/${name}`, { jwt: user?.jwt, method: "POST", body: params, status });
const device = randomUUID();
const token = randomBytes(32).toString("hex");
const loginA = randomUUID();
const loginB = randomUUID();
const joinLink = randomBytes(32).toString("base64url");
const register = (user, binding, badges = true) => rpc(user, "notification_register_device_139", {
  p_device: device, p_token: token, p_binding: binding, p_badge_binding: badges ? binding : null,
});
const jobs = () => JSON.parse(sql(`
  select coalesce(json_object_agg(g.family,j.id), '{}')
  from kebab_private.notification_jobs_139 j join kebab_private.notification_groups_135 g on g.id=j.group_id
  where g.user_id=:'owner'::uuid;
`, { owner: owner.id }));
const claim = job => JSON.parse(sql(
  "select coalesce(json_agg(d), '[]') from public.notification_take_job_139(:'job'::uuid) d;",
  { job }
));
const finish = (row, state, delay = 0) => sql(`
  select public.notification_finish_attempt_139(:'route'::uuid, :'request'::uuid, :'state', :'delay'::int);
`, { route: row.route_id, request: row.request_id, state, delay });
const resolve = (user, route, binding = loginA) => rpc(user, "notification_resolve_direct_139", {
  p_route: route, p_device: device, p_binding: binding,
});
assert.equal(await register(owner, loginA), true);
assert.equal((await rpc(owner, "notification_take_job_139", { p_job: randomUUID() }, 403)).code, "42501");
const root = await createEntry(call, owner, "Synthetic private direct-alert root");
const personal = await createEntry(call, owner, "Synthetic private reminder");
const share = await rpc(owner, "multiplayer_share_with_email", {
  p_entry_id: root, p_email: member.email, p_opaque_token: randomBytes(32).toString("base64url"),
  p_mutation_id: randomUUID(),
});
await rpc(owner, "multiplayer_create_invitation_114", {
  p_entry_id: root, p_opaque_token: joinLink, p_mutation_id: randomUUID(),
});
await rpc(other, "multiplayer_accept_invitation_114", {
  p_opaque_token: joinLink, p_mutation_id: randomUUID(),
});
const comment = async (actor, parent, label, entry = randomUUID(), mutation = randomUUID()) => {
  await rpc(actor, "multiplayer_append_reply", {
    p_context_id: share.context_id, p_parent_id: parent, p_content: label,
    p_mutation_id: mutation, p_entry_id: entry,
  });
  return entry;
};
const first = await comment(member, root, "Synthetic first private comment");
const replay = randomUUID();
const second = await comment(other, root, "Synthetic second private comment", randomUUID(), replay);
assert.equal(await comment(other, root, "Synthetic second private comment", second, replay), second);
const ownerParent = await comment(owner, root, "Synthetic private parent");
const reply = await comment(member, ownerParent, "Synthetic private nested reply");
await rpc(member, "set_entry_reaction_127", {
  p_entry_id: root, p_emoji: "💡", p_active: true, p_mutation_id: randomUUID(),
});
await rpc(owner, "write_entry_reminder_127", {
  p_entry_id: personal, p_changed_at: new Date().toISOString(),
  p_reminder: { fire_at: new Date(Date.now() - 1500).toISOString(), mode: "scheduled",
    created_at: new Date(Date.now() - 5000).toISOString(), note: "Synthetic private reminder note" },
});
await rpc(owner, "multiplayer_activity_unread_count_137");

const due = jobs();
assert.deepEqual(Object.keys(due).sort(), ["comments", "joins", "reactions", "reminder", "replies"]);
assert.deepEqual(claim(due.comments), []);
assert.equal(Number(sql(`
  select count(*) from kebab_private.notification_group_items_135 i
  join kebab_private.notification_jobs_139 j on j.group_id=i.group_id
  where j.id=:'job'::uuid;
`, { job: due.comments })), 2);

const reminder = claim(due.reminder)[0];
assert(reminder && reminder.event_kind === "reminder_due");
assert.equal((await resolve(owner, reminder.route_id))[0].entry_id, personal);
assert.deepEqual(await resolve(other, reminder.route_id), []);

sql(`update kebab_private.notification_groups_135 set closes_at=now() - interval '1 second'
where user_id=:'owner'::uuid and family<>'reminder';`, { owner: owner.id });
const rows = {};
for (const family of ["comments", "joins", "reactions", "replies"]) {
  const loaded = claim(due[family]);
  assert.equal(loaded.length, 1);
  rows[family] = loaded[0];
  assert.deepEqual(claim(due[family]), []);
}
assert.equal((await resolve(owner, rows.comments.route_id))[0].entry_id, second);
assert.equal((await resolve(owner, rows.replies.route_id))[0].entry_id, reply);
assert.equal((await resolve(owner, rows.reactions.route_id))[0].entry_id, root);
assert.equal((await resolve(owner, rows.joins.route_id))[0].entry_id, root);
assert.notEqual(first, second);
assert.equal(sql(`
  select count(*) from public.notification_dispatch_135() where token=:'token';
`, { token }), "0");

const opts = { endpoint: "https://api.sandbox.push.apple.com", topic: "com.sean.kebab", bearer: "fixture" };
for (const row of [...Object.values(rows), reminder]) {
  const request = directAlertRequest(row, opts);
  assert.equal(request.headers.get("apns-push-type"), "alert");
  assert.equal(request.headers.get("apns-priority"), "10");
  assert.equal(request.headers.get("apns-id"), row.request_id);
  assert.deepEqual(await request.json(), {
    aps: { alert: { title: "New activity in Kebab" }, sound: "default" },
    "kebab.activity.route": row.route_id,
  });
}
assert.equal(new Set(Object.values(rows).map(row => directAlertRequest(row, opts)
  .headers.get("apns-collapse-id"))).size, 4);
finish(rows.comments, "retry", 15);
assert.deepEqual(claim(due.comments), []);
sql("update kebab_private.notification_deliveries_139 set retry_at=now() where id=:'id'::uuid;",
  { id: rows.comments.route_id });
const retry = claim(due.comments)[0];
assert.equal(retry.route_id, rows.comments.route_id);
assert.notEqual(retry.request_id, rows.comments.request_id);
finish(rows.comments, "closed");
assert.equal((await resolve(owner, retry.route_id)).length, 1);
finish(retry, "accepted");
assert.deepEqual(claim(due.comments), []);
finish(rows.replies, "retry", 900);
assert.deepEqual(await resolve(owner, rows.replies.route_id), []);

const simulations = [];
async function simulate(result, expectedState) {
  const tasks = [];
  const acknowledgements = [];
  const invalidations = [];
  const requests = [];
  const logs = [];
  const handler = buildDirectDispatcher({
    secret: "fixture-dispatch", config: () => opts, dueAt: async () => new Date(Date.now() - 1000).toISOString(),
    claim: () => [rows.reactions], pending: () => [], defer: task => tasks.push(task),
    finish: (device, state, delay) => acknowledgements.push({ state, delay }),
    invalidate: (...args) => invalidations.push(args),
    trace: event => logs.push(event),
    async send(request) {
      requests.push(await request.json());
      if (requests.length === 2) return new Response(null, { status: 200 });
      if (result instanceof Error) throw result;
      return result;
    },
  });
  const url = "https://example.invalid/direct-event";
  assert.equal((await handler(new Request(url, { method: "POST", body: "{\"job\":\"invalid\"}" }))).status, 400);
  const response = await handler(new Request(url, {
    method: "POST", body: JSON.stringify({ job: due.reactions }),
  }));
  assert.equal(response.status, 202);
  await Promise.all(tasks);
  assert.equal(acknowledgements[0]?.state, expectedState);
  assert(!JSON.stringify(logs).includes(token));
  assert(logs.some(log => log.stage === "alert_request" && log.eventID === rows.reactions.event_id));
  simulations.push({ acknowledgements, invalidations, requests });
}
await simulate(new Response(null, { status: 200 }), "accepted");
assert.equal(simulations[0].requests.length, 2);
assert.deepEqual(simulations[0].requests[1], {
  aps: { "content-available": 1 }, "kebab.activity.badge": loginA,
});
await simulate(Response.json({ reason: "TooManyRequests" }, { status: 429 }), "retry");
assert.equal(simulations[1].acknowledgements[0].delay, 30);
await simulate(Response.json({ reason: "Unregistered", timestamp: Date.now() - 1000 }, { status: 410 }), "closed");
assert.equal(simulations[2].invalidations.length, 1);
assert(Date.parse(simulations[2].invalidations[0][1]) <= Date.parse(rows.reactions.enqueued_at));
await simulate(new Error("network stopped responding"), undefined);
assert.equal(simulations[3].requests.length, 1);

await rpc(other, "multiplayer_delete_entry", {
  p_entry_id: second, p_expected_revision: 0, p_mutation_id: randomUUID(),
});
assert.deepEqual(await resolve(owner, retry.route_id), []);

assert.deepEqual(await resolve(other, reminder.route_id), []);
assert.equal(await register(other, loginB, false), true);
assert.deepEqual(await resolve(owner, reminder.route_id), []);
assert.deepEqual(await resolve(other, reminder.route_id, loginB), []);
await rpc(other, "notification_unregister_device_135", { p_device: device });
console.log("Direct routes, authorization, grouping, five activity kinds, provider retries, badge wakes and account-switch isolation passed.");
