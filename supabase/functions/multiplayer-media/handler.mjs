const bucket = "multiplayer-entry-files";
const legacyBuckets = new Set(["entry-images", "entry-files", "link-preview-images"]);
const maximumSize = 52_428_800;
const uuidPattern = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const objectPattern = /^[0-9a-f-]{36}\/[0-9a-f-]{36}\/payload$/;
const jwtPattern = /^[\w-]+\.[\w-]+\.[\w-]+$/;

class RequestError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
  }
}

function json(value, status = 200) {
  return Response.json(value, {
    status, headers: { "Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff" }
  });
}

function idParameter(url, name) {
  const value = url.searchParams.get(name);
  if (!value || !uuidPattern.test(value)) throw new RequestError(400, "invalid_id");
  return value.toLowerCase();
}

function authorizedObject(row) {
  if (!row || row.bucket_id !== bucket || !objectPattern.test(row.object_path)) {
    throw new RequestError(404, "media_unavailable");
  }
  return row;
}

async function uploadBytes(request, size) {
  const declared = request.headers.get("Content-Length");
  if (!Number.isInteger(size) || size < 0 || size > maximumSize ||
      (declared !== null && declared !== String(size))) {
    throw new RequestError(400, "invalid_size");
  }
  const bytes = new Uint8Array(size);
  let received = 0;
  const reader = request.body?.getReader();
  if (reader) {
    try {
      for (;;) {
        const { value, done } = await reader.read();
        if (done) break;
        if (received + value.length > size) {
          await reader.cancel();
          throw new RequestError(400, "invalid_size");
        }
        bytes.set(value, received);
        received += value.length;
      }
    } finally {
      reader.releaseLock();
    }
  }
  if (received !== size) throw new RequestError(400, "invalid_size");
  return bytes;
}

