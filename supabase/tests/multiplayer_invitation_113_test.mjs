import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";
import { buildShareEmailHandler, inviteEmail } from "../functions/multiplayer-share-email/handler.mjs";

export async function runInvitation113({
  request, signIn, newEmail, memberEmail, send, expire, verifyMedia, verifyAvatar, onStage = () => {}
}) {
  const rpc = (user, name, body = {}, status) => request(`/rest/v1/rpc/multiplayer_${name}`, {
    jwt: user?.jwt, method: "POST", body, status
  });
  const tag = randomUUID();
  const owner = await signIn(`avery-113-${tag}@kebab.example`);
  const member = await signIn(memberEmail ?? `blake-113-${tag}@kebab.example`);
  const outsider = await signIn(`casey-113-${tag}@kebab.example`);
  const root = await createEntry(request, owner, "Synthetic invitation test");
  const parent = await createEntry(request, owner, "Existing reply fixture", root);
  const privateEntry = await createEntry(request, owner, "Independent private entry fixture");
  const makeInvite = (entry, email = null) => ({
    p_entry_id: entry, p_email: email,
    p_opaque_token: randomBytes(32).toString("base64url"), p_mutation_id: randomUUID()
  });
  const proof = ({ p_opaque_token }) => ({ p_opaque_token });
  const visible = (user, id) => request(`/rest/v1/entries?id=eq.${id}&select=id,share_context_id`, { jwt: user.jwt });

  onStage("read-only preview and recipient-bound delivery");
  const bound = makeInvite(root, member.email);
  if (send) await send(owner, bound);
  else await rpc(owner, "create_invitation_113", bound);
  const inviteID = await rpc(owner, "create_invitation_113", bound);
  assert.equal(await rpc(owner, "create_invitation_113", bound), inviteID);
  await rpc(outsider, "create_invitation_113", makeInvite(root), 403);
  await rpc(null, "preview_invitation_113", proof(bound), 401);
  const preview = await rpc(member, "preview_invitation_113", proof(bound));
  assert.equal(preview.state, "pending");
  assert.equal(typeof preview.inviter, "string");
  assert(!("entry_id" in preview) && !("attachments" in preview) && !("avatar_path" in preview));
  assert.deepEqual(await rpc(outsider, "preview_invitation_113", proof(bound)), { state: "unavailable" });
  assert.deepEqual(await rpc(outsider, "preview_invitation_113", { p_invite_id: inviteID }), { state: "unavailable" });
  assert.deepEqual(await rpc(member, "preview_invitation_113", { p_opaque_token: "invalid" }), { state: "unavailable" });
  assert.deepEqual(await rpc(outsider, "accept_invitation_113", {
    ...proof(bound), p_mutation_id: randomUUID()
  }), { state: "unavailable" });
  // Not Now is a dismissal; opening or refreshing the preview is read-only.
  assert.equal((await rpc(member, "preview_invitation_113", proof(bound))).state, "pending");
  assert.deepEqual(await visible(member, root), []);
  assert.deepEqual(await rpc(member, "activity_with_identity"), []);
  await verifyAvatar?.({ owner, member, outsider, proof: proof(bound) });

  onStage("concurrent acceptance, canonical thread and activity");
  const accept = { ...proof(bound), p_mutation_id: randomUUID() };
  for (const result of await Promise.all([
    rpc(member, "accept_invitation_113", accept),
    rpc(member, "accept_invitation_113", accept),
    rpc(member, "accept_invitation_113", { ...accept, p_mutation_id: randomUUID() })
  ])) assert.deepEqual(result, { state: "accepted", entry_id: root });
  const [shared] = await visible(member, root);
  assert.equal(shared.id, root);
  assert((await rpc(member, "feed_page_with_identity")).some(row => row.id === root));
  assert.equal((await visible(member, parent)).length, 1);
  assert.deepEqual(await visible(member, privateEntry), []);
  assert.deepEqual(await visible(outsider, root), []);
  const acceptedEvents = (await rpc(member, "activity_with_identity")).filter(
    row => row.kind === "invite_accepted" && row.entry_id === root
  );
  assert.equal(acceptedEvents.length, 1);
  const reply = randomUUID();
  await rpc(member, "append_reply", {
    p_context_id: shared.share_context_id, p_entry_id: reply, p_parent_id: parent,
    p_content: "Fixture reply", p_mutation_id: reply
  });
  assert((await rpc(owner, "activity_with_identity")).some(row => row.kind === "reply_added" && row.entry_id === reply));
  await rpc(member, "update_entry", {
    p_entry_id: root, p_content: "Rejected fixture edit", p_expected_revision: 2, p_mutation_id: randomUUID()
  }, 403);
  await rpc(member, "resurface_102", { p_entry_id: root, p_mutation_id: randomUUID() });
  const revokedMedia = await verifyMedia?.({ author: owner, member, outsider, root });

  onStage("revocation invalidates a claimed invitation");
  const revoke = { p_invite_id: inviteID, p_mutation_id: randomUUID() };
  assert.equal(await rpc(owner, "revoke_invitation_113", revoke), true);
  assert.equal(await rpc(owner, "revoke_invitation_113", revoke), true);
  assert.deepEqual(await rpc(member, "accept_invitation_113", accept), { state: "revoked" });
  assert.deepEqual(await visible(member, root), []);
  assert.deepEqual(await visible(member, reply), []);
  assert(!(await rpc(member, "activity_with_identity")).some(row => row.entry_id === root));
  await revokedMedia?.();

  onStage("fresh signup restores an email-bound invitation");
  const secondRoot = await createEntry(request, owner, "Fresh signup fixture");
  const second = makeInvite(secondRoot, newEmail);
  if (send) await send(owner, second);
  else await rpc(owner, "create_invitation_113", second);
  const secondID = await rpc(owner, "create_invitation_113", second);
  const newcomer = await signIn(newEmail);
  if (send) {
    const list = await rpc(newcomer, "pending_invitations_113");
    assert(list.some(offer => offer.id === secondID));
  }
  assert(!(await rpc(outsider, "pending_invitations_113")).some(offer => offer.id === secondID));
  assert.deepEqual(await visible(newcomer, secondRoot), []);
  assert.equal((await rpc(newcomer, "preview_invitation_113", { p_invite_id: secondID })).state, "pending");
  const joined = await rpc(newcomer, "accept_invitation_113", {
    p_invite_id: secondID, p_mutation_id: randomUUID()
  });
  assert.deepEqual(joined, { state: "accepted", entry_id: secondRoot });

  onStage("one-time copied links and existing grants");
  const copy = makeInvite(secondRoot);
  const copyID = await rpc(owner, "create_invitation_113", copy);
  assert.deepEqual(await rpc(outsider, "preview_invitation_113", { p_invite_id: copyID }), { state: "unavailable" });
  const claimant = { ...proof(copy), p_mutation_id: randomUUID() };
  assert.deepEqual(await rpc(newcomer, "accept_invitation_113", claimant), { state: "accepted", entry_id: secondRoot });
  assert.deepEqual(await rpc(outsider, "preview_invitation_113", proof(copy)), { state: "unavailable" });
  await rpc(owner, "revoke_invitation_113", { p_invite_id: copyID, p_mutation_id: randomUUID() });
  assert.equal((await visible(newcomer, secondRoot)).length, 1);
  const withdrawn = makeInvite(secondRoot);
  const withdrawnID = await rpc(owner, "create_invitation_113", withdrawn);
  await rpc(owner, "revoke_invitation_113", { p_invite_id: withdrawnID, p_mutation_id: randomUUID() });
  assert.deepEqual(await rpc(member, "preview_invitation_113", proof(withdrawn)), { state: "revoked" });
  if (expire) {
    const timed = makeInvite(secondRoot, member.email);
    const timedID = await rpc(owner, "create_invitation_113", timed);
    await expire(timedID);
    assert.deepEqual(await rpc(member, "preview_invitation_113", proof(timed)), { state: "expired" });
    assert.deepEqual(await rpc(member, "accept_invitation_113", {
      ...proof(timed), p_mutation_id: randomUUID()
    }), { state: "expired" });
  }
  console.log("Invitation preview, participant isolation, duplicate accept, reply activity, signup recovery and revocation passed.");
}

