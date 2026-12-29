import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runClient118({ request, signIn, upload, verifyDownload, sendEmail, web, expire, log = console.log }) {
  const tag = randomUUID();
  const [owner, member, outsider] = await Promise.all(["avery", "blake", "casey"].map(
    role => signIn(`${role}-118-${tag}@kebab.example`)
  ));
  const rpc = (user, name, body = {}, status) => request(`/rest/v1/rpc/${name}`, {
    method: "POST", jwt: user?.jwt, body, status
  });
  const invite = async (entryID, expectedAttachments) => {
    const proof = { p_opaque_token: randomBytes(32).toString("base64url") };
    const args = { ...proof, p_entry_id: entryID, p_mutation_id: randomUUID() };
    const expiration = await rpc(owner, "multiplayer_create_invitation_114", args);
    assert.equal(await rpc(owner, "multiplayer_create_invitation_114", args), expiration);
    assert(Math.abs(Date.parse(expiration) - Date.now() - 7 * 86400_000) < 60000);
    const preview = await web(proof.p_opaque_token);
    assert.equal(preview.state, "pending");
    assert.equal(preview.has_attachments, expectedAttachments);
    assert(!("attachments" in preview) && !("entry_id" in preview));
    return proof;
  };
  const listMedia = (user, id) => rpc(user, "kebab_editor_media_107", { p_entry_id: id });
  const accept = (user, proof) => rpc(user, "multiplayer_accept_invitation_114", { ...proof, p_mutation_id: randomUUID() });
  const all = async (user, limit = 20) => {
    const rows = [];
    let cursor = null;
    for (let attempt = 0; attempt < 100; attempt++) {
      const page = await rpc(user, "multiplayer_search_page_118", { p_limit: limit, p_before_id: cursor });
      if (!page.length) return rows;
      const next = page.at(-1).id;
      assert(!cursor || next < cursor, "Search cursor did not advance");
      assert(page.length <= limit);
      rows.push(...page);
      cursor = next;
    }
    assert.fail("Search corpus never ended");
  };

  const text = await createEntry(request, owner, "A plain shareable thought");
  const textProof = await invite(text, false);
  assert.equal((await accept(member, textProof)).entry_id, text);
  if (expire) {
    await expire(text);
    assert.equal((await accept(outsider, textProof)).state, "expired");
  }
  log("Text, exact acceptance, link expiry where controllable, and reusable link retry passed.");

  const root = await createEntry(request, owner, "Reference notebook\n- [ ] Review the scan");
  const one = await createEntry(request, owner, "One image");
  const reply = await createEntry(request, owner, "Media reply", root);
  const nested = randomUUID();
  await request("/rest/v1/entries", { jwt: owner.jwt, method: "POST", body: {
    id: nested, user_id: owner.id, parent_id: reply, root_id: root, depth: 2, content: "Distant nested retrieval text"
  }});
  const [old] = await request("/rest/v1/entries", { jwt: owner.jwt, method: "POST", body: {
    user_id: owner.id, content: "A historical private needle", created_at: "2020-01-01T00:00:00Z"
  }});
  const hidden = await createEntry(request, owner, "Private hidden sentence");
  await request(`/rest/v1/entries?id=eq.${hidden}`, { jwt: owner.jwt, method: "PATCH", body: { is_content_hidden: true }});

  const patch = async (entry, attachments) => {
    await request(`/rest/v1/entries?id=eq.${entry}`, { jwt: owner.jwt, method: "PATCH", body: { attachments } });
  };
  const photo = async () => {
    const path = `${owner.id}/${randomUUID()}-0.jpg`;
    await upload(owner, path, "photo");
    return { type: "image", url: `editor:${path}` };
  };
  const [first, second, third, fourth] = await Promise.all([photo(), photo(), photo(), photo()]);
  const video = `${owner.id}/${randomUUID()}.mp4`;
  const thumbnail = video.replace(/\.mp4$/, "-thumb.jpg");
  const size = await upload(owner, video, "video");
  await upload(owner, thumbnail, "photo");
  const file = { type: "file", url: video, file: {
    name: "Workshop walkthrough.mp4", path: video, mime: "video/mp4", size,
    kind: "video", thumb_url: `editor:${thumbnail}`
  }};
  await patch(root, [first, second, file]);
  await patch(reply, [third]);
  await patch(one, [fourth]);
  const legacy = await createEntry(request, owner, "Legacy public image");
  await patch(legacy, [{ type: "image", url: "https://example.invalid/storage/v1/object/public/entry-images/older.jpg" }]);
  const denied = await rpc(owner, "multiplayer_create_invitation_114", {
    p_entry_id: legacy, p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  }, 400);
  assert.equal(denied.code, "K1181");

  const single = await invite(one, true);
  assert.equal((await accept(member, single)).entry_id, one);
  assert.deepEqual(await listMedia(member, one), [fourth]);

  const proof = await invite(root, true);
  const emailBody = { ...proof, p_entry_id: root, p_email: `delivered+fixture-118-${tag}@resend.dev`, p_mutation_id: randomUUID() };
  await sendEmail(owner, emailBody);
  assert.equal(await listMedia(member, root), null);
  assert.equal(await listMedia(outsider, root), null);
  assert.equal((await accept(member, proof)).entry_id, root);
  assert.equal((await accept(member, proof)).entry_id, root);
  assert.deepEqual(await listMedia(member, root), [first, second, file]);
  assert.deepEqual(await listMedia(member, reply), [third]);
  assert.equal(await listMedia(outsider, reply), null);
  const activity = await rpc(owner, "multiplayer_activity_inbox");
  assert.equal(activity.filter(row => row.kind === "invite_accepted" && row.entry_id === root).length, 1);
  for (const [path, type] of [[first.url.slice(7), "photo"], [second.url.slice(7), "photo"],
    [third.url.slice(7), "photo"], [video, "video"], [thumbnail, "photo"]]) {
    await verifyDownload?.(member, outsider, path, type);
  }
  log("Single and multiple photos, video metadata and thumbnail, reply media, email, duplicate acceptance, and outsider boundaries passed.");

  const ownerRows = await all(owner, 2);
  const memberRows = await all(member, 2);
  const outsiderRows = await all(outsider, 2);
  assert.equal(new Set(ownerRows.map(row => row.id)).size, ownerRows.length);
  assert(ownerRows.some(row => row.id === old.id));
  assert(!ownerRows.some(row => row.id === hidden));
  assert(memberRows.some(row => row.id === nested));
  assert(memberRows.some(row => row.id === root && row.editor_media?.[2]?.file?.name === file.file.name));
  assert(!memberRows.some(row => row.id === old.id));
  assert(!outsiderRows.some(row => [root, one, reply, nested, old.id].includes(row.id)));
  const rootRow = ownerRows.find(row => row.id === root);
  await rpc(member, "multiplayer_set_hidden", { p_context_id: rootRow.share_context_id, p_hidden: true, p_mutation_id: randomUUID() });
  assert(!(await all(member)).some(row => [root, reply, nested].includes(row.id)));
  const deletedReply = ownerRows.find(row => row.id === nested);
  await rpc(owner, "multiplayer_delete_entry", {
    p_entry_id: nested, p_expected_revision: deletedReply.revision, p_mutation_id: randomUUID()
  });
  assert(!(await all(owner)).some(row => row.id === nested));
  log("Keyset retrieval, old private entries, nested replies, filenames, hidden context, tombstones, and account isolation passed.");
}

