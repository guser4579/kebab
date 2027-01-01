import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { setTimeout as wait } from "node:timers/promises";
import { readFile } from "node:fs/promises";
import { join as joinPath } from "node:path";
import { createEntry, runMultiplayerContract } from "./multiplayer_live_test.mjs";
import { runClient102 } from "./multiplayer_client_102_test.mjs";
import { runClient101Contract } from "./multiplayer_client_101_test.mjs";
import { runClient100Contract } from "./multiplayer_client_100_test.mjs";
import { runClient99Contract } from "./multiplayer_client_99_test.mjs";
import { runInvitation114, runNativeInvitation114 } from "./multiplayer_invitation_114_test.mjs";
import { runInvitation113 } from "./multiplayer_invitation_113_test.mjs";
import { runClient118 } from "./multiplayer_client_118_test.mjs";
import { runRetrieval141 } from "./retrieval_141_hosted.mjs";
import { runLegacyInvitation119 } from "./multiplayer_legacy_invitation_119_test.mjs";
import { runHostedFocus } from "./multiplayer_focused_thread_hosted.mjs";
import { runActivityAuthorizationGate } from "./multiplayer_activity_authorization_test.mjs";
import { runActivityCenterContract } from "./multiplayer_activity_center_test.mjs";
import { runReactionsActivity127, runReactionsNative127 } from "./reactions_activity_127_test.mjs";

import { runSharedFeedActivity130 } from "./shared_feed_activity_130_test.mjs";
import { runShareLinkActivity136 } from "./share_link_activity_136_test.mjs";
import { runAppIconBadge137 } from "./app_icon_badge_137_test.mjs";
import { runReminderActivity128 } from "./reminder_activity_128_test.mjs";
import { runReliability146 } from "./reminder_feed_and_private_root_146.mjs";
import { verifyDeviceRefinement147 } from "./device_refinement_147.mjs";

const project = "bjhyaqjimicxtgulvnrl";
const origin = `https://${project}.supabase.co`;
const fixtureTag = randomUUID();
const accounts = [];
const sockets = new Set();
const checkRealtime = !process.argv.includes("--skip-realtime");
const checkClient102 = process.argv.includes("--client-102");
const checkClient101 = checkClient102 || process.argv.includes("--client-101");
const checkClient100 = checkClient101 || process.argv.includes("--client-100");
const checkClient99 = checkClient100 || process.argv.includes("--client-99");

if (process.argv[2] !== project || process.argv[3] !== "--create-and-clean-up-fixtures") {
  throw new Error("Pass the production project ref and --create-and-clean-up-fixtures.");
}

async function getProjectKeys() {
  const token = process.env.SUPABASE_ACCESS_TOKEN ?? execFileSync(
    "/usr/bin/security",
    ["find-generic-password", "-s", "Supabase CLI", "-w"],
    { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }
  ).trim();
  const response = await fetch(`https://api.supabase.com/v1/projects/${project}/api-keys?reveal=true`, {
    headers: { Authorization: `Bearer ${token}` },
    signal: AbortSignal.timeout(20_000)
  });
  if (!response.ok) throw new Error(`Project key access returned HTTP ${response.status}.`);
  const keys = await response.json();
  const publishable = keys.find((item) => item.type === "publishable")?.api_key;
  const service = keys.find((item) => item.type === "legacy" && item.name === "service_role")?.api_key;
  if (!publishable || !service) throw new Error("Required existing project keys are unavailable.");
  return { publishable, service };
}

const keys = await getProjectKeys();
let stage = "asserting the deployed API is ready";

async function request(path, { jwt, method = "GET", body, status, admin = false } = {}) {
  const headers = {
    apikey: admin ? keys.service : keys.publishable,
    "Content-Type": "application/json",
    Prefer: "return=representation"
  };
  if (admin || jwt) headers.Authorization = `Bearer ${admin ? keys.service : jwt}`;
  const response = await fetch(origin + path, {
    method, headers, body: body === undefined ? undefined : JSON.stringify(body),
    redirect: "error", signal: AbortSignal.timeout(20_000)
  });
  const text = await response.text();
  const result = text && response.headers.get("content-type")?.includes("json") ? JSON.parse(text) : null;
  const successful = status === undefined ? response.ok : response.status === status;
  if (!successful) {
    const code = String(result?.code ?? result?.error_code ?? "");
    throw new Error(`Unexpected HTTP ${response.status}${/^[A-Z0-9_]{3,32}$/i.test(code) ? ` (${code})` : ""}.`);
  }
  return result;
}

async function signIn(email) {
  const password = randomBytes(32).toString("base64url") + "aA9!";
  const created = await request("/auth/v1/admin/users", {
    method: "POST", admin: true, body: {
      email, password, email_confirm: true, user_metadata: { kebab_multiplayer_fixture: fixtureTag }
    }
  });
  assert.match(created.id, /^[a-f0-9-]{36}$/);
  const account = { id: created.id, email, jwt: null, softRetired: false };
  accounts.push(account);
  const session = await request("/auth/v1/token?grant_type=password", { method: "POST", body: { email, password } });
  assert.equal(session.user.id, account.id);
  assert(session.access_token);
  account.jwt = session.access_token;
  return account;
}

function endpoint(user, name, parameters, body) {
  const url = new URL(`${origin}/functions/v1/multiplayer-media/${name}`);
  for (const [key, value] of Object.entries(parameters)) url.searchParams.set(key, value);
  const headers = { apikey: keys.publishable, Authorization: `Bearer ${user.jwt}` };
  if (body) headers["Content-Type"] = "text/plain";
  return fetch(url, { method: "POST", headers, body, redirect: "error", signal: AbortSignal.timeout(20_000) });
}

async function expectStatus(response, status) {
  if (response.status === status) return;
  const body = await response.json().catch(() => ({}));
  const code = String(body?.code ?? body?.error ?? "");
  throw new Error(`Unexpected HTTP ${response.status}${/^[a-z0-9_]{3,40}$/i.test(code) ? ` (${code})` : ""}.`);
}

async function retire(user) {
  const response = await endpoint(user, "account-deletion", { mutation_id: randomUUID() });
  if (!response.ok) throw new Error(`Unexpected HTTP ${response.status}.`);
  const { retired } = await response.json();
  assert.equal(retired, true);
  user.softRetired = true;
  const disabled = await request(`/auth/v1/admin/users/${user.id}`, { admin: true });
  assert(typeof disabled.deleted_at === "string");
}

