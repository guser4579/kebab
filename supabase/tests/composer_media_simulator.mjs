// Simulator-only photo storage. The loopback PostgREST harness has the Storage
// catalog but no Storage HTTP server. Real authorization is checked separately
// by multiplayer_hosted_test.mjs. Run --serve before --seed-shared <three JPEGs>.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { readFile } from "node:fs/promises";
import { createServer, request } from "node:http";

process.env.KEBAB_LOCAL_GATEWAY_PORT = "55540";
const { call, createEntry, login } = await import("./multiplayer_live_test.mjs");
const local = "http://127.0.0.1:55540";
const port = Number(process.env.KEBAB_SIMULATOR_PHOTO_PORT ?? 55562);
assert([55562, 55564, 55568, 55570].includes(port));
const postgres = (sql, variables = []) => execFileSync("psql", [
  "-XAtq", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-p", "55538",
  "-U", "postgres", "-d", "postgres", ...variables.flatMap(value => ["-v", value])
], { input: sql, encoding: "utf8" }).trim();

const imageObject = /^\/storage\/v1\/object\/(sign\/)?(entry-files|entry-images)\/([0-9a-f-]{36})\/([0-9a-f-]{36}-\d+\.jpg)$/;

// The clipboard probe also posts a PDF and its existing JPEG thumbnail.
const qaDocument = /^\/storage\/v1\/object\/(sign\/)?(entry-files|entry-images)\/([0-9a-f-]{36})\/([0-9a-f-]{36}(?:\.pdf|-thumb\.jpg))$/;

function serve() {
  const photos = new Map();
  const tokens = new Map();
  let offline = false;
  let mediaMode = "normal";
  createServer(async (req, res) => {
    try {
      const path = new URL(req.url, local).pathname;
      if (path === "/__test/network/up" || path === "/__test/network/down") {
        offline = path.endsWith("/down");
        return res.end("OK");
      }
      const mediaFixture = /^\/__test\/media\/(normal|slow|fail)$/.exec(path);
      if ([55568, 55570].includes(port) && mediaFixture) {
        mediaMode = mediaFixture[1];
        return res.end("OK");
      }
      if (offline) return req.socket.destroy();

      const tokenPrefix = "/storage/v1/object/sign/composer-simulator/";
      if (path.startsWith(tokenPrefix)) {
        const token = path.slice(tokenPrefix.length);
        const key = tokens.get(token);
        const photo = photos.get(key);
        tokens.delete(token);
        if (!photo) return res.writeHead(404).end();
        if (port === 55568) {
          if (key.endsWith("-2.jpg")) return res.writeHead(404).end();
          if (mediaMode === "fail") return res.writeHead(503).end();
          if (mediaMode === "slow") await new Promise(resolve => setTimeout(resolve, 3000));
        }
        const mime = key.endsWith(".pdf") ? "application/pdf" : "image/jpeg";
        return res.writeHead(200, { "Content-Type": mime }).end(photo);
      }

      const match = imageObject.exec(path) ?? (port === 55570 ? qaDocument.exec(path) : null);
      if (match && req.method === "POST") {
        const [, sign, bucket, folder, filename] = match;
        const key = bucket + "/" + folder + "/" + filename;
        const jwt = /^Bearer (\S+)$/.exec(req.headers.authorization ?? "")?.[1];
        const claims = jwt?.split(".")[1];
        if (!claims) return res.writeHead(401).end();
        try { await call("/rest/v1/profiles?select=id&limit=1", {jwt}); }
        catch { return res.writeHead(401).end(); }
        const { sub: userID, email } = JSON.parse(Buffer.from(claims, "base64url"));
        if (!/^[0-9a-f-]{36}$/.test(userID) || !email?.endsWith("@kebab.example")) {
          return res.writeHead(403).end();
        }
        res.setHeader("Content-Type", "application/json");

        if (!sign) {
          if (userID !== folder || (filename.endsWith(".pdf") && bucket !== "entry-files")) {
            return res.writeHead(403).end();
          }
          if (port === 55570 && mediaMode === "fail" && filename.endsWith(".pdf")) {
            return res.writeHead(400).end(JSON.stringify({ statusCode: "400", message: "QA file upload rejection" }));
          }
          const chunks = [];
          for await (const chunk of req) chunks.push(chunk);
          let bytes = Buffer.concat(chunks);
          const contentType = req.headers["content-type"] ?? "";
          if (contentType.startsWith("multipart/form-data")) {
            const form = await new Response(bytes, { headers: { "Content-Type": contentType } }).formData();
            const file = form.get("");
            if (!(file instanceof File)) return res.writeHead(400).end();
            bytes = Buffer.from(await file.arrayBuffer());
          }
          if (bucket === "entry-files") {
            postgres(
              "insert into storage.objects (bucket_id, name, owner_id) values ('entry-files', :'path', :'owner') on conflict do nothing;",
              ["path=" + folder + "/" + filename, "owner=" + folder]
            );
          }
          photos.set(key, bytes);
          return res.end(JSON.stringify({ Key: key, Id: randomUUID() }));
        }

        if (!photos.has(key)) return res.writeHead(404).end();
        if (userID !== folder) {
          const reference = (bucket === "entry-files" ? "editor:" : "") + folder + "/" + filename;
          const replyMedia = bucket === "entry-files" ? await call("/rest/v1/rpc/kebab_editor_media_107", {
            jwt, method: "POST", body: {p_entry_id: filename.slice(0, 36)}
          }) : null;
          if (!replyMedia?.some(attachment => attachment.url === reference)) {
            const entries = await call("/rest/v1/rpc/multiplayer_feed_page_102", {jwt, method: "POST", body: {}});
            if (!entries.some(entry => [...(entry.attachments ?? []), ...(entry.editor_media ?? [])]
              .some(attachment => attachment.url === reference))) {
              return res.writeHead(403).end();
            }
          }
        }
        const token = randomUUID();
        tokens.set(token, key);
        return res.end(JSON.stringify({ signedURL: "/object/sign/composer-simulator/" + token }));
      }

      const upstream = request({ hostname: "127.0.0.1", port: 55560, path: req.url,
        method: req.method, headers: req.headers }, response => {
        if (req.method === "POST" && response.statusCode >= 400) {
          let body = "";
          response.on("data", chunk => { body += chunk; });
          response.on("end", () => {
            try { console.log(path, response.statusCode, JSON.parse(body).code ?? ""); }
            catch { console.log(path, response.statusCode); }
          });
        }
        res.writeHead(response.statusCode, response.headers);
        response.pipe(res);
      });
      upstream.on("error", () => res.destroy());
      req.pipe(upstream);
    } catch {
      if (!res.headersSent) res.writeHead(500);
      res.end();
    }
  }).listen(port, "127.0.0.1", () => console.log("Composer simulator photo gateway ready on " + port));
}

