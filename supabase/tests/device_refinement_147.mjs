import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function verifyDeviceRefinement147({ request, signIn, upload, canRead, baseline = false }) {
  const tag = randomUUID();
  const [owner, recipient, outsider] = await Promise.all(["owner", "recipient", "outsider"].map(
    name => signIn(`${name}-147-${tag}@kebab.example`)
  ));
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/${name}`, { method: "POST", jwt: user.jwt, body, status });
  const entry = body => createEntry(request, owner, body);
  const setAttachments = (id, attachments) => request(`/rest/v1/entries?id=eq.${id}`, {
    method: "PATCH", jwt: owner.jwt, body: { attachments }
  });
  const invitation = id => ({ p_entry_id: id, p_mutation_id: randomUUID(),
    p_opaque_token: randomBytes(32).toString("base64url") });
  const link = (url, rest = {}) => ({ type: "link", url, ...rest });
  const media = (actor, id) => rpc(actor, "kebab_editor_media_107", { p_entry_id: id });
  const read = (actor, id) => request(`/rest/v1/multiplayer_entries_102?id=eq.${id}`, { jwt: actor.jwt });
  const issue = (args, status) => rpc(owner, "multiplayer_create_invitation_114", args, status);
  const accept = (args, actor = recipient) => rpc(actor, "multiplayer_accept_invitation_114", {
    p_opaque_token: args.p_opaque_token, p_mutation_id: randomUUID()
  });
  const preview = { title: "Public article", image_url: "https://cdn.example.org/card.jpg" };

  const plain = await entry("Plain text");
  const unstructured = await entry("See https://example.org/archive");
  for (const id of [plain, unstructured]) {
    const args = invitation(id);
    await issue(args);
    assert.equal((await accept(args)).entry_id, id);
    assert.equal((await read(recipient, id)).length, 1);
  }

  const previewEntry = await entry("A generated preview");
  await setAttachments(previewEntry, [link("https://example.org/archive", preview)]);
  const previewInvite = invitation(previewEntry);
  const fireAt = "2026-12-30T08:15:00.654321Z";
  const createdAt = "2026-12-13T10:05:00.987654Z";
  const oldReminder = { fire_at: fireAt, created_at: createdAt, mode: "scheduled", note: "Older reminder note" };
  const changedAt = new Date().toISOString();
  const write = (actor, id, reminder, schedule = true) => rpc(actor, "write_entry_reminder_127", {
    p_entry_id: id, p_changed_at: changedAt, p_reminder: reminder, p_schedule_change: schedule,
    p_expected_user: actor.id
  });
  const findSchedule = async (actor, id) => (await rpc(actor, "entry_reminders_127"))
    .find(reminder => reminder.entry_id === id);
  await write(owner, plain, oldReminder);

  if (baseline) {
    assert.equal((await issue(previewInvite, 400)).code, "K1181");
    assert.equal((await rpc(owner, "multiplayer_invitation_image_copies_119", { p_entry_id: previewEntry })).length, 0);
    assert.equal(await write(owner, plain, { ...oldReminder, fire_at: "2026-12-30T08:15:00.654Z",
      created_at: "2026-12-13T10:05:00.987Z", acknowledged_at: changedAt, note_dismissed_at: changedAt }, false), true);
    assert.equal((await findSchedule(owner, plain)).acknowledged_at, null);
    assert.equal((await findSchedule(owner, plain)).note_dismissed_at, null);
    console.log("Baseline reproduced: text and unstructured URLs shared. Preview returned K1181 with no media copies. Legacy reminder write returned success without matching the stored microseconds.");
    return;
  }

  await issue(previewInvite);
  assert.equal(await media(recipient, previewEntry), null);
  assert.equal((await read(recipient, previewEntry)).length, 0);
  assert.equal((await accept(previewInvite)).entry_id, previewEntry);
  assert.deepEqual(await media(recipient, previewEntry), [link("https://example.org/archive", preview)]);
  assert.equal((await read(recipient, previewEntry))[0].editor_media[0].title, preview.title);
  assert.equal(await media(outsider, previewEntry), null);

  const target = await entry("Other private note");
  const combo = await entry("Combined external links and uploads");
  const nested = await createEntry(request, owner, "Nested attachment", combo);
  const photoKey = `${owner.id}/${randomUUID()}-0.jpg`;
  const fileKey = `${owner.id}/${randomUUID()}.pdf`;
  await upload(owner, photoKey, "image/jpeg");
  const fileBytes = await upload(owner, fileKey, "application/pdf");
  const photo = { type: "image", url: `editor:${photoKey}` };
  const file = { type: "file", url: fileKey,
    file: { path: fileKey, name: "Notes.pdf", mime: "application/pdf", size: fileBytes, kind: "pdf" } };
  await setAttachments(combo, [photo, link("http://example.org/older", { title: "Older preview",
    image_url: "https://example.org/storage/v1/object/sign/entry-files/private.jpg" }), file,
    link(`https://kebab.example/entry/${target}`)]);
  await setAttachments(nested, [link("https://example.org/nested")]);
  const comboArgs = invitation(combo);
  await issue(comboArgs);
  assert.equal(await canRead(recipient, photoKey), false);
  await accept(comboArgs);
  assert.deepEqual(await media(recipient, combo), [photo, link("http://example.org/older", { title: "Older preview" }), file]);
  assert.deepEqual(await media(recipient, nested), [link("https://example.org/nested")]);
  assert.equal((await read(recipient, target)).length, 0);
  assert.equal(await canRead(recipient, fileKey), true);
  assert.equal(await canRead(outsider, fileKey), false);
  const xURL = "https://x.com/reader/status/1234567890";
  const xPreview = link(xURL, { source: { kind: "x_post", status: "resolved", x_post: {
    post_id: "1234567890", url: xURL, text: "Save the bookmark for later.",
    author: { id: "123", name: "Reader", username: "reader" }, media: []
  } } });
  const [recipientPost] = await read(recipient, combo);
  assert.equal(await rpc(owner, "kebab_editor_update_107", {
    p_entry_id: combo, p_expected_revision: recipientPost.revision, p_content: "Link and photo reordered",
    p_mutation_id: randomUUID(), p_attachments: [xPreview, photo]
  }), recipientPost.revision + 1);
  assert.deepEqual(await media(recipient, combo), [xPreview, photo]);
  assert.equal(await canRead(recipient, fileKey), false);
  await rpc(recipient, "kebab_editor_update_107", {
    p_entry_id: combo, p_expected_revision: recipientPost.revision + 1, p_content: "Other author",
    p_mutation_id: randomUUID(), p_attachments: []
  }, 403);
  assert.equal(await issue(comboArgs), await issue(comboArgs));
  const blocked = await entry("Missing photo cannot be shared");
  await setAttachments(blocked, [link("https://example.org/kept"), { ...photo, url: `editor:${owner.id}/${randomUUID()}-0.jpg` }]);
  assert.equal((await issue(invitation(blocked), 400)).code, "K1182");
  assert.equal((await read(owner, blocked))[0].attachments.length, 2);
  assert.equal(await media(outsider, blocked), null);

  const acknowledge = (actor, id, reminder, dismiss, expected = actor.id, status) =>
    rpc(actor, "acknowledge_entry_reminder_147", {
      p_entry_id: id, p_schedule_created_at: reminder.created_at, p_fire_at: reminder.fire_at,
      p_dismiss_note: dismiss, p_expected_user: expected
    }, status);
  assert.equal((await acknowledge(owner, plain, oldReminder, true)).applied, true);
  await write(owner, plain, oldReminder);
  assert.equal((await acknowledge(owner, plain, oldReminder, true)).applied, true);
  assert((await findSchedule(owner, plain)).note_dismissed_at);
  assert((await findSchedule(owner, plain)).acknowledged_at);
  assert.equal(await findSchedule(recipient, plain), undefined);
  await acknowledge(recipient, plain, oldReminder, true, owner.id, 404);

  const recent = { ...oldReminder, fire_at: new Date(Date.now() - 3000).toISOString(),
    created_at: new Date(Date.now() - 60000).toISOString() };
  await write(owner, plain, recent);
  await write(recipient, plain, recent);
  assert.equal((await acknowledge(owner, plain, oldReminder, true)).applied, false);
  assert.equal((await findSchedule(owner, plain)).acknowledged_at, null);
  assert.equal((await acknowledge(owner, plain, recent, false)).applied, true);
  assert((await findSchedule(owner, plain)).acknowledged_at);
  assert.equal((await findSchedule(owner, plain)).note_dismissed_at, null);
  assert.equal((await findSchedule(recipient, plain)).acknowledged_at, null);
  const ownerActivity = await rpc(owner, "multiplayer_activity_page_127", { p_before_id: null });
  const recipientActivity = await rpc(recipient, "multiplayer_activity_page_127", { p_before_id: null });
  const due = row => row.kind === "reminder_due" && row.entry_id === plain;
  assert(ownerActivity.find(due)?.read_at);
  assert.equal(recipientActivity.find(due)?.read_at, null);
  console.log("Separate accounts verified native-read projections for link invites, mixed and child media, private storage and targets, and independent legacy and new reminder acknowledgement.");
}

async function local() {
  const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
  const sql = (query, fields) => execFileSync("psql", ["-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1",
    "-p", String(gateway - 2), "-U", "postgres", "-d", "postgres",
    ...Object.entries(fields).flatMap(([name, value]) => ["-v", `${name}=${value}`])
  ], { input: query, encoding: "utf8" }).trim();
  await verifyDeviceRefinement147({
    request: call, signIn: login, baseline: process.argv.includes("--baseline"),
    upload(user, path, mime) {
      sql("insert into storage.objects(bucket_id,name,owner_id,metadata) values ('entry-files',:'path',:'owner',jsonb_build_object('size',128,'mimetype',:'mime'));",
        { path, owner: user.id, mime });
      return 128;
    },
    canRead(user, path) {
      return sql(`select set_config('request.jwt.claim.sub', :'viewer', false);
        set role authenticated;
        select exists (select 1 from storage.objects where bucket_id='entry-files' and name=:'path');`,
        { path, viewer: user.id }).endsWith("t");
    }
  });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  local().catch(error => { console.error(error); process.exitCode = 1; });
}