async function verifyMedia({ author, member, outsider, root }) {
  stage = "private media upload, membership-scoped signing, and byte verification";
  const attachment = randomUUID();
  const bytes = Buffer.from("Synthetic hosted multiplayer media fixture");
  const intent = await request("/rest/v1/rpc/multiplayer_begin_media_upload", {
    jwt: author.jwt, method: "POST", body: {
      p_entry_id: root, p_attachment_id: attachment, p_mime_type: "text/plain",
      p_byte_size: bytes.length, p_mutation_id: randomUUID()
    }
  });
  const parameters = { upload_id: intent.upload_id, mutation_id: randomUUID() };
  stage = "rejecting a private media upload from an outsider";
  await expectStatus(await endpoint(outsider, "upload", parameters, bytes), 404);
  stage = "uploading private media and replaying the committed upload";
  for (let attempt = 0; attempt < 2; attempt++) {
    const uploaded = await endpoint(author, "upload", parameters, bytes);
    await expectStatus(uploaded, 200);
    assert.deepEqual(await uploaded.json(), { attachment_id: attachment });
  }
  const media = await request("/rest/v1/rpc/multiplayer_list_media", {
    jwt: member.jwt, method: "POST", body: { p_entry_id: root }
  });
  assert.deepEqual(media, [{ attachment_id: attachment, mime_type: "text/plain", byte_size: bytes.length }]);
  const download = { attachment_id: attachment };
  stage = "membership-scoped signed media URLs";
  await expectStatus(await endpoint(outsider, "download", download), 404);
  const authorized = await endpoint(member, "download", download);
  await expectStatus(authorized, 200);
  const signed = await authorized.json();
  stage = "checking the signed media URL origin and lifetime";
  assert.equal(signed.expires_in, 60);
  assert.equal(new URL(signed.url).origin, origin);
  stage = "checking signed media download bytes";
  const object = await fetch(signed.url, { signal: AbortSignal.timeout(15_000) });
  await expectStatus(object, 200);
  const received = Buffer.from(await object.arrayBuffer());
  if (!received.equals(bytes)) {
    console.error(`Signed download byte count for the synthetic fixture: expected ${bytes.length}, received ${received.length}.`);
    throw new Error("Signed download content mismatch");
  }
  console.log("Private media downloaded through a 60-second signed URL with exact fixture bytes.");
  return async () => {
    stage = "media access revocation";
    await expectStatus(await endpoint(member, "download", download), 404);
    await expectStatus(await endpoint(author, "download", download), 200);
  };
}

async function storageObject(user, bucket, object, { method = "GET", bytes, type } = {}) {
  const path = object.split("/").map(encodeURIComponent).join("/");
  const segment = method === "GET" ? "authenticated/" : "";
  const headers = { apikey: keys.publishable, Authorization: `Bearer ${user.jwt}` };
  if (type) headers["Content-Type"] = type;
  return fetch(`${origin}/storage/v1/object/${segment}${bucket}/${path}`, {
    method, headers, body: bytes, redirect: "error", signal: AbortSignal.timeout(20_000)
  });
}

async function exactBytes(response, bytes) {
  assert(response.ok, `Unexpected HTTP ${response.status}.`);
  assert(Buffer.from(await response.arrayBuffer()).equals(bytes), "Signed download content mismatch");
}

async function verifyPrivateMixedPost({ writer, outsider, jpeg, video }) {
  const id = randomUUID();
  const imageKey = `${writer.id}/${id}-0.jpg`;
  const videoKey = `${writer.id}/${randomUUID()}.mp4`;
  const imageOptions = { method: "POST", bytes: jpeg, type: "image/jpeg" };
  const videoOptions = { method: "POST", bytes: video, type: "video/mp4" };
  assert((await storageObject(writer, "entry-images", imageKey, imageOptions)).ok);
  assert(!(await storageObject(outsider, "entry-files", videoKey, videoOptions)).ok);
  const repeatedFirstStep = await storageObject(writer, "entry-images", imageKey, imageOptions);
  assert([400, 409].includes(repeatedFirstStep.status));
  assert.match(await repeatedFirstStep.text(), /already exists|duplicate/i);
  assert((await storageObject(writer, "entry-files", videoKey, videoOptions)).ok);

  const content = "Private **rich text**\n- [ ] Review the clip";
  const attachments = [
    { type: "image", url: imageKey },
    { type: "file", url: videoKey, file: {
      path: videoKey, name: "Sample.mp4", mime: "video/mp4", size: video.length, kind: "video"
    } }
  ];
  const [saved] = await request("/rest/v1/entries", {
    jwt: writer.jwt, method: "POST", body: { id, user_id: writer.id, content, attachments }
  });
  assert.equal(saved.content, content);
  assert.deepEqual(saved.attachments, attachments);
  const feed = await request("/rest/v1/rpc/multiplayer_get_feed_page", { jwt: writer.jwt, method: "POST", body: {} });
  assert.deepEqual(feed.find(row => row.id === id)?.attachments, attachments);
  assert.deepEqual(await request(`/rest/v1/entries?id=eq.${id}&select=id`, { jwt: outsider.jwt }), []);
  await exactBytes(await storageObject(writer, "entry-images", imageKey), jpeg);
  await exactBytes(await storageObject(writer, "entry-files", videoKey), video);
  assert(!(await storageObject(outsider, "entry-files", videoKey)).ok);
  await request(`/rest/v1/entries?id=eq.${id}`, {
    jwt: writer.jwt, method: "PATCH", body: { content: content.replace("[ ]", "[x]") }
  });
  const [updated] = await request(`/rest/v1/entries?id=eq.${id}&select=content,attachments`, { jwt: writer.jwt });
  assert.match(updated.content, /- \[x\] Review/);
  assert.deepEqual(updated.attachments, attachments);
  await request(`/rest/v1/entries?id=eq.${id}`, { jwt: writer.jwt, method: "DELETE" });
  assert.deepEqual(await request(`/rest/v1/entries?id=eq.${id}&select=id`, { jwt: writer.jwt }), []);
  console.log("Private mixed post retained exact JPEG and MP4 bytes after partial transfer failure and retry.");
}

