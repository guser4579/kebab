import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { createEntry } from "./multiplayer_live_test.mjs";

export async function runClient101Contract({ request, createRecipient, owner, collaborator, outsider, email, verifyReceipt }) {
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/multiplayer_${name}`, { jwt: user?.jwt, method: "POST", body, status });
  const send = (user, body, status) =>
    request("/functions/v1/multiplayer-share-email", { jwt: user?.jwt, method: "POST", body, status });
  const entry = (user, id) => request(
    `/rest/v1/multiplayer_entries_with_identity?id=eq.${id}&select=id,identity`, { jwt: user.jwt }
  );
  const shareParameters = (id, address) => ({
    p_entry_id: id, p_email: address, p_mutation_id: randomUUID(),
    p_opaque_token: randomBytes(32).toString("base64url")
  });

  const older = await createEntry(request, owner, "Client 101 older private entry");
  const root = await createEntry(request, owner, "Client 101 email invitation");
  const ownerName = (await entry(owner, root))[0].identity.author.name;
  assert.equal((await entry(collaborator, root)).length, 0);
  const first = await rpc(owner, "feed_page_with_identity", { p_limit: 1 });
  assert.equal(first[0].id, root);
  assert.equal(first[0].identity.author.name, ownerName);
  const next = await rpc(owner, "feed_page_with_identity", {
    p_limit: 1, p_before_order_at: first[0].feed_order_at, p_before_id: first[0].id
  });
  assert.equal(next[0].id, older);
  assert.equal(next[0].identity.author.name, ownerName);

  const registered = shareParameters(root, collaborator.email);
  const onboarding = shareParameters(root, email);
  await send(null, onboarding, 401);
  await send(outsider, onboarding, 403);
  const direct = await send(owner, registered, 200);
  assert.deepEqual(direct, { accepted: true });
  assert.deepEqual(await send(owner, registered, 200), direct);
  assert.equal((await entry(collaborator, root))[0].identity.sharer.name, ownerName);

  const destination = await send(owner, onboarding, 200);
  assert.deepEqual(destination, direct);
  assert.deepEqual(await send(owner, onboarding, 200), direct);
  assert.equal(await rpc(owner, "prepare_email_share", onboarding), null);
  await rpc(owner, "record_email_share_sent", { p_link_id: randomUUID() }, 403);
  await verifyReceipt?.(onboarding);
  await rpc(outsider, "claim_onboarding", {
    p_opaque_token: onboarding.p_opaque_token, p_mutation_id: randomUUID()
  }, 403);
  assert.equal((await entry(outsider, root)).length, 0);
  const newcomer = await createRecipient(email);
  assert.equal(await rpc(newcomer, "claim_onboarding", {
    p_opaque_token: onboarding.p_opaque_token, p_mutation_id: randomUUID()
  }), root);
  const newcomerFeed = await rpc(newcomer, "feed_page_with_identity");
  assert.equal(newcomerFeed.find(row => row.id === root).identity.author.name, ownerName);
  const access = await rpc(newcomer, "feed_visibility_with_identity", { p_entry_ids: [root, older] });
  assert.equal(access.find(row => row.id === root).identity.sharer.name, ownerName);
  assert.equal(access.some(row => row.id === older), false);
  const refreshedName = "Avery Refreshed";
  const update = await request(`/rest/v1/profiles?id=eq.${owner.id}`, {
    jwt: owner.jwt, method: "PATCH", body: { display_name: refreshedName }
  });
  assert.equal(update[0]?.display_name, refreshedName);
  const refreshed = await rpc(newcomer, "feed_visibility_with_identity", { p_entry_ids: [root] });
  assert.equal(refreshed[0].identity.author.name, refreshedName);
  assert.equal((await entry(collaborator, root))[0].identity.sharer.name, refreshedName);
  return { root, newcomer };
}
