import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";

export async function runLegacyInvitation119({ request, signIn, upload, copy, canRead, preview, sendEmail }) {
  const tag = randomUUID();
  const [owner, first, second, outsider] = await Promise.all(["avery", "blake", "casey", "drew"].map(
    name => signIn(`${name}-119-${tag}@kebab.example`)
  ));
  const rpc = (user, name, body = {}, status) => request(`/rest/v1/rpc/${name}`, {
    method: "POST", jwt: user?.jwt, body, status
  });
  const patch = (id, attachments) => request(`/rest/v1/entries?id=eq.${id}`, {
    method: "PATCH", jwt: owner.jwt, body: { attachments }
  });
  const plan = (user, id, status) => rpc(user, "multiplayer_invitation_image_copies_119", { p_entry_id: id }, status);
  const media = (user, id) => rpc(user, "kebab_editor_media_107", { p_entry_id: id });
  const newPhoto = async (user = owner) => {
    const path = `${user.id}/${randomUUID()}-0.jpg`;
    await upload(user, "entry-images", path);
    return path;
  };
  const image = path => ({ type: "image", url: path });

  const root = await createEntry(request, owner, "## Legacy research notebook\n\n- [ ] Inspect the scan");
  const comment = await createEntry(request, owner, "Comment with a legacy photo", root);
  const reply = randomUUID();
  await request("/rest/v1/entries", { method: "POST", jwt: owner.jwt, body: {
    id: reply, user_id: owner.id, parent_id: comment, root_id: root, depth: 2, content: "Reply with a document"
  }});
  const [firstPhoto, secondPhoto, commentPhoto] = await Promise.all([newPhoto(), newPhoto(), newPhoto()]);
  const file = `${owner.id}/${randomUUID()}.mp4`;
  const thumb = file.replace(".mp4", "-thumb.jpg");
  await upload(owner, "entry-images", thumb);
  const bytes = await upload(owner, "entry-files", file, "video");
  await patch(root, [image(firstPhoto), image(`https://bjhyaqjimicxtgulvnrl.supabase.co/storage/v1/object/public/entry-images/${secondPhoto}`)]);
  await patch(comment, [image(commentPhoto)]);
  await patch(reply, [{ type: "file", url: file, file: {
    path: file, name: "Legacy video.mp4", mime: "video/mp4", size: bytes, kind: "video", thumb_url: thumb
  }}]);
  const proof = { p_opaque_token: randomBytes(32).toString("base64url") };
  const args = { ...proof, p_entry_id: root, p_mutation_id: randomUUID() };
  const legacyError = await rpc(owner, "multiplayer_create_invitation_114", args, 400);
  assert.equal(legacyError.code, "K1181");
  await plan(outsider, root, 403);
  await plan(null, root, 401);
  const copies = await plan(owner, root);
  assert.deepEqual(new Set(copies.map(row => row.source_key)), new Set([firstPhoto, secondPhoto, commentPhoto, thumb]));
  assert.deepEqual(await plan(owner, root), copies);
  assert.equal((await rpc(owner, "multiplayer_create_invitation_media_119", args, 400)).code, "K1182");
  for (const { source_key, private_key } of copies) {
    assert(!(await canRead(first, "entry-files", private_key)));
    await copy(owner, source_key, private_key);
    assert(!(await canRead(outsider, "entry-files", private_key)));
  }

  const expiry = await rpc(owner, "multiplayer_create_invitation_media_119", args);
  assert.equal(await rpc(owner, "multiplayer_create_invitation_media_119", args), expiry);
  assert.equal(await rpc(owner, "multiplayer_create_invitation_114", args), expiry);
  assert.deepEqual(await plan(owner, root), []);
  const landing = await preview(proof.p_opaque_token);
  assert.equal(landing.state, "pending");
  assert.equal(landing.has_attachments, true);
  assert(!JSON.stringify(landing).includes(owner.id));
  assert(!JSON.stringify(landing).includes("entry-images"));
  assert(!("attachments" in landing));
  await sendEmail(owner, { ...args, p_mutation_id: randomUUID(), p_email: `delivered+fixture-119-${tag}@resend.dev` });
  assert.equal(await media(first, root), null);
  assert.equal(await media(second, comment), null);

  for (const recipient of [first, second]) {
    const accepted = await rpc(recipient, "multiplayer_accept_invitation_114", { ...proof, p_mutation_id: randomUUID() });
    assert.equal(accepted.entry_id, root);
    assert.equal((await media(recipient, root)).length, 2);
    assert.equal((await media(recipient, comment)).length, 1);
    assert.equal((await media(recipient, reply))[0].file.thumb_url, `editor:${thumb}`);
    for (const { private_key } of copies) {
      assert(await canRead(recipient, "entry-files", private_key, "photo"));
    }
  }
  assert.equal(await media(outsider, root), null);
  for (const { source_key, private_key } of copies) {
    assert(await canRead(owner, "entry-images", source_key, "photo"));
    assert(!(await canRead(outsider, "entry-files", private_key)));
  }

  const foreign = await newPhoto(outsider);
  const denied = await createEntry(request, owner, "Foreign legacy media");
  await patch(denied, [image(foreign)]);
  assert.deepEqual(await plan(owner, denied), []);
  assert.equal((await rpc(owner, "multiplayer_create_invitation_media_119", {
    p_entry_id: denied, p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  }, 400)).code, "K1181");
  console.log("Legacy share passed for four accounts, root and nested media, missing-copy rollback, replay, preview redaction, email, reusable acceptance, and foreign-object denial.");
}

async function local() {
  assert.equal(process.argv[2], "--local");
  const sql = (query, params) => execFileSync("psql", [
    "-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538", "-U", "postgres", "-d", "postgres",
    ...Object.entries(params).flatMap(([key, value]) => ["-v", `${key}=${value}`])
  ], { input: query, encoding: "utf8" }).trim();
  await runLegacyInvitation119({
    request: call,
    signIn: login,
    upload(user, bucket, path, kind = "photo") {
      sql(`insert into storage.objects (bucket_id, name, owner_id, metadata)
        values (:'bucket', :'path', :'owner', jsonb_build_object('size', 128, 'eTag', :'path', 'mimetype', :'mime'));`,
      { bucket, path, owner: user.id, mime: kind === "photo" ? "image/jpeg" : "video/mp4" });
      return 128;
    },
    copy(user, source, destination) {
      sql(`insert into storage.objects (bucket_id,name,owner_id,metadata)
        select 'entry-files', :'destination', :'owner', metadata from storage.objects
        where bucket_id='entry-images' and name=:'source' and owner_id=:'owner';`, { source, destination, owner: user.id });
    },
    canRead(user, bucket, path) {
      return sql(`select set_config('request.jwt.claim.sub', :'owner', false);
        set role authenticated;
        select exists (select 1 from storage.objects where bucket_id=:'bucket' and name=:'path');`,
      { bucket, path, owner: user.id }).endsWith("t");
    },
    preview: token => JSON.parse(sql("select public.multiplayer_web_invitation_114(:'token');", { token })),
    async sendEmail(user, body) {
      const receipt = await call("/rest/v1/rpc/multiplayer_prepare_invitation_email_114", { method: "POST", jwt: user.jwt, body });
      assert(receipt);
      assert.equal(sql("select public.multiplayer_record_invitation_sent_114(:'receipt'::uuid);", { receipt }), "t");
    }
  });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) await local();
