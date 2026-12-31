import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { createEntry } from "./multiplayer_live_test.mjs";

export async function runRetrieval141({ request, signIn, observeShare, onStage }) {
  const tag = randomUUID();
  const [author, member, outsider] = await Promise.all(["owner", "member", "outside"].map(
    role => signIn(role + "-retrieval-141-" + tag + "@kebab.example")
  ));
  const rpc = (user, name, body = {}) => request("/rest/v1/rpc/multiplayer_" + name, {
    method: "POST", jwt: user.jwt, body
  });
  async function search(user) {
    const results = [];
    let cursor = null;
    for (;;) {
      const batch = await rpc(user, "search_page_118", { p_limit: 2, p_before_id: cursor });
      if (!batch.length) break;
      const next = batch.at(-1).id;
      assert(!cursor || next < cursor, "Archive cursor must advance");
      results.push(...batch);
      cursor = next;
      assert(results.length < 100, "Fixture archive exceeded its bounded size");
    }
    assert.equal(results.length, new Set(results.map(row => row.id)).size);
    return new Map(results.map(row => [row.id, row]));
  }

  onStage("seeding isolated retrieval and access fixtures");
  const [privateRow] = await request("/rest/v1/entries", {
    method: "POST", jwt: author.jwt, body: {
      user_id: author.id, created_at: "2019-02-01T00:00:00Z", content: "Historical private retrieval fixture"
    }
  });
  const root = await createEntry(request, author, "Shared source parent");
  const grant = await rpc(author, "share_with_email", {
    p_entry_id: root, p_email: member.email, p_mutation_id: randomUUID(),
    p_opaque_token: randomBytes(32).toString("base64url")
  });
  const note = randomUUID();
  const verifySignal = observeShare ? await observeShare({ recipient: member, outsider, subjectID: note }) : undefined;
  await rpc(author, "append_reply", {
    p_entry_id: note, p_context_id: grant.context_id, p_parent_id: root, p_mutation_id: note,
    p_content: "Exact reference in an authorized comment"
  });
  if (verifySignal) await verifySignal();

  onStage("checking archive paging and exact reply and participant scope");
  const [owned, shared, excluded] = await Promise.all([search(author), search(member), search(outsider)]);
  assert(owned.has(privateRow.id));
  assert(!shared.has(privateRow.id));
  assert.equal(shared.get(note).root_id, root);
  assert(shared.has(root));
  assert(!excluded.has(root) && !excluded.has(note));
  const roster = await rpc(author, "entry_people_130", { p_entry_id: root });
  assert(roster.some(person => person.person_id === member.id), "Roster includes a participant who has not replied");
  assert.equal(await rpc(outsider, "entry_people_130", { p_entry_id: root }), null);
  const exact = await request("/rest/v1/multiplayer_entries_102?id=eq." + note, { jwt: member.jwt });
  assert.equal(exact[0].id, note);

  onStage("checking revoked archive and exact targets");
  await rpc(author, "revoke_member", {
    p_context_id: grant.context_id, p_user_id: member.id, p_mutation_id: randomUUID()
  });
  const revoked = await search(member);
  assert(!revoked.has(root) && !revoked.has(note));
  assert.equal((await request("/rest/v1/multiplayer_entries_102?id=eq." + note, { jwt: member.jwt })).length, 0);
  assert.equal(await rpc(member, "entry_people_130", { p_entry_id: root }), null);
  assert((await search(author)).has(note));
  console.log("Authorized keyset corpus, exact comment, silent participant, and post-revoke isolation passed.");
}
