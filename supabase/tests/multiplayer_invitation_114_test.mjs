import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { once } from "node:events";
import { createServer } from "node:http";
import { fileURLToPath } from "node:url";
import { call, createEntry, login } from "./multiplayer_live_test.mjs";
import { buildPreviewHandler } from "../functions/multiplayer-invitation-preview/handler.mjs";

const opaque = () => randomBytes(32).toString("base64url");

export async function runInvitation114({ request, signIn, send, web, expire, seedMedia, onStage = () => {} }) {
  const tag = randomUUID();
  const address = role => `${role}-114-${tag}@kebab.example`;
  const [owner, primary, other, outsider] = await Promise.all(
    ["avery", "blake", "new", "casey"].map(role => signIn(address(role)))
  );
  const rpc = (user, name, body, status) => request(`/rest/v1/rpc/multiplayer_${name}`, {
    method: "POST", jwt: user?.jwt, body, status
  });
  const readable = async (user, id) =>
    (await request(`/rest/v1/multiplayer_entries_102?id=eq.${id}&select=id`, { jwt: user.jwt })).length === 1;
  onStage("creating an owner-scoped reusable link");
  const root = await createEntry(request, owner, "Synthetic entry for Build 114. https://example.invalid/secret " + "A thought to read. ".repeat(35));
  const privateEntry = await createEntry(request, owner, "Independent private fixture");
  await createEntry(request, owner, "This synthetic reply must stay out of the preview", root);
  const params = { p_entry_id: root, p_opaque_token: opaque(), p_mutation_id: randomUUID() };
  const proof = { p_opaque_token: params.p_opaque_token };
  const expires = await rpc(owner, "create_invitation_114", params);
  assert.equal(await rpc(owner, "create_invitation_114", params), expires);
  assert(Math.abs(Date.parse(expires) - Date.now() - 7 * 86400_000) < 60000);
  await rpc(outsider, "create_invitation_114", { ...params, p_mutation_id: randomUUID() }, 403);
  onStage("preparing synthetic author and media fixtures");
  const mediaProof = await seedMedia?.({ owner, outsider, root, token: proof.p_opaque_token });

  onStage("reusable email and copied link");
  const deliveredToUnregisteredAddress = `delivered+invitation-114-${tag}@resend.dev`;
  await send(owner, { ...params, p_mutation_id: randomUUID(), p_email: deliveredToUnregisteredAddress });

  onStage("read-only teaser, no admission before Accept");
  const preview = await web(proof.p_opaque_token);
  assert(preview.state === "pending" && typeof preview.inviter === "string");
  assert(Array.from(preview.teaser).length <= 281 && preview.teaser.endsWith("…"));
  assert(!/https?:|synthetic reply|example[.]invalid/i.test(preview.teaser));
  assert(!("avatar_path" in preview) && !("entry_id" in preview));
  if (mediaProof) {
    assert(preview.has_attachments && preview.has_avatar);
    await mediaProof.before();
  }
  assert.equal((await web(opaque())).state, "unavailable");
  const native = await rpc(primary, "preview_invitation_114", proof);
  assert(native.state === "pending" && native.teaser === preview.teaser);
  assert.equal(await readable(primary, root), false);
  assert.equal(await readable(other, root), false);
  assert.equal(await readable(outsider, root), false);

  onStage("concurrent acceptance by different accounts and duplicate retries");
  const accept = { ...proof, p_mutation_id: randomUUID() };
  const [first, duplicate, forwarded] = await Promise.all([
    rpc(primary, "accept_invitation_113", accept),
    rpc(primary, "accept_invitation_113", accept),
    rpc(other, "accept_invitation_114", { ...proof, p_mutation_id: randomUUID() })
  ]);
  assert(first.state === "accepted" && first.entry_id === root && duplicate.entry_id === root && forwarded.entry_id === root);
  assert.equal(await readable(primary, root), true);
  assert.equal(await readable(other, root), true);
  assert.equal(await readable(outsider, root), false);
  assert.equal(await readable(primary, privateEntry), false);
  const activity = await rpc(owner, "activity_inbox", {});
  const membershipEvents = activity.filter(row => row.entry_id === root &&
    ["invite_accepted", "member_joined"].includes(row.kind));
  assert.equal(membershipEvents.length, 2);
  assert((await rpc(primary, "get_feed_page", {})).some(row => row.id === root));
  await mediaProof?.after(primary);

  if (expire) {
    onStage("expiry preserves existing members and blocks new claims");
    await expire(root);
    assert.equal((await web(proof.p_opaque_token)).state, "expired");
    assert.equal((await rpc(outsider, "accept_invitation_114", { ...proof, p_mutation_id: randomUUID() })).state, "expired");
    assert.equal((await rpc(primary, "accept_invitation_113", accept)).state, "accepted");
    assert.equal(await readable(other, root), true);
    assert.equal(await readable(outsider, root), false);
  }

  return { root };
}