async function observeShare({ recipient, outsider, subjectID, checklistOnly = false, reactionOnly = false, marker, outsiderOwnSignals = false }) {
  stage = "user-scoped Realtime subscription";
  function subscribe(user, filterUser = recipient) {
    const url = new URL(origin.replace("https:", "wss:") + "/realtime/v1/websocket");
    url.search = new URLSearchParams({ apikey: keys.publishable, vsn: "1.0.0" });
    const socket = new WebSocket(url);
    sockets.add(socket);
    const topic = "realtime:hosted-multiplayer-verification-" + randomUUID();
    let signalCount = 0;
    let firstCommitLag;
    const ready = new Promise((resolve, reject) => {
      let joined = false;
      let changesReady = false;
      const timeout = setTimeout(() => reject(new Error("Realtime subscription timed out")), 20_000);
      socket.addEventListener("open", () => socket.send(JSON.stringify({
        topic, event: "phx_join", ref: "1",
        payload: {
          access_token: user.jwt,
          config: {
            broadcast: { ack: false, self: false }, presence: { enabled: false, key: "" },
            postgres_changes: [{
              event: "INSERT", schema: "public", table: "multiplayer_realtime_signals",
              filter: `user_id=eq.${filterUser.id}`
            }]
          }
        }
      })), { once: true });
      socket.addEventListener("error", () => {
        clearTimeout(timeout);
        reject(new Error("Realtime connection failed"));
      }, { once: true });
      socket.addEventListener("message", (message) => {
        const { event, payload, ref } = JSON.parse(message.data);
        if (event === "phx_reply" && ref === "1") {
          joined = payload.status === "ok" && Array.isArray(payload.response?.postgres_changes) &&
            payload.response.postgres_changes.length === 1;
          if (!joined) {
            clearTimeout(timeout);
            reject(new Error("Realtime removed the subscription"));
          }
        }
        if (event === "system" && payload.extension === "postgres_changes") {
          changesReady = payload.status === "ok";
          if (!changesReady) {
            clearTimeout(timeout);
            reject(new Error("Realtime Postgres Changes unavailable"));
          }
        }
        if (joined && changesReady) {
          clearTimeout(timeout);
          resolve();
        }
        if (event === "postgres_changes") {
          const record = payload.data?.record ?? payload.record;
          if ((!subjectID || (record?.subject_id === subjectID && record.kind === "content_changed")) &&
              (!checklistOnly || record?.checklist_only === true) &&
              (!reactionOnly || record?.reaction_only === true) && (!marker || record?.[marker] === true)) {
            signalCount++;
            const commit = Date.parse(payload.data?.commit_timestamp ?? payload.commit_timestamp);
            if (signalCount === 1 && Number.isFinite(commit)) firstCommitLag = Date.now() - commit;
          }
        }
      });
    });
    return { socket, ready, signalCount: () => signalCount, firstCommitLag: () => firstCommitLag };
  }
  const own = subscribe(recipient);
  const other = subscribe(outsider, outsiderOwnSignals ? outsider : recipient);
  await Promise.all([own.ready, other.ready]);
  return async () => {
    stage = "recipient receives a Realtime signal and outsider receives none";
    for (let attempt = 0; attempt < 35 && own.signalCount() === 0; attempt++) await wait(350);
    console.log(`Realtime inserts observed by recipient and outsider: ${own.signalCount()}/${other.signalCount()}.`);
    if (own.firstCommitLag() !== undefined) {
      console.log(`Realtime first commit-to-observer sample: ${own.firstCommitLag()} ms (host wall clock).`);
    }
    assert(own.signalCount() > 0, "recipient did not receive the signal");
    await wait(600);
    assert.equal(other.signalCount(), 0);
    for (const subscription of [own, other]) {
      subscription.socket.close();
      sockets.delete(subscription.socket);
    }
    stage = "four-account sharing and visibility";
  };
}

