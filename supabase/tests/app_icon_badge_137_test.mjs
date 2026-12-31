import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { execFileSync } from "node:child_process";
import { setTimeout as wait } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";
import { buildDispatcher } from "../functions/notification-dispatch/handler.mjs";

export async function runAppIconBadge137({
  request, signIn, observeSignal, simulateDevices, verifyPresentation = false, onStage = () => {}
}) {
  const salt = randomUUID();
  const [owner, first, second, outsider] = await Promise.all(
    ["owner", "member", "third", "outsider"].map(role => signIn(`${role}-badge-137-${salt}@kebab.example`))
  );
  const rpc = (actor, name, body = {}, status) =>
    request(`/rest/v1/rpc/${name}`, { jwt: actor?.jwt, method: "POST", body, status });
  const count = actor => rpc(actor, "multiplayer_activity_unread_count_137");
  const inbox = actor => rpc(actor, "multiplayer_activity_page_127");
  const counts = async expected => assert.deepEqual(await Promise.all([owner, first, second, outsider].map(count)), expected);
  await rpc(null, "multiplayer_activity_unread_count_137", {}, 401);
  await rpc(owner, "notification_badge_wakes_137", {}, 403);
  await rpc(owner, "notification_badge_signaled_137", {
    p_device: randomUUID(), p_binding: randomUUID(), p_scan: new Date().toISOString(), p_count: 0
  }, 403);
  const root = await createEntry(request, owner, "A shared thought for badge verification");
  const reminder = await createEntry(request, owner, "A private reminder");
  const cancelled = await createEntry(request, owner, "Cancelled before it could become due");
  await counts([0, 0, 0, 0]);
  const key = randomBytes(32).toString("base64url");
  await rpc(owner, "multiplayer_copy_entry_link", { p_entry_id: root });
  await rpc(owner, "multiplayer_revoke_entry_link", { p_entry_id: root });
  await rpc(owner, "multiplayer_create_invitation_114", {
    p_entry_id: root, p_opaque_token: key, p_mutation_id: randomUUID()
  });
  await counts([0, 0, 0, 0]);
  const accept = actor => rpc(actor, "multiplayer_accept_invitation_114", {
    p_opaque_token: key, p_mutation_id: randomUUID()
  });
  onStage("join, canonical receipts and private Realtime");
  const observed = await observeSignal?.({ recipient: owner, outsider });
  await accept(first);
  await observed?.();
  await accept(first);
  await counts([1, 0, 0, 0]);
  await accept(second);
  await counts([2, 1, 0, 0]);
  const context = (await rpc(owner, "multiplayer_feed_page_130")).find(row => row.id === root).share_context_id;

  const reply = async (actor, parent) => {
    const id = randomUUID();
    await rpc(actor, "multiplayer_append_reply", {
      p_context_id: context, p_parent_id: parent,
      p_entry_id: id, p_mutation_id: randomUUID(), p_content: parent === root ? "Comment" : "Threaded reply"
    });
    return id;
  };
  const comment = await reply(first, root);
  const nested = await reply(second, comment);
  const react = (actor, emoji, active = true) => rpc(actor, "set_entry_reaction_127", {
    p_entry_id: root, p_emoji: emoji, p_active: active, p_mutation_id: randomUUID()
  });
  await react(owner, "🙌");
  await react(second, "💡");
  await counts([5, 2, 1, 0]);
  await react(second, "💡", false);
  await counts([4, 2, 1, 0]);
  await react(second, "💡");
  await counts([4, 2, 1, 0]);
  await react(second, "👍");
  await counts([5, 2, 1, 0]);
  const page = await inbox(owner);
  assert.equal(page.filter(row => row.read_at === null).length, 5);
  assert.equal(page.filter(row => row.root_id === root).length, 6);
  const read = page.find(row => row.entry_id === comment);
  const reaction = page.find(row => row.kind === "reaction_added" && row.read_at === null);
  assert.equal(read.kind, "reply_added");
  const state = (actor, id, action, extra = {}) => rpc(actor, "multiplayer_set_activity_state_127", {
    p_notification_ids: [id], p_action: action, p_mutation_id: randomUUID(), ...extra
  });
  if (verifyPresentation) {
    const load = (actor, id) => rpc(actor, "notification_presentation_138", { p_receipt: id });
    const exact = page.find(row => row.entry_id === nested);
    const join = page.find(row => row.kind === "member_joined");
    assert.deepEqual((await load(owner, exact.id)).entries.map(entry => entry.id), [nested, comment]);
    assert.deepEqual((await load(owner, join.id)).entries.map(entry => entry.id), [root]);
    assert.equal((await load(owner, reaction.id)).receipt.emoji, "👍");
    assert.equal(await load(outsider, exact.id), null);
    assert.equal(await load(first, exact.id), null);
  }
  const verifyDevices = await simulateDevices?.(rpc, owner);
  await state(owner, read.id, "read");
  if (verifyPresentation) assert.equal(await rpc(owner, "notification_presentation_138", { p_receipt: read.id }), null);
  await counts([4, 2, 1, 0]);
  await verifyDevices?.();
  await state(owner, reaction.id, "snooze", { p_snoozed_until: new Date(Date.now() + 60_000).toISOString() });
  await counts([3, 2, 1, 0]);
  await state(owner, reaction.id, "unsnooze");
  await counts([4, 2, 1, 0]);
  await state(owner, reaction.id, "dismiss");
  await counts([3, 2, 1, 0]);
  await state(owner, reaction.id, "restore");
  await counts([4, 2, 1, 0]);

  onStage("reminder materialization, cancellation and exact notification read");
  const created = new Date(Date.now() - 2000).toISOString();
  const fire = new Date(Date.now() + 4200).toISOString();
  const schedule = (id, date) => rpc(owner, "write_entry_reminder_127", {
    p_entry_id: id, p_changed_at: new Date().toISOString(),
    p_reminder: date ? { created_at: created, fire_at: date, mode: "scheduled", note: "Private note" } : null
  });
  await schedule(reminder, fire);
  await schedule(cancelled, fire);
  await counts([4, 2, 1, 0]);
  await schedule(cancelled, null);
  await wait(Math.max(0, Date.parse(fire) - Date.now()) + 200);
  await counts([5, 2, 1, 0]);
  await counts([5, 2, 1, 0]);
  const due = (await inbox(owner)).filter(row => row.kind === "reminder_due");
  assert.deepEqual(due.map(row => row.entry_id), [reminder]);
  assert.equal(await rpc(owner, "mark_reminder_activity_read_128", {
    p_expected_user: owner.id, p_entry_id: reminder, p_fire_at: fire, p_schedule_created_at: created
  }), due[0].id);
  await counts([4, 2, 1, 0]);

  onStage("deletion and revocation remove unread targets");
  await rpc(second, "multiplayer_delete_entry", {
    p_entry_id: nested, p_expected_revision: 0, p_mutation_id: randomUUID()
  });
  assert.equal(await count(first), 1);
  assert.equal(await count(owner), 3);
  await rpc(owner, "multiplayer_revoke_member", {
    p_context_id: context, p_user_id: first.id, p_mutation_id: randomUUID()
  });
  assert.equal(await count(first), 0);
  assert.equal(await count(outsider), 0);
  const current = (await rpc(owner, "multiplayer_feed_page_130")).find(row => row.id === root);
  await rpc(owner, "multiplayer_delete_entry", {
    p_entry_id: root, p_expected_revision: current.revision, p_mutation_id: randomUUID()
  });
  await counts([0, 0, 0, 0]);
  console.log("Absolute unread totals, grouping, three participants, reminders, removal and exact reads passed.");
}

