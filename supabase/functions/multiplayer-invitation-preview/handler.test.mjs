import assert from "node:assert/strict";
import { test } from "node:test";
import { buildPreviewHandler } from "./handler.mjs";

const token = "A".repeat(43);
const path = "12345678-1234-1234-1234-123456789abc/avatar-12345678-1234-1234-1234-123456789abc.jpg";
function call(handler, { suffix = "", method = "POST", origin = "https://guser4579.github.io", body = { token } } = {}) {
  return handler(new Request("https://example.invalid/invitation" + suffix, {
    method, headers: { Origin: origin }, body: method === "POST" ? JSON.stringify(body) : undefined
  }));
}

test("bearer preview returns only teaser fields and proxies the authorized profile photo", async () => {
  const handler = buildPreviewHandler({
    lookup: () => ({
      state: "pending", avatar_path: path, inviter: "Avery", teaser: "A synthetic entry",
      has_attachments: true, email: "unused", entry_id: "unused"
    }),
    fetchAvatar: lookupPath => {
      assert.equal(lookupPath, path);
      return new Uint8Array([2, 3, 4]);
    }
  });
  const response = await call(handler);
  assert.deepEqual(await response.json(), {
    state: "pending", inviter: "Avery", teaser: "A synthetic entry", has_attachments: true, has_avatar: true
  });
  assert.equal(response.headers.get("Cache-Control"), "private, no-store");
  assert.equal(response.headers.get("Access-Control-Allow-Origin"), "https://guser4579.github.io");
  const image = await call(handler, { suffix: "/avatar" });
  assert.equal(image.headers.get("Content-Type"), "image/jpeg");
  assert.deepEqual([...new Uint8Array(await image.arrayBuffer())], [2, 3, 4]);
});

test("anonymous preview allows only the intended site and never accepts or serves expired data", async () => {
  let lookups = 0;
  const handler = buildPreviewHandler({
    lookup: () => { lookups++; return { state: "expired", avatar_path: path, teaser: "hidden" }; },
    fetchAvatar: () => assert.fail("Expired invite authorized storage")
  });
  assert.equal((await call(handler, { origin: "https://other.invalid" })).status, 403);
  assert.equal((await call(handler, { method: "GET" })).status, 405);
  assert.equal((await call(handler, { method: "OPTIONS" })).status, 204);
  assert.equal((await call(handler, { body: { token: "A".repeat(500) } })).status, 400);
  assert.equal(lookups, 0);
  assert.deepEqual(await (await call(handler)).json(), { state: "expired" });
  assert.equal((await call(handler, { suffix: "/avatar" })).status, 404);
});