async function runHostedContract() {
  stage = "four-account sharing, replies, activity, references, retries and visibility";
  const { author, recipient, outsider, onboarded, root } = await runMultiplayerContract({
    request, signIn, verifyProjections: true, verifyMedia,
    observeShare: checkRealtime ? observeShare : undefined,
    onStage: (name) => { stage = name; }
  });

  let client99Root;
  if (checkClient99) {
    stage = "client 99 viewer resurface, attribution, copied links and unread state";
    ({ root: client99Root } = await runClient99Contract({ request, author, recipient, outsider, onboarded }));
  }

  let client100Root;
  if (checkClient100) {
    const mediaDirectory = process.env.KEBAB_CLIENT100_MEDIA_DIRECTORY;
    const [jpeg, video] = mediaDirectory
      ? await Promise.all(["sample.jpg", "sample.mp4"].map(name => readFile(joinPath(mediaDirectory, name))))
      : [];
    const verifyAvatar = jpeg ? async ({ author, recipient, avatar }) => {
      assert((await storageObject(author, "entry-images", avatar, { method: "POST", bytes: jpeg, type: "image/jpeg" })).ok);
      await exactBytes(await storageObject(recipient, "entry-images", avatar), jpeg);
      if (checkClient101) {
        const path = `/storage/v1/object/sign/entry-images/${avatar}`;
        const signed = await request(path, { jwt: recipient.jwt, method: "POST", body: { expiresIn: 60 } });
        assert(signed.signedURL.startsWith("/object/sign/entry-images/"));
        await exactBytes(await fetch(origin + "/storage/v1" + signed.signedURL, { redirect: "error" }), jpeg);
        const unauthorized = await fetch(origin + path, {
          method: "POST", headers: {
            apikey: keys.publishable, Authorization: `Bearer ${outsider.jwt}`, "Content-Type": "application/json"
          }, body: JSON.stringify({ expiresIn: 60 }), redirect: "error"
        });
        assert(!unauthorized.ok, "An unrelated viewer received a signed avatar URL");
        console.log("The app's signed avatar transport served the authorized viewer and rejected the outsider.");
      }
      // The existing image bucket serves public objects by key. The identity
      // RPC tests enforce disclosure of the avatar reference itself.
      console.log("Authorized identity avatar downloaded with exact JPEG bytes from the legacy image bucket.");
    } : undefined;
    stage = "client 100 collaborative checklists, copy-link lifecycle and attribution";
    const observeChecklist = checkRealtime ? async ({ author, recipient, outsider, subjectID }) => {
      const [observeOwner, observeRecipient] = await Promise.all([
        observeShare({ recipient: author, outsider, subjectID }),
        observeShare({ recipient, outsider, subjectID })
      ]);
      return async () => {
        await Promise.all([observeOwner(), observeRecipient()]);
        stage = "client 100 checklist authorization and conflicts";
      };
    } : undefined;
    ({ root: client100Root } = await runClient100Contract({
      request, author, recipient, outsider, observeChecklist, verifyAvatar, otherSharedRoot: client99Root, onStage: name => { stage = name; }
    }));
    if (jpeg && video) {
      stage = "client 100 private image and video retry";
      await verifyPrivateMixedPost({ writer: author, outsider, jpeg, video });
    }
  }

  if (checkClient101) {
    stage = "client 101 identity pages and invite delivery";
    await runClient101Contract({
      request, owner: author, collaborator: recipient, outsider, createRecipient: signIn,
      email: `delivered+kebab-${fixtureTag}@resend.dev`
    });
    console.log("Client 101 verified authorized identity pages and a provider-accepted invite with recipient-only claim.");
  }

  if (checkClient102) {
    stage = "client 102 targeted checklists, viewer resurface and legacy avatar repair";
    const mediaDirectory = process.env.KEBAB_CLIENT100_MEDIA_DIRECTORY;
    const jpeg = mediaDirectory ? await readFile(joinPath(mediaDirectory, "sample.jpg")) : null;
    await runClient102({
      request, author, recipient, outsider, observeChecklist: checkRealtime ? observeShare : undefined,
      verifyAvatar: jpeg ? async ({ phase, author, recipient, avatar }) => {
        if (phase === "upload") {
          assert((await storageObject(author, "entry-images", avatar, { method: "POST", bytes: jpeg, type: "image/jpeg" })).ok);
        } else {
          const url = "/storage/v1/object/sign/entry-images/" + avatar;
          const signed = await request(url, { jwt: recipient.jwt, method: "POST", body: { expiresIn: 60 } });
          await exactBytes(await fetch(origin + "/storage/v1" + signed.signedURL, { redirect: "error" }), jpeg);
        }
      } : undefined
    });
  }

  stage = "legacy private entry create, feed, edit and delete";
  const privateEntry = await createEntry(request, recipient, "Hosted verification private entry");
  const legacyFeed = await request("/rest/v1/rpc/get_feed_page", { jwt: recipient.jwt, method: "POST", body: {} });
  assert(legacyFeed.some((entry) => entry.id === privateEntry));
  assert(!legacyFeed.some((entry) => entry.id === root));
  await request(`/rest/v1/entries?id=eq.${privateEntry}`, {
    jwt: recipient.jwt, method: "PATCH", body: { content: "Edited hosted verification entry" }
  });
  const edited = await request(`/rest/v1/entries?id=eq.${privateEntry}&select=content`, { jwt: recipient.jwt });
  assert.equal(edited[0]?.content, "Edited hosted verification entry");
  assert.deepEqual(await request(`/rest/v1/entries?id=eq.${privateEntry}&select=id`, { jwt: author.jwt }), []);
  await request(`/rest/v1/entries?id=eq.${privateEntry}`, { jwt: recipient.jwt, method: "DELETE" });
  assert.deepEqual(await request(`/rest/v1/entries?id=eq.${privateEntry}&select=id`, { jwt: recipient.jwt }), []);

  stage = "account retirement with an active collaborator and protected media";
  const grant = await request("/rest/v1/rpc/multiplayer_share_with_email", {
    jwt: author.jwt, method: "POST", body: {
      p_entry_id: root, p_email: recipient.email, p_opaque_token: randomBytes(32).toString("base64url"),
      p_mutation_id: randomUUID()
    }
  });
  const survivor = randomUUID();
  await request("/rest/v1/rpc/multiplayer_append_reply", {
    jwt: recipient.jwt, method: "POST", body: {
      p_entry_id: survivor, p_context_id: grant.context_id, p_parent_id: root,
      p_content: "Collaborator reply survives account retirement", p_mutation_id: survivor
    }
  });
  const media = await request("/rest/v1/rpc/multiplayer_list_media", {
    jwt: recipient.jwt, method: "POST", body: { p_entry_id: root }
  });
  assert.equal(media.length, 1);
  const download = { attachment_id: media[0].attachment_id };
  const signedResponse = await endpoint(recipient, "download", download);
  assert.equal(signedResponse.status, 200);
  const signed = await signedResponse.json();
  await retire(author);
  const survivingThread = await request("/rest/v1/rpc/multiplayer_get_thread", {
    jwt: recipient.jwt, method: "POST", body: { p_root_entry_id: root }
  });
  assert(survivingThread.some((row) => row.id === root && row.deleted_at && row.content === ""));
  assert(survivingThread.some((row) => row.id === survivor && row.content === "Collaborator reply survives account retirement"));
  assert.equal((await endpoint(recipient, "download", download)).status, 404);
  if (client99Root) {
    stage = "client 99 retired author attribution";
    const attribution = await request("/rest/v1/rpc/multiplayer_entry_attribution", {
      jwt: recipient.jwt, method: "POST", body: { p_entry_id: client99Root }
    });
    assert.deepEqual(attribution, {
      author: "Deleted account", sharer: "Deleted account", deleted_by: "Deleted account"
    });
  }
  if (client100Root) {
    stage = "client 100 retired avatar cannot be fetched";
    const retired = await request("/rest/v1/rpc/multiplayer_entry_identity", {
      jwt: recipient.jwt, method: "POST", body: { p_entry_id: client99Root }
    });
    for (const person of [retired.author, retired.sharer]) {
      assert.equal(person.name, "Deleted account");
      assert.equal(person.avatar_path, null);
      assert.equal(person.person_id ?? null, null);
    }
  }
  const oldSignedURL = await fetch(signed.url, { cache: "no-store", signal: AbortSignal.timeout(15_000) });
  assert(!oldSignedURL.ok, "queued media bytes survived the cleanup worker");
  console.log(`Hosted contract passed with ${accounts.length} isolated accounts, including ${checkRealtime ? "Realtime and " : ""}private media.`);
  console.log("Legacy private entry CRUD and collaborator preservation during account retirement passed.");
}