async function uploadPhotos(author, mutation, photos) {
  const attachments = [];
  for (const [index, photo] of photos.entries()) {
    const path = author.id + "/" + mutation + "-" + index + ".jpg";
    const response = await fetch("http://127.0.0.1:" + port + "/storage/v1/object/entry-files/" + path, {
      method: "POST", headers: { Authorization: "Bearer " + author.jwt, "Content-Type": "image/jpeg" },
      body: await readFile(photo)
    });
    assert(response.ok, "Local photo upload failed with HTTP " + response.status);
    attachments.push({type: "image", url: "editor:" + path});
  }
  return attachments;
}

async function seedShared(photos, layoutFixture = false, fixtureTitle) {
  assert(layoutFixture ? photos.length === 3 : [1, 3].includes(photos.length),
    "Pass three JPEG fixture paths, or one for a single-photo post.");
  const recipients = postgres(
    "select email from auth.users where email like '%-visual-104-%@kebab.example' order by email;"
  ).split("\n").filter(Boolean);
  assert(recipients.length >= 2, "Seed the local visual-104 fixtures first.");
  const author = await login("composer-gallery-" + randomUUID() + "@kebab.example");
  const content = fixtureTitle ?? (layoutFixture
    ? "**Gallery notes**\n\nOne more line.\n\n- [ ] Pack a pen"
    : photos.length === 1 ? "Shared single photo" : "Build 110 signed shared photos");
  const rpc = (name, body) => call("/rest/v1/rpc/" + name, {jwt: author.jwt, method: "POST", body});
  const mutation = randomUUID();
  const attachments = await uploadPhotos(author, mutation, photos);
  const root = await createEntry(call, author, content);
  let context;
  for (const email of recipients) {
    const result = await rpc("multiplayer_share_with_email", {
      p_entry_id: root, p_email: email, p_opaque_token: randomBytes(32).toString("base64url"),
      p_mutation_id: randomUUID()
    });
    context = result.context_id;
  }
  const [entry] = await call("/rest/v1/entries?select=revision&id=eq." + root, {jwt: author.jwt});
  await rpc("kebab_editor_update_107", {
    p_entry_id: root, p_expected_revision: entry.revision, p_content: content,
    p_mutation_id: mutation, p_attachments: attachments
  });
  if (layoutFixture) {
    const reply = randomUUID();
    await rpc("multiplayer_append_reply_107", {
      p_entry_id: reply, p_context_id: context, p_parent_id: root, p_mutation_id: reply,
      p_content: "**Gallery reply notes**\n\nThen refill.\n\n- [ ] Stow the bottle",
      p_attachments: await uploadPhotos(author, reply, photos.slice(0, 1))
    });
  }
  console.log("Seeded posted photos for the local visual test accounts.");
}

if (process.argv[2] === "--serve") serve();
else if (process.argv[2] === "--seed-shared") await seedShared(process.argv.slice(3));
else if (process.argv[2] === "--seed-gallery-layout") await seedShared(process.argv.slice(3), true);
else if (process.argv[2] === "--seed-premium-gallery") {
  assert.equal(port, 55568);
  await seedShared(process.argv.slice(3), false, "Build 117 photo recovery fixture");
}