async function local() {
  assert.equal(process.argv[2], "--local");
  const port = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
  const sql = (query, values) => execFileSync("psql", [
    "-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", String(port - 2), "-U", "postgres", "-d", "postgres",
    ...Object.entries(values).flatMap(([key, value]) => ["-v", `${key}=${value}`])
  ], { input: query, encoding: "utf8" });
  let deliveries = 0;
  const send = async (author, body) => {
    const handler = buildShareEmailHandler({
      async prepare(auth, payload, invitation) {
        assert(invitation);
        return { id: await call("/rest/v1/rpc/multiplayer_prepare_invitation_email_113", {
          method: "POST", jwt: author.jwt, body: payload
        }) };
      },
      async deliver({ opaqueToken, email, invitation }) {
        const note = inviteEmail({ opaqueToken, email, invitation,
          from: "test@example.invalid", inviteURL: "https://guser4579.github.io/kebab/" });
        assert(note.text.includes("Accept in Kebab"));
        assert(note.text.includes(opaqueToken));
        assert(!note.text.includes("Synthetic invitation test"));
        deliveries++;
      },
      async record(id) {
        sql("select public.multiplayer_record_invitation_sent_113(:'id'::uuid);", { id });
      }
    });
    for (let i = 0; i < 2; i++) {
      const response = await handler(new Request("http://localhost/fixture", {
        method: "POST", headers: { Authorization: `Bearer ${author.jwt}` },
        body: JSON.stringify({ ...body, invitation: 113 })
      }));
      assert.equal(response.status, 200);
    }
  };
  await runInvitation113({ request: call, signIn: login, send,
    newEmail: `new-113-${randomUUID()}@kebab.example`,
    expire: id => sql(`update kebab_private.multiplayer_entry_invitations
      set expires_at = now() - interval '1 minute' where id = :'id'::uuid;`, { id }),
    onStage: value => console.log(value)
  });
  assert.equal(deliveries, 2);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) await local();