async function runComposer107() {
  const [author, recipient, outsider] = await Promise.all(
    ["avery", "blake", "outsider"].map(name => signIn(`${name}-editor-${fixtureTag}@kebab.example`))
  );
  const rpc = (user, name, body, status) => request(`/rest/v1/rpc/${name}`, {
    jwt: user.jwt, method: "POST", body, status
  });
  const list = (user, id) => rpc(user, "kebab_editor_media_107", { p_entry_id: id });
  const root = await createEntry(request, author, "Hosted full-screen composer fixture");
  const { context_id } = await rpc(author, "multiplayer_share_with_email", {
    p_entry_id: root, p_email: recipient.email, p_opaque_token: randomBytes(32).toString("base64url"),
    p_mutation_id: randomUUID()
  });

  const id = randomUUID();
  const fileID = randomUUID();
  const image = `${recipient.id}/${id}-0.jpg`;
  const file = `${recipient.id}/${fileID}.txt`;
  const thumb = `${recipient.id}/${fileID}-thumb.jpg`;
  const fileBytes = Buffer.from("Kebab composer verification fixture");
  const jpeg = await readFile(process.env.KEBAB_EDITOR_TEST_JPEG);
  const bucket = "entry-files";
  stage = "uploading original and thumbnail bytes into private editor storage";
  for (const [path, bytes, type] of [[image, jpeg, "image/jpeg"], [file, fileBytes, "text/plain"], [thumb, jpeg, "image/jpeg"]]) {
    assert((await storageObject(recipient, bucket, path, { method: "POST", bytes, type })).ok);
    assert(!(await fetch(`${origin}/storage/v1/object/public/${bucket}/${path}`)).ok);
    assert(!(await storageObject(author, bucket, path)).ok);
  }

  const attachments = [
    { type: "file", url: file, file: {
      name: "Fixture.txt", path: file, size: fileBytes.length, mime: "text/plain", kind: "file", thumb_url: `editor:${thumb}`
    }},
    { type: "image", url: `editor:${image}` }
  ];
  const append = {
    p_entry_id: id, p_context_id: context_id, p_parent_id: root, p_content: "", p_mutation_id: id,
    p_attachments: attachments
  };

  stage = "inserting an attachment-only reply and retrying its receipt";
  const waitForSignal = checkRealtime ? await observeShare({ recipient: author, outsider, subjectID: id }) : null;
  await rpc(outsider, "multiplayer_append_reply_107", append, 403);
  assert.equal(await rpc(recipient, "multiplayer_append_reply_107", append), id);
  assert.equal(await rpc(recipient, "multiplayer_append_reply_107", append), id);
  await rpc(recipient, "multiplayer_append_reply_107", { ...append, p_content: "Different retry" }, 409);
  await waitForSignal?.();
  const rows = await request(`/rest/v1/multiplayer_entries_102?id=eq.${id}`, { jwt: author.jwt });
  assert.equal(rows.length, 1);
  assert.equal(rows[0].attachments, null);
  assert.equal(rows[0].parent_id, root);
  assert.deepEqual(rows[0].editor_media, attachments);
  assert.equal(await list(outsider, id), null);
  const activity = await rpc(author, "multiplayer_activity_with_identity", {});
  assert(activity.some(item => item.entry_id === id));

  stage = "reading signed attachment bytes as a collaborator";
  for (const [path, bytes] of [[file, fileBytes], [image, jpeg], [thumb, jpeg]]) {
    const signed = await request(`/storage/v1/object/sign/${bucket}/${path}`, {
      jwt: author.jwt, method: "POST", body: { expiresIn: 60 }
    });
    await exactBytes(await fetch(origin + "/storage/v1" + signed.signedURL, { redirect: "error" }), bytes);
    assert(!(await storageObject(outsider, bucket, path)).ok);
  }

  stage = "editing in place, checking revision conflicts, and revoking removed objects";
  const update = { p_entry_id: id, p_expected_revision: 0, p_content: "- [ ] Read attachment",
                   p_mutation_id: randomUUID(), p_attachments: [attachments[0]] };
  await rpc(author, "kebab_editor_update_107", update, 403);
  assert.equal(await rpc(recipient, "kebab_editor_update_107", update), 1);
  assert.equal(await rpc(recipient, "kebab_editor_update_107", update), 1);
  await rpc(recipient, "kebab_editor_update_107", { ...update, p_mutation_id: randomUUID() }, 409);
  assert.deepEqual(await list(author, id), [attachments[0]]);
  assert(!(await storageObject(author, bucket, image)).ok);
  await rpc(recipient, "multiplayer_delete_entry", { p_entry_id: id, p_expected_revision: 1, p_mutation_id: randomUUID() });
  assert.equal(await list(author, id), null);
  assert(!(await storageObject(author, bucket, file)).ok);
  assert(!(await storageObject(author, bucket, thumb)).ok);
  console.log("Client 107 passed three-account verification with signed originals, photos and thumbnails.");
  console.log("Attachment-only reply, ordering, Realtime, Activity Center, idempotency, author edits, and tombstone access passed.");
}

