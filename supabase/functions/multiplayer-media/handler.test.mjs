import assert from "node:assert/strict";
import { test } from "node:test";
import { createMultiplayerMediaHandler } from "./handler.mjs";

const origin = "https://project.example";
const actor = "10000000-0000-4000-8000-000000000001";
const uploadID = "10000000-0000-4000-8000-000000000002";
const attachment = "10000000-0000-4000-8000-000000000003";
const mutation = "10000000-0000-4000-8000-000000000004";
const bucket = "multiplayer-entry-files";
const object = { bucket_id: bucket, object_path: `${actor}/${attachment}/payload` };
const session = "test.user.token";
const service = "test.service.token";
const operator = "independent.service.token";

function fixture(respond, publicOrigin = origin) {
  const calls = [];
  const handle = createMultiplayerMediaHandler({
    origin, publicOrigin, publishableKey: "test-publishable", serviceKey: service,
    request(url, options) {
      const path = new URL(url).pathname;
      calls.push(path);
      assert.equal(options.redirect, "error");
      if (path === "/auth/v1/user") {
        assert.equal(options.headers.Authorization, `Bearer ${session}`);
        return Response.json({ id: actor, is_anonymous: false });
      }
      if (path.endsWith("/multiplayer_pending_retirement_finalizations") && options.headers.apikey === "test-publishable") {
        return options.headers.Authorization === `Bearer ${operator}`
          ? Response.json([])
          : Response.json({}, { status: 403 });
      }
      assert.equal(options.headers.Authorization,
        `Bearer ${path.endsWith("/multiplayer_prepare_account_deletion") ? session : service}`);
      return respond(path, options);
    }
  });
  return { handle, calls };
}

function edgeRequest(operation, query = "", body, token = session) {
  const headers = token ? { Authorization: `Bearer ${token}` } : {};
  return new Request(`${origin}/functions/v1/multiplayer-media/${operation}${query}`, { method: "POST", body, headers });
}

test("an authenticated download receives an authorized 60-second URL", async () => {
  const publicOrigin = "https://public-project.example";
  const { handle } = fixture((path, options) => {
    if (path === "/rest/v1/rpc/multiplayer_authorize_media_download") {
      assert.deepEqual(JSON.parse(options.body), { p_actor_id: actor, p_attachment_id: attachment });
      return Response.json([{ ...object, max_age_seconds: 300 }]);
    }
    assert.equal(path, `/storage/v1/object/sign/${bucket}/${object.object_path}`);
    assert.deepEqual(JSON.parse(options.body), { expiresIn: 60 });
    return Response.json({ signedURL: `/object/sign/${bucket}/${object.object_path}?token=signed` });
  }, publicOrigin);
  const response = await handle(edgeRequest("download", `?attachment_id=${attachment}`));
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("cache-control"), "private, no-store");
  const result = await response.json();
  assert.equal(result.expires_in, 60);
  assert.equal(new URL(result.url).origin, publicOrigin);
  assert(new URL(result.url).searchParams.has("download"));
});

test("denied members and missing sessions cannot reach the signer", async () => {
  const { handle, calls } = fixture((path) => {
    assert.equal(path, "/rest/v1/rpc/multiplayer_authorize_media_download");
    return Response.json([]);
  });
  const query = `?attachment_id=${attachment}`;
  assert.equal((await handle(edgeRequest("download", query, null, ""))).status, 401);
  assert.equal((await handle(edgeRequest("download", query))).status, 404);
  assert.deepEqual(calls, ["/auth/v1/user", "/rest/v1/rpc/multiplayer_authorize_media_download"]);
});