// The one-time QA session and invitation stay on a loopback bridge.
export async function runNativeInvitation114({ request, signIn, origin, publishable }) {
  const tag = randomUUID();
  const [sender, recipient] = await Promise.all(
    ["avery", "blake"].map(name => signIn(`${name}-native-114-${tag}@kebab.example`))
  );
  const title = "Hosted Build 114 invitation fixture";
  const root = await createEntry(request, sender, title);
  const token = opaque();
  await request("/rest/v1/rpc/multiplayer_create_invitation_114", {
    method: "POST", jwt: sender.jwt,
    body: { p_entry_id: root, p_opaque_token: token, p_mutation_id: randomUUID() }
  });
  const result = await request("/auth/v1/admin/generate_link", {
    admin: true, method: "POST", body: { type: "magiclink", email: recipient.email }
  });
  let otp = result.email_otp ?? result.properties?.email_otp;
  assert(typeof otp === "string" && /^\d{6}$/.test(otp));
  let finish;
  let timeout;
  const completed = new Promise((resolve, reject) => {
    finish = resolve;
    timeout = setTimeout(() => reject(new Error("Hosted native invitation timed out")), 180_000);
  });
  const server = createServer((req, res) => {
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("Referrer-Policy", "no-referrer");
    if (req.method === "GET" && req.url === "/session" && otp) {
      res.setHeader("Content-Type", "application/json");
      res.end(JSON.stringify({ email: recipient.email, otp, origin, publishable }));
      otp = undefined;
    } else if (req.method === "GET" && req.url === "/invitation") {
      res.setHeader("Content-Type", "text/html; charset=utf-8");
      res.end(`<!doctype html><meta name="viewport" content="width=device-width"><a href="https://guser4579.github.io/kebab/#${token}">Open hosted invitation</a>`);
    } else if (req.method === "POST" && req.url === "/finish") {
      res.end("OK");
      finish();
    } else {
      res.writeHead(404).end();
    }
  });
  try {
    server.listen(55565, "127.0.0.1");
    await once(server, "listening");
    console.log("Hosted native invitation fixtures ready.");
    await completed;
    const rows = await request(`/rest/v1/multiplayer_entries_102?id=eq.${root}&select=id`, { jwt: recipient.jwt });
    assert(rows.length === 1 && rows[0].id === root);
    const activity = await request("/rest/v1/rpc/multiplayer_activity_inbox", { jwt: sender.jwt, method: "POST", body: {} });
    assert.equal(activity.filter(row => row.kind === "invite_accepted" && row.entry_id === root).length, 1);
    console.log("Native acceptance opened the canonical hosted entry and emitted one acceptance event.");
  } finally {
    clearTimeout(timeout);
    server.close();
    server.closeAllConnections();
  }
}

async function local() {
  assert.equal(process.argv[2], "--local");
  const port = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55540);
  const sql = (query, value) => {
    assert(/^[a-z0-9_-]+$/i.test(value));
    try {
      return execFileSync("psql", [
        "-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", String(port - 2), "-U", "postgres"
      ], { input: `\\set fixture ${value}\n${query}`, encoding: "utf8", stdio: ["pipe", "pipe", "pipe"] }).trim();
    } catch {
      throw new Error("Local fixture query failed");
    }
  };
  const handler = buildPreviewHandler({
    lookup: token => JSON.parse(sql("select public.multiplayer_web_invitation_114(:'fixture');", token)),
    fetchAvatar: () => null
  });
  await runInvitation114({
    request: call, signIn: login, onStage: value => console.log(value),
    async web(token) {
      const response = await handler(new Request("http://localhost/fixture", {
        method: "POST", body: JSON.stringify({ token })
      }));
      assert.equal(response.status, 200);
      return response.json();
    },
    async send(owner, body) {
      const prepare = () => call("/rest/v1/rpc/multiplayer_prepare_invitation_email_114", {
        method: "POST", jwt: owner.jwt, body
      });
      const receipt = await prepare();
      assert(typeof receipt === "string");
      assert.equal(await prepare(), receipt);
      assert.equal(sql("select public.multiplayer_record_invitation_sent_114(:'fixture');", receipt), "t");
      assert.equal(await prepare(), null);
    },
    expire: root => sql(`update kebab_private.multiplayer_reusable_invitations i
      set expires_at = now() - interval '1 minute'
      from public.multiplayer_share_contexts c where c.id = i.context_id and c.root_entry_id = :'fixture'::uuid;`, root)
  });
  console.log("Build 114 reusable invitation contract passed.");
}

if (process.argv[1] === fileURLToPath(import.meta.url)) await local();