async function simulateDevices(rpc, owner) {
  const port = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
  const sql = (input, variables = {}) => execFileSync("psql", [
    "-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", String(port - 2),
    "-U", "postgres", "-d", "postgres",
    ...Object.entries(variables).flatMap(([name, value]) => ["-v", `${name}=${value}`])
  ], { encoding: "utf8", input }).trim();
  const devices = [randomUUID(), randomUUID(), randomUUID()];
  const binding = randomUUID();
  const register = (id, nonce) => rpc(owner, "notification_register_device_137", {
    p_device: id, p_token: randomBytes(32).toString("hex"), p_badge_binding: nonce
  });
  for (const id of devices.slice(0, 2)) await register(id, binding);
  await register(devices[2], null);
  const claim = () => JSON.parse(sql(`
    select coalesce(json_agg(to_jsonb(w) - 'token'), '[]')
    from public.notification_badge_wakes_137() w where w.badge_binding = :'binding'::uuid;
  `, { binding }));
  const mark = row => sql(`
    select public.notification_badge_signaled_137(:'id'::uuid, :'binding'::uuid, :'scan'::timestamptz, :'amount'::integer);
  `, { id: row.device_id, binding, scan: row.scan_at, amount: row.badge_count });
  const initial = claim();
  assert.deepEqual(new Set(initial.map(row => row.device_id)), new Set(devices.slice(0, 2)));
  assert.deepEqual(initial.map(row => row.badge_count), [5, 5]);
  initial.forEach(mark);
  assert.deepEqual(claim(), []);

  return async () => {
    sql(`update kebab_private.notification_devices_135 set badge_checked_at_137 = now() - interval '1 minute'
      where badge_binding_137 = :'binding'::uuid;`, { binding });
    const updated = claim();
    assert.deepEqual(new Set(updated.map(row => row.device_id)), new Set(devices.slice(0, 2)));
    assert.deepEqual(updated.map(row => row.badge_count), [4, 4]);
    updated.forEach(mark);
    initial.forEach(mark);
    assert.equal(sql(`select count(*) from kebab_private.notification_devices_135
      where badge_binding_137 = :'binding'::uuid and badge_signaled_count_137 = 4;`, { binding }), "2");
    for (const id of devices) await rpc(owner, "notification_unregister_device_135", { p_device: id });
    console.log("Two opted-in devices got the same decrement. Disabled badges and stale acknowledgements were excluded.");
  };
}