test("upload verifies the byte count and finalizes a non-overwriting object", async () => {
  const { handle, calls } = fixture((path, options) => {
    if (path === "/rest/v1/rpc/multiplayer_authorize_media_upload") {
      assert.deepEqual(JSON.parse(options.body), { p_actor_id: actor, p_upload_id: uploadID });
      return Response.json([{ ...object, byte_size: 5, mime_type: "text/plain" }]);
    }
    if (path.startsWith("/storage/v1/object/")) {
      assert.equal(path, `/storage/v1/object/${bucket}/${object.object_path}`);
      assert.equal(options.headers["x-upsert"], "false");
      assert.equal(Buffer.from(options.body).toString(), "hello");
      return Response.json({ Key: "already uploaded" }, { status: 409 });
    }
    assert.equal(path, "/rest/v1/rpc/multiplayer_complete_media_upload");
    assert.deepEqual(JSON.parse(options.body), {
      p_actor_id: actor, p_upload_id: uploadID, p_mutation_id: mutation
    });
    return Response.json(attachment);
  });
  const query = `?upload_id=${uploadID}&mutation_id=${mutation}`;
  assert.equal((await handle(edgeRequest("upload", query, "too long"))).status, 400);
  assert(!calls.some((path) => path.startsWith("/storage/")));
  const result = await handle(edgeRequest("upload", query, "hello"));
  assert.deepEqual(await result.json(), { attachment_id: attachment });
});

test("cleanup is service-only and removes only leased multiplayer paths", async () => {
  const { handle, calls } = fixture((path, options) => {
    if (path.endsWith("/multiplayer_pending_retirement_finalizations")) return Response.json([]);
    if (path.endsWith("/multiplayer_run_security_cleanup")) return Response.json({});
    if (path.endsWith("/multiplayer_media_cleanup_batch")) {
      return Response.json([{ ...object, cleanup_id: attachment }]);
    }
    if (path === `/storage/v1/object/${bucket}`) {
      assert.equal(options.method, "DELETE");
      assert.deepEqual(JSON.parse(options.body), { prefixes: [object.object_path] });
      return Response.json([]);
    }
    assert.equal(path, "/rest/v1/rpc/multiplayer_media_cleanup_ack");
    assert.deepEqual(JSON.parse(options.body), {
      p_cleanup_id: attachment, p_removed: true, p_error_code: null
    });
    return new Response(null, { status: 204 });
  });
  assert.equal((await handle(edgeRequest("cleanup"))).status, 404);
  assert.deepEqual(calls, ["/rest/v1/rpc/multiplayer_pending_retirement_finalizations"]);
  const response = await handle(edgeRequest("cleanup", "", null, operator));
  assert.deepEqual(await response.json(), { leased: 1, removed: 1 });
});

test("account retirement prepares as the caller and soft-deletes only that Auth identity", async () => {
  const { handle, calls } = fixture((path, options) => {
    if (path.endsWith("/multiplayer_account_storage_objects")) {
      assert.deepEqual(JSON.parse(options.body), { p_user_id: actor });
      return Response.json([]);
    }
    if (path.endsWith("/multiplayer_prepare_account_deletion")) {
      assert.deepEqual(JSON.parse(options.body), { p_mutation_id: mutation });
      return Response.json({ prepared: true });
    }
    if (path === `/auth/v1/admin/users/${actor}`) {
      assert.equal(options.method, "DELETE");
      assert.deepEqual(JSON.parse(options.body), { should_soft_delete: true });
      return Response.json({});
    }
    if (path.endsWith("/multiplayer_finalize_account_retirement")) {
      assert.deepEqual(JSON.parse(options.body), { p_user_id: actor });
      return Response.json({ finalized: true });
    }
    if (path.endsWith("/multiplayer_pending_retirement_finalizations")) return Response.json([]);
    if (path.endsWith("/multiplayer_run_security_cleanup")) return Response.json({});
    assert(path.endsWith("/multiplayer_media_cleanup_batch"));
    return Response.json([]);
  });
  const response = await handle(edgeRequest("account-deletion", `?mutation_id=${mutation}&user_id=${attachment}`));
  assert.deepEqual(await response.json(), { retired: true });
  assert(calls.indexOf("/rest/v1/rpc/multiplayer_prepare_account_deletion") <
    calls.indexOf(`/auth/v1/admin/users/${actor}`));
});