export function createMultiplayerMediaHandler({ origin, publicOrigin = origin, publishableKey, serviceKey, request = fetch }) {
  const upstream = new URL(origin).origin;
  const downloadOrigin = new URL(publicOrigin).origin;
  if (!publishableKey || !serviceKey) throw new Error("Missing media runtime credentials");

  const serviceHeaders = { apikey: serviceKey, Authorization: `Bearer ${serviceKey}` };
  function call(path, options) {
    return request(upstream + path, { ...options, redirect: "error", signal: AbortSignal.timeout(45_000) });
  }

  async function rpc(name, body = {}, authorization) {
    const headers = authorization
      ? { apikey: publishableKey, Authorization: authorization }
      : serviceHeaders;
    const response = await call(`/rest/v1/rpc/multiplayer_${name}`, {
      method: "POST",
      headers: { ...headers, "Content-Type": "application/json" },
      body: JSON.stringify(body)
    });
    if (response.status === 403 || response.status === 404) throw new RequestError(404, "media_unavailable");
    if (response.status === 409) throw new RequestError(409, "media_conflict");
    if (!response.ok) throw new RequestError(502, "media_service_unavailable");
    return response.status === 204 ? null : response.json();
  }

  async function actor(authorization) {
    const token = authorization?.startsWith("Bearer ") ? authorization.slice(7) : "";
    if (token.length > 8192 || !jwtPattern.test(token) || token === serviceKey || token === publishableKey) {
      throw new RequestError(401, "sign_in_required");
    }
    const response = await call("/auth/v1/user", { headers: { apikey: publishableKey, Authorization: authorization } });
    if (!response.ok) throw new RequestError(response.status >= 500 ? 502 : 401, "sign_in_required");
    const user = await response.json();
    if (!uuidPattern.test(user.id) || user.is_anonymous) throw new RequestError(401, "sign_in_required");
    return user.id;
  }

  async function finalize(actorID, uploadID, mutationID) {
    const attachmentID = await rpc("complete_media_upload", {
      p_actor_id: actorID, p_upload_id: uploadID, p_mutation_id: mutationID
    });
    if (!uuidPattern.test(attachmentID)) throw new RequestError(502, "media_service_unavailable");
    return json({ attachment_id: attachmentID });
  }

  async function upload(input, url, actorID) {
    const uploadID = idParameter(url, "upload_id");
    const mutationID = idParameter(url, "mutation_id");
    let rows;
    try {
      rows = await rpc("authorize_media_upload", { p_actor_id: actorID, p_upload_id: uploadID });
    } catch (error) {
      if (!(error instanceof RequestError) || error.status !== 404) throw error;
      // A committed upload can be retried with its original mutation ID.
      return finalize(actorID, uploadID, mutationID);
    }
    const object = authorizedObject(rows[0]);
    const bytes = await uploadBytes(input, object.byte_size);
    const stored = await call(`/storage/v1/object/${bucket}/${object.object_path}`, {
      method: "POST", headers: { ...serviceHeaders, "Content-Type": object.mime_type, "x-upsert": "false" },
      body: bytes
    });
    // Keep the original object after an interrupted response or concurrent retry.
    // Finalization also verifies the stored size and MIME type in PostgreSQL.
    if (!stored.ok && stored.status !== 409 && stored.status !== 400) {
      throw new RequestError(502, "media_upload_failed");
    }
    return finalize(actorID, uploadID, mutationID);
  }

  async function download(url, actorID) {
    const rows = await rpc("authorize_media_download", {
      p_actor_id: actorID, p_attachment_id: idParameter(url, "attachment_id")
    });
    const object = authorizedObject(rows[0]);
    const expiresIn = Math.min(object.max_age_seconds, 60);
    if (!Number.isInteger(expiresIn) || expiresIn <= 0) throw new RequestError(404, "media_unavailable");
    const response = await call(`/storage/v1/object/sign/${bucket}/${object.object_path}`, {
      method: "POST", headers: { ...serviceHeaders, "Content-Type": "application/json" },
      body: JSON.stringify({ expiresIn })
    });
    if (!response.ok) throw new RequestError(404, "media_unavailable");
    const { signedURL } = await response.json();
    if (typeof signedURL !== "string" || !signedURL.startsWith(`/object/sign/${bucket}/`)) {
      throw new RequestError(502, "media_service_unavailable");
    }
    const signed = new URL(`/storage/v1${signedURL}`, downloadOrigin);
    signed.searchParams.set("download", "");
    return json({ url: signed.href, expires_in: expiresIn });
  }

  async function cleanup(pendingRetirements) {
    const retirements = pendingRetirements ?? await rpc("pending_retirement_finalizations");
    for (const { user_id: userID } of retirements) {
      try {
        await purgeLegacyObjects(userID);
        await rpc("finalize_account_retirement", { p_user_id: userID });
      } catch {
        // A subsequent cleanup request can retry the incomplete retirement.
      }
    }
    await rpc("run_security_cleanup");
    const items = await rpc("media_cleanup_batch", { p_limit: 10 });
    let removedCount = 0;
    for (const item of items) {
      let removed = false;
      try {
        const object = authorizedObject(item);
        const response = await call(`/storage/v1/object/${bucket}`, {
          method: "DELETE", headers: { ...serviceHeaders, "Content-Type": "application/json" },
          body: JSON.stringify({ prefixes: [object.object_path] })
        });
        removed = response.ok;
      } catch {
        removed = false;
      }
      await rpc("media_cleanup_ack", {
        p_cleanup_id: item.cleanup_id, p_removed: removed, p_error_code: removed ? null : "storage_remove_failed"
      });
      if (removed) removedCount++;
    }
    return json({ leased: items.length, removed: removedCount });
  }

  async function purgeLegacyObjects(actorID) {
    // Inventory and remove actual bytes without exposing an object's name to
    // the client. Each page repeats against the remaining Storage inventory.
    for (let batch = 0; batch < 10; batch++) {
      const owned = await rpc("account_storage_objects", { p_user_id: actorID });
      if (!owned.length) break;
      const byBucket = new Map();
      for (const { bucket_id, object_path } of owned) {
        if (!legacyBuckets.has(bucket_id) || typeof object_path !== "string" || !object_path) {
          throw new RequestError(502, "account_storage_cleanup_failed");
        }
        const names = byBucket.get(bucket_id) ?? [];
        names.push(object_path);
        byBucket.set(bucket_id, names);
      }
      for (const [name, prefixes] of byBucket) {
        const removed = await call(`/storage/v1/object/${name}`, {
          method: "DELETE", headers: { ...serviceHeaders, "Content-Type": "application/json" },
          body: JSON.stringify({ prefixes })
        });
        if (!removed.ok) throw new RequestError(502, "account_storage_cleanup_failed");
      }
    }
  }

  async function retireAccount(url, actorID, authorization) {
    const mutationID = idParameter(url, "mutation_id");
    await purgeLegacyObjects(actorID);
    await rpc("prepare_account_deletion", { p_mutation_id: mutationID }, authorization);
    const deleted = await call(`/auth/v1/admin/users/${actorID}`, {
      method: "DELETE", headers: { ...serviceHeaders, "Content-Type": "application/json" },
      body: JSON.stringify({ should_soft_delete: true })
    });
    if (!deleted.ok) throw new RequestError(502, "account_retirement_pending");
    try {
      await purgeLegacyObjects(actorID);
      await rpc("finalize_account_retirement", { p_user_id: actorID });
      await cleanup();
    } catch {
      // Authorizations have already been revoked. Queued objects remain
      // eligible for the bounded cleanup worker.
      return json({ retired: true, cleanup_pending: true });
    }
    return json({ retired: true });
  }

  return async (input) => {
    try {
      if (input.method !== "POST") return json({ error: "method_not_allowed" }, 405);
      const url = new URL(input.url);
      const operation = url.pathname.split("/").at(-1);
      const authorization = input.headers.get("Authorization");
      if (operation === "cleanup") {
        const credential = authorization?.startsWith("Bearer ") ? authorization.slice(7) : "";
        if (credential.length > 8192 || !jwtPattern.test(credential)) {
          return json({ error: "media_unavailable" }, 404);
        }
        // Verify the caller's actual database role. A project service-role
        // JWT and the runtime's own service-role JWT may be different.
        let retirements;
        try {
          retirements = await rpc("pending_retirement_finalizations", {}, authorization);
        } catch {
          return json({ error: "media_unavailable" }, 404);
        }
        return await cleanup(retirements);
      }
      if (operation !== "upload" && operation !== "download" && operation !== "account-deletion") {
        return json({ error: "media_unavailable" }, 404);
      }
      const actorID = await actor(authorization);
      if (operation === "account-deletion") return await retireAccount(url, actorID, authorization);
      return operation === "upload" ? await upload(input, url, actorID) : await download(url, actorID);
    } catch (error) {
      if (error instanceof RequestError) return json({ error: error.message }, error.status);
      return json({ error: "media_service_unavailable" }, 502);
    }
  };
}