async function local() {
  assert.equal(process.argv[2], "--local");
  const sql = (query, params) => execFileSync("psql", [
    "-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538", "-U", "postgres", "-d", "postgres",
    ...Object.entries(params).flatMap(([key, value]) => ["-v", `${key}=${value}`])
  ], { input: query, encoding: "utf8" }).trim();
  await runClient118({
    request: call,
    signIn: login,
    web: token => JSON.parse(sql("select public.multiplayer_web_invitation_114(:'token');", { token })),
    upload(user, path) {
      sql("insert into storage.objects (bucket_id,name,owner_id) values ('entry-files', :'path', :'owner');", { path, owner: user.id });
      return 60;
    },
    async sendEmail(owner, body) {
      const prepare = () => call("/rest/v1/rpc/multiplayer_prepare_invitation_email_114", {
        method: "POST", jwt: owner.jwt, body
      });
      const receipt = await prepare();
      assert(receipt);
      assert.equal(await prepare(), receipt);
      assert.equal(sql("select public.multiplayer_record_invitation_sent_114(:'receipt'::uuid);", { receipt }), "t");
      assert.equal(await prepare(), null);
    },
    expire: root => sql(`update kebab_private.multiplayer_reusable_invitations i
        set expires_at=now() - interval '1 minute' from public.multiplayer_share_contexts c
        where c.id=i.context_id and c.root_entry_id=:'root'::uuid;`, { root })
  });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) await local();