export async function testBadgeTransport137() {
  const binding = randomUUID();
  const secret = randomUUID();
  const mock = {
    device_id: randomUUID(), token: randomBytes(32).toString("hex"), badge_binding: binding,
    scan_at: new Date().toISOString(), badge_count: 0
  };
  let shouldReject = true;
  let signaled = 0;
  const dispatch = buildDispatcher({
    secret, config: () => ({ endpoint: "https://api.sandbox.push.apple.com", topic: "com.sean.kebab", bearer: "fixture" }),
    claim: () => assert.fail("badge endpoint must not claim alert groups"),
    badgeClaim: () => [mock],
    invalidate: () => assert.fail("transient rejection must not invalidate a device"),
    badgeSignaled: row => { assert.deepEqual(row, mock); signaled++; },
    send: async message => {
      assert.equal(message.headers.get("apns-push-type"), "background");
      assert.equal(message.headers.get("apns-priority"), "5");
      assert.equal(message.headers.get("apns-collapse-id"), "kebab:activity-badge");
      assert.deepEqual(await message.json(), { aps: { "content-available": 1 }, "kebab.activity.badge": binding });
      return new Response(null, { status: shouldReject ? 503 : 200 });
    }
  });
  const invoke = bearer => dispatch(new Request("https://fixture.invalid/notification-dispatch/badge", {
    method: "POST", headers: { authorization: `Bearer ${bearer}` }
  }));
  assert.equal((await invoke("wrong")).status, 401);
  assert.deepEqual(await (await invoke(secret)).json(), { accepted: 0, rejected: 1 });
  assert.equal(signaled, 0);
  shouldReject = false;
  assert.deepEqual(await (await invoke(secret)).json(), { accepted: 1, rejected: 0 });
  assert.equal(signaled, 1);
  console.log("Silent badge transport, empty-to-zero refresh, account binding and retry acknowledgement passed.");
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  await testBadgeTransport137();
  await runAppIconBadge137({ request: call, signIn: login, simulateDevices, onStage: console.log });
}