async function verifyDirectAlerts139() {
  stage = "creating isolated direct-alert accounts";
  const [owner, member, outsider] = await Promise.all(
    ["owner", "member", "outsider"].map(role => signIn(`${role}-direct-139-${fixtureTag}@kebab.example`))
  );
  const rpc = (user, name, body = {}, status) =>
    request(`/rest/v1/rpc/${name}`, { jwt: user?.jwt, method: "POST", body, status });

  const subject = await createEntry(request, owner, "Synthetic hosted direct-alert entry");
  const share = await rpc(owner, "multiplayer_share_with_email", {
    p_entry_id: subject, p_email: member.email, p_mutation_id: randomUUID(),
    p_opaque_token: randomBytes(32).toString("base64url"),
  });
  const badgeBefore = await rpc(owner, "multiplayer_activity_unread_count_137");
  const device = randomUUID();
  const binding = randomUUID();
  // A random token for this disposable registration has no physical
  // recipient. APNs should reject it as invalid when the real worker runs.
  assert.equal(await rpc(owner, "notification_register_device_139", {
    p_device: device, p_token: randomBytes(32).toString("hex"), p_binding: binding, p_badge_binding: binding,
  }), true);

  const managementToken = process.env.SUPABASE_ACCESS_TOKEN ?? execFileSync(
    "/usr/bin/security", ["find-generic-password", "-s", "Supabase CLI", "-w"],
    { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] },
  ).trim();
  async function inspectDelivery() {
    const query = `
      select j.enqueued_at, j.wakeup_at, j.claimed_at, g.closes_at,
        exists(select 1 from kebab_private.notification_devices_135 where id = '${device}') as device_present
      from kebab_private.notification_jobs_139 j
      join kebab_private.notification_groups_135 g on g.id = j.group_id
      where g.user_id = '${owner.id}' and g.thread_id = '${subject}' and g.family = 'comments';
    `;
    // Both variable identifiers are UUIDs assigned to this exact fixture.
    assert([device, owner.id, subject].every(value => /^[a-f0-9-]{36}$/.test(value)));
    const response = await fetch(`https://api.supabase.com/v1/projects/${project}/database/query`, {
      method: "POST", redirect: "error", signal: AbortSignal.timeout(12_000),
      headers: { Authorization: `Bearer ${managementToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({ query }),
    });
    if (!response.ok) throw new Error(`Unexpected HTTP ${response.status}.`);
    return (await response.json())[0];
  }

  try {
    stage = "committing authorized direct-alert activity";
    const observe = checkRealtime ? await observeShare({ recipient: owner, outsider }) : null;
    const comment = randomUUID();
    const beforeWrite = new Date().toISOString();
    await rpc(member, "multiplayer_append_reply", {
      p_context_id: share.context_id, p_entry_id: comment, p_parent_id: subject,
      p_content: "Synthetic hosted comment", p_mutation_id: randomUUID(),
    });
    const afterWrite = new Date().toISOString();
    await observe?.();
    assert.equal(await rpc(owner, "multiplayer_activity_unread_count_137"), badgeBefore + 1);
    assert.equal(await rpc(outsider, "multiplayer_activity_unread_count_137"), 0);
    assert.deepEqual(await rpc(outsider, "notification_resolve_direct_139", {
      p_route: randomUUID(), p_device: device, p_binding: binding,
    }), []);

    stage = "post-commit direct wakeup and grouped provider dispatch";
    let observation;
    for (let count = 0; count < 40; count++) {
      observation = await inspectDelivery();
      if (observation?.claimed_at && !observation.device_present) break;
      await wait(1750);
    }
    console.log(JSON.stringify({ eventKind: "comments", beforeWrite, afterWrite, ...observation }));
    assert(observation?.wakeup_at && observation.claimed_at);
    assert(Date.parse(observation.wakeup_at) < Date.parse(observation.closes_at));
    assert(Date.parse(observation.claimed_at) >= Date.parse(observation.closes_at));
    assert.equal(observation.device_present, false, "APNs invalidation must remove the disposable token");
    assert.equal(await rpc(owner, "multiplayer_activity_unread_count_137"), badgeBefore + 1);
    console.log("Hosted post-commit wake, group close, APNs invalid token removal and authoritative unread state passed.");
  } finally {
    await rpc(owner, "notification_unregister_device_135", { p_device: device });
  }
}

let passed = false;
try {
  await request("/rest/v1/rpc/multiplayer_activity_inbox", { method: "POST", status: 401, body: {} });
  if (process.argv.includes("--direct-alerts-139")) {
    await verifyDirectAlerts139();
  } else if (process.argv.includes("--app-icon-badge-137") || process.argv.includes("--notification-latency-138")) {
    await runAppIconBadge137({
      request, signIn, observeSignal: checkRealtime ? observeShare : undefined,
      verifyPresentation: process.argv.includes("--notification-latency-138"),
      onStage: label => { stage = label; }
    });
  } else if (process.argv.includes("--share-link-activity-136")) {
    await runShareLinkActivity136({
      request, signIn, observeSignal: checkRealtime ? observeShare : undefined, onStage: label => { stage = label; }
    });
  } else if (process.argv.includes("--shared-activity-130") || process.argv.includes("--notification-delivery-135")) {
    await runSharedFeedActivity130({
      request, signIn, observeSignal: checkRealtime ? observeShare : undefined,
      verifyNotificationDelivery: process.argv.includes("--notification-delivery-135"),
      onStage: label => { stage = label; }
    });
  } else if (process.argv.includes("--client-119")) {
    stage = "legacy invitation and Storage copy";
    const jpeg = await readFile(process.env.KEBAB_EDITOR_TEST_JPEG);
    const video = Buffer.from("00000018667479706d703432000000006d70343269736f6d", "hex");
    await runLegacyInvitation119({
      request, signIn,
      async upload(user, bucket, path, kind = "photo") {
        const bytes = kind === "photo" ? jpeg : video;
        const type = kind === "photo" ? "image/jpeg" : "video/mp4";
        await expectStatus(await storageObject(user, bucket, path, { method: "POST", bytes, type }), 200);
        return bytes.length;
      },
      async copy(user, sourceKey, destinationKey) {
        await request("/storage/v1/object/copy", { method: "POST", jwt: user.jwt, body: {
          bucketId: "entry-images", sourceKey, destinationKey, destinationBucket: "entry-files"
        } });
      },
      async canRead(user, bucket, path, kind) {
        const object = await storageObject(user, bucket, path);
        if (!object.ok) return false;
        if (kind === "photo") {
          const signed = await request(`/storage/v1/object/sign/${bucket}/${path}`, {
            method: "POST", jwt: user.jwt, body: { expiresIn: 60 }
          });
          await exactBytes(await fetch(origin + "/storage/v1" + signed.signedURL, { redirect: "error" }), jpeg);
        }
        return true;
      },
      async preview(token) {
        const response = await fetch(origin + "/functions/v1/multiplayer-invitation-preview", {
          method: "POST", redirect: "error", signal: AbortSignal.timeout(15000),
          headers: { Origin: "https://guser4579.github.io", "Content-Type": "application/json" },
          body: JSON.stringify({ token })
        });
        await expectStatus(response, 200);
        return response.json();
      },
      async sendEmail(owner, body) {
        const result = await request("/functions/v1/multiplayer-share-email", {
          method: "POST", jwt: owner.jwt, body: { ...body, invitation: 114 }
        });
        assert.equal(result.accepted, true);
      }
    });
  } else if (process.argv.includes("--retrieval-141")) {
    await runRetrieval141({ request, signIn, observeShare: checkRealtime ? observeShare : undefined,
      onStage: value => { stage = value; } });
  } else if (process.argv.includes("--client-118")) {
    const jpeg = await readFile(process.env.KEBAB_EDITOR_TEST_JPEG);
    // A synthetic byte fixture verifies Storage transport; media playback
    // is covered in the editor's native tests.
    const video = Buffer.from("00000018667479706d703432000000006d70343269736f6d", "hex");
    await runClient118({
      request, signIn, log: message => console.log(message),
      async upload(user, path, kind) {
        const bytes = kind === "photo" ? jpeg : video;
        const type = kind === "photo" ? "image/jpeg" : "video/mp4";
        await expectStatus(await storageObject(user, "entry-files", path, { method: "POST", bytes, type }), 200);
        return bytes.length;
      },
      async verifyDownload(member, outsider, path, kind) {
        const signed = await request(`/storage/v1/object/sign/entry-files/${path}`, {
          method: "POST", jwt: member.jwt, body: { expiresIn: 60 }
        });
        await exactBytes(await fetch(origin + "/storage/v1" + signed.signedURL, { redirect: "error" }),
          kind === "photo" ? jpeg : video);
        assert(!(await storageObject(outsider, "entry-files", path)).ok);
      },
      async web(token) {
        const response = await fetch(origin + "/functions/v1/multiplayer-invitation-preview", {
          method: "POST", redirect: "error", signal: AbortSignal.timeout(15000),
          headers: { Origin: "https://guser4579.github.io", "Content-Type": "application/json" },
          body: JSON.stringify({ token })
        });
        await expectStatus(response, 200);
        return response.json();
      },
      async sendEmail(owner, body) {
        for (let attempt = 0; attempt < 2; attempt++) {
          const result = await request("/functions/v1/multiplayer-share-email", {
            method: "POST", jwt: owner.jwt, body: { ...body, invitation: 114 }
          });
          assert.equal(result.accepted, true);
        }
      }
    });
  } else if (process.argv.includes("--client-107-editor")) {
    await runComposer107();
  } else if (process.argv.includes("--native-invitation")) {
    stage = "native hosted invitation acceptance";
    await runNativeInvitation114({ request, signIn, origin, publishable: keys.publishable });
  } else if (process.argv.includes("--client-114")) {
    const photo = await readFile(process.env.KEBAB_EDITOR_TEST_JPEG);
    const web = (token, suffix = "") => fetch(origin + "/functions/v1/multiplayer-invitation-preview" + suffix, {
      method: "POST", redirect: "error", signal: AbortSignal.timeout(12_000),
      headers: { Origin: "https://guser4579.github.io", "Content-Type": "application/json" },
      body: JSON.stringify({ token })
    });
    await runInvitation114({
      request, signIn, onStage: value => { stage = value; },
      async web(token) {
        const response = await web(token);
        await expectStatus(response, 200);
        assert.equal(response.headers.get("Access-Control-Allow-Origin"), "https://guser4579.github.io");
        return response.json();
      },
      async send(owner, body) {
        for (let retry = 0; retry < 2; retry++) {
          const result = await request("/functions/v1/multiplayer-share-email", {
            method: "POST", jwt: owner.jwt, body: { ...body, invitation: 114 }
          });
          assert.equal(result.accepted, true);
        }
      },
      async seedMedia({ owner, outsider, root, token }) {
        const avatar = `${owner.id}/avatar-${randomUUID()}.jpg`;
        assert((await storageObject(owner, "entry-images", avatar, {
          method: "POST", bytes: photo, type: "image/jpeg"
        })).ok);
        const profile = { display_name: "Avery", avatar_url: avatar };
        const profiles = await request(`/rest/v1/profiles?id=eq.${owner.id}&select=id`, { jwt: owner.jwt });
        if (profiles.length) {
          await request(`/rest/v1/profiles?id=eq.${owner.id}`, { jwt: owner.jwt, method: "PATCH", body: profile });
        } else {
          await request("/rest/v1/profiles", {
            jwt: owner.jwt, method: "POST", body: { ...profile, id: owner.id, email: owner.email }
          });
        }
        const write = randomUUID();
        const path = `${owner.id}/${write}-0.jpg`;
        assert((await storageObject(owner, "entry-files", path, {
          method: "POST", bytes: photo, type: "image/jpeg"
        })).ok);
        const [entry] = await request(`/rest/v1/multiplayer_entries_102?id=eq.${root}&select=revision,content`, { jwt: owner.jwt });
        await request("/rest/v1/rpc/kebab_editor_update_107", {
          method: "POST", jwt: owner.jwt, body: {
            p_entry_id: root, p_expected_revision: entry.revision, p_content: entry.content,
            p_mutation_id: write, p_attachments: [{ type: "image", url: `editor:${path}` }]
          }
        });
        return {
          async before() {
            assert(!(await storageObject(outsider, "entry-files", path)).ok);
            await exactBytes(await web(token, "/avatar"), photo);
            await expectStatus(await web(randomBytes(32).toString("base64url"), "/avatar"), 404);
          },
          async after(member) {
            const signature = await request(`/storage/v1/object/sign/entry-files/${path}`, {
              jwt: member.jwt, method: "POST", body: { expiresIn: 60 }
            });
            await exactBytes(await fetch(origin + "/storage/v1" + signature.signedURL, { redirect: "error" }), photo);
            assert(!(await storageObject(outsider, "entry-files", path)).ok);
          }
        };
      }
    });
    console.log("Build 114 passed hosted reusable invitation, web preview, email delivery and signed-media verification.");
  } else if (process.argv.includes("--client-113")) {
    const photo = process.env.KEBAB_EDITOR_TEST_JPEG ? await readFile(process.env.KEBAB_EDITOR_TEST_JPEG) : null;
    await runInvitation113({
      request, signIn, verifyMedia,
      memberEmail: `delivered+member-113-${fixtureTag}@resend.dev`,
      newEmail: `delivered+new-113-${fixtureTag}@resend.dev`,
      onStage: value => { stage = value; },
      async send(owner, body) {
        for (let retry = 0; retry < 2; retry++) {
          const result = await request("/functions/v1/multiplayer-share-email", {
            method: "POST", jwt: owner.jwt, body: { ...body, invitation: 113 }
          });
          assert.equal(result.accepted, true);
        }
      },
      verifyAvatar: photo ? async ({ owner, member, outsider, proof }) => {
        const path = `${owner.id}/avatar-${randomUUID()}.jpg`;
        const profile = { display_name: "Avery", avatar_url: path };
        assert((await storageObject(owner, "entry-images", path, {
          method: "POST", bytes: photo, type: "image/jpeg"
        })).ok);
        const profiles = await request(`/rest/v1/profiles?id=eq.${owner.id}&select=id`, { jwt: owner.jwt });
        if (profiles.length) {
          await request(`/rest/v1/profiles?id=eq.${owner.id}`, {
            jwt: owner.jwt, method: "PATCH", body: profile
          });
        } else {
          await request("/rest/v1/profiles", {
            jwt: owner.jwt, method: "POST", body: { ...profile, id: owner.id, email: owner.email }
          });
        }
        for (const user of [outsider, member]) {
          const response = await fetch(origin + "/functions/v1/multiplayer-share-email/avatar", {
            method: "POST", redirect: "error",
            headers: { apikey: keys.publishable, Authorization: `Bearer ${user.jwt}`, "Content-Type": "application/json" },
            body: JSON.stringify(proof)
          });
          if (user === member) await exactBytes(response, photo);
          else await expectStatus(response, 404);
        }
      } : undefined
    });
  } else if (process.argv.includes("--native-focus")) {
    stage = "native focused thread and realtime reply";
    await runHostedFocus({ request, signIn, observeShare, origin, publishable: keys.publishable });
  } else if (process.argv.includes("--activity-authorization") || process.argv.includes("--activity-authorization-native")) {
    await runActivityAuthorizationGate({
      request, signIn, observeShare: checkRealtime ? observeShare : undefined,
      onStage: (value) => { stage = value; },
      native: process.argv.includes("--activity-authorization-native") ? { origin, publishable: keys.publishable } : undefined
    });
  } else if (process.argv.includes("--reactions-127-native")) {
    stage = "native live reaction delivery";
    await runReactionsNative127({ request, signIn, observeShare, origin, publishable: keys.publishable });
  } else if (process.argv.includes("--device-refinement-147")) {
    stage = "authorized web preview sharing and exact reminder acknowledgement";
    const photo = await readFile(process.argv[process.argv.indexOf("--device-refinement-147") + 1]);
    const pdf = Buffer.from("%PDF-1.4\n%Kebab disposable fixture\n%%EOF\n");
    await verifyDeviceRefinement147({
      request, signIn,
      async upload(user, path, mime) {
        const bytes = mime === "image/jpeg" ? photo : pdf;
        await expectStatus(await storageObject(user, "entry-files", path, {
          method: "POST", type: mime, bytes
        }), 200);
        return bytes.length;
      },
      async canRead(user, path) {
        // A fresh signing request checks Storage authorization after mutation
        // without reusing an authenticated download's cached response.
        const key = path.split("/").map(encodeURIComponent).join("/");
        const response = await fetch(`${origin}/storage/v1/object/sign/entry-files/${key}`, {
          method: "POST", redirect: "error", signal: AbortSignal.timeout(20_000), body: JSON.stringify({ expiresIn: 30 }),
          headers: { apikey: keys.publishable, Authorization: `Bearer ${user.jwt}`, "Content-Type": "application/json" }
        });
        await response.body?.cancel();
        return response.ok;
      }
    });
  } else if (process.argv.includes("--reliability-146")) {
    await runReliability146({ request, signIn, onStage: value => { stage = value; console.log(value); } });
  } else if (process.argv.includes("--activity-polish-128")) {
    await runReminderActivity128({ request, signIn, onStage: value => { stage = value; } });
  } else if (process.argv.includes("--reactions-127")) {
    await runReactionsActivity127({ request, signIn, observeShare: checkRealtime ? observeShare : undefined, onStage: value => { stage = value; } });
  } else if (process.argv.includes("--activity-center")) {
    await runActivityCenterContract({ request, signIn, onStage: value => { stage = value; } });
  } else {
    await runHostedContract();
  }
  passed = true;
} catch (error) {
  const message = error instanceof Error ? error.message : "";
  const details = message.match(/^(?:Unexpected HTTP \d{3}(?: \([a-z0-9_]+\))?\.|Signed download content mismatch|Realtime (?:subscription timed out|connection failed|removed the subscription|Postgres Changes unavailable))$/i)?.[0];
  const testFrame = error instanceof Error
    ? error.stack?.split("\n").map(line => line.match(/(?:multiplayer_(?:activity_(?:authorization|center)|client_100|client_102|invitation_11[34]|hosted)_test|device_refinement_147)[.]mjs:\d+/)?.[0]).find(Boolean)
    : undefined;
  console.error(`Hosted verification failed during ${stage}.${details ? ` ${details}` : ""}${testFrame ? ` Check ${testFrame}.` : ""}`);
} finally {
  for (const socket of sockets) socket.close();
  let cleaned = 0;
  for (const account of accounts.reverse()) {
    try {
      if (account.softRetired) {
        const disabled = await request(`/auth/v1/admin/users/${account.id}`, { admin: true });
        assert(disabled.deleted_at);
      } else if (account.jwt && !/^(casey|new)-/.test(account.email)) {
        await retire(account);
      } else {
        // These fixtures never author entries or media. GoTrue's hard delete
        // additionally refuses to remove a user still referenced by authored data.
        const user = await request(`/auth/v1/admin/users/${account.id}`, { admin: true });
        assert.equal(user.user_metadata?.kebab_multiplayer_fixture, fixtureTag);
        await request(`/auth/v1/admin/users/${account.id}`, { admin: true, method: "DELETE" });
        await request(`/auth/v1/admin/users/${account.id}`, { admin: true, status: 404 });
      }
      cleaned++;
    } catch {
      console.error(`Could not verify cleanup for synthetic account ${account.id}.`);
    }
  }
  console.log(`Synthetic account cleanup verified: ${cleaned}/${accounts.length}.`);
  if (!passed || cleaned !== accounts.length) process.exitCode = 1;
}
