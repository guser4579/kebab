import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { setTimeout as wait } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runReminderActivity128({ request, signIn, onStage = () => {} }) {
  const id = randomUUID();
  const [owner, collaborator] = await Promise.all(["owner", "collaborator"].map(
    role => signIn(`${role}-reminder-128-${id}@kebab.example`)));
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/${name}`, { jwt: user.jwt, method: "POST", body, status });
  const inbox = async user => (await rpc(user, "multiplayer_activity_page_127")).filter(r => r.kind === "reminder_due");
  const roots = await Promise.all(["Historical", "At cutoff", "Future from September", "Shared notes"].map(
    label => createEntry(request, owner, `${label} · fixture 128`)));
  const [historical, boundary, oldFuture, shared] = roots;
  const created = "2026-09-01T12:00:00.123Z";
  const beforeRollout = "2026-12-30T13:48:21.999Z";
  const cutoff = "2026-12-30T13:48:22.000Z";
  const changed = () => new Date().toISOString();
  const write = (user, entry, fire, note) => rpc(user, "write_entry_reminder_127", {
    p_entry_id: entry, p_changed_at: changed(),
    p_reminder: fire ? { created_at: created, fire_at: fire, mode: "scheduled", note } : null
  });
  const open = (user, entry, fire, expected = user.id, status) =>
    rpc(user, "mark_reminder_activity_read_128", {
      p_expected_user: expected, p_entry_id: entry, p_fire_at: fire, p_schedule_created_at: created
    }, status);
  const state = (user, action, receipt, extra = {}) => rpc(user, "multiplayer_set_activity_state_127", {
    p_action: action, p_notification_ids: [receipt], p_mutation_id: randomUUID(), ...extra
  });

  onStage("strict rollout boundary, retained schedules and future reminders");
  await write(owner, historical, beforeRollout, "Historical retained note");
  await write(owner, boundary, cutoff, "At the boundary");
  assert.deepEqual(await inbox(owner), []);
  assert.equal(await rpc(owner, "multiplayer_activity_has_unread_127"), false);
  const schedules = await rpc(owner, "entry_reminders_127");
  assert(schedules.some(row => row.entry_id === historical));
  assert(schedules.some(row => row.entry_id === boundary));
  assert.equal(await open(owner, historical, beforeRollout), null);
  await write(owner, boundary, null);
  assert.deepEqual(await inbox(owner), []);

  const plannedFire = new Date(Date.now() + 5500).toISOString();
  await write(owner, oldFuture, plannedFire, null);
  assert.deepEqual(await inbox(owner), []);
  await open(owner, oldFuture, plannedFire, owner.id, 409);
  await wait(Math.max(0, Date.parse(plannedFire) - Date.now()) + 250);
  const [due] = await inbox(owner);
  assert.equal(due.entry_id, oldFuture);
  assert.equal(due.reminder_note, null);
  assert.match(due.root_label, /Future from September/);
  assert.equal(await rpc(owner, "multiplayer_activity_has_unread_127"), true);
  const repeat = await Promise.all([inbox(owner), inbox(owner), inbox(owner)]);
  assert(repeat.every(page => page.length === 1 && page[0].id === due.id));

  onStage("occurrence-precise system read, inbox read, dismiss with undo and snooze");
  const newFire = new Date(Date.now() - 600).toISOString();
  await write(owner, oldFuture, newFire, "Replacement occurrence");
  assert(await open(owner, oldFuture, plannedFire) === due.id);
  assert(await open(owner, oldFuture, plannedFire) === due.id);
  const page = await inbox(owner);
  assert(page.find(row => row.id === due.id).read_at);
  const replacement = page.find(row => row.id !== due.id);
  assert.equal(replacement.reminder_note, "Replacement occurrence");
  assert.equal(replacement.read_at, null);
  await state(owner, "read", replacement.id);
  assert.equal(await open(owner, oldFuture, newFire), replacement.id);
  await state(owner, "dismiss", replacement.id);
  assert((await inbox(owner)).find(row => row.id === replacement.id).dismissed_at);
  await state(owner, "restore", replacement.id);
  assert.equal((await inbox(owner)).find(row => row.id === replacement.id).dismissed_at, null);
  await state(owner, "snooze", replacement.id, { p_snoozed_until: new Date(Date.now() + 3600000).toISOString() });
  assert((await inbox(owner)).find(row => row.id === replacement.id).snoozed_until);
  await state(owner, "unsnooze", replacement.id);

  onStage("reminder privacy, unauthorized notification tap and access revocation");
  const { context_id } = await rpc(owner, "multiplayer_share_with_email", {
    p_entry_id: shared, p_email: collaborator.email, p_opaque_token: randomBytes(32).toString("base64url"),
    p_mutation_id: randomUUID()
  });
  const privateFire = new Date(Date.now() - 100).toISOString();
  await write(collaborator, shared, privateFire, "Private collaborator note");
  assert(!(await inbox(owner)).some(row => row.entry_id === shared));
  assert.equal((await inbox(collaborator)).find(row => row.entry_id === shared).reminder_note, "Private collaborator note");
  await open(owner, shared, privateFire, collaborator.id, 404);
  await rpc(owner, "multiplayer_revoke_member", {
    p_context_id: context_id, p_user_id: collaborator.id, p_mutation_id: randomUUID()
  });
  assert.deepEqual(await inbox(collaborator), []);
  await open(collaborator, shared, privateFire, collaborator.id, 404);
  console.log("Build 128 reminder cutover and exact receipt contracts passed.");
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  await runReminderActivity128({ request: call, signIn: login, onStage: console.log });
}
