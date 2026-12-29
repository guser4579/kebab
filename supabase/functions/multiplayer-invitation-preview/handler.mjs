const pagesOrigin = "https://guser4579.github.io";
const opaqueToken = /^[A-Za-z0-9_-]{43}$/;
const avatarPath = /^[a-f0-9-]{36}\u002favatar-[a-f0-9-]{36}\.jpg$/;
const cacheHeaders = {
  "Cache-Control": "private, no-store",
  "Referrer-Policy": "no-referrer",
  "X-Content-Type-Options": "nosniff"
};

export function buildPreviewHandler({ lookup, fetchAvatar }) {
  return async request => {
    const headers = new Headers(cacheHeaders);
    const origin = request.headers.get("Origin");
    if (origin !== null && origin !== pagesOrigin) return new Response(null, { status: 403, headers });
    if (origin) {
      headers.set("Access-Control-Allow-Origin", pagesOrigin);
      headers.set("Vary", "Origin");
    }
    if (request.method === "OPTIONS") {
      headers.set("Access-Control-Allow-Methods", "POST, OPTIONS");
      headers.set("Access-Control-Allow-Headers", "Content-Type");
      return new Response(null, { status: 204, headers });
    }
    if (request.method !== "POST") return new Response(null, { status: 405, headers });
    if (Number(request.headers.get("Content-Length")) > 192) return new Response(null, { status: 400, headers });
    try {
      const reader = request.body?.getReader();
      const chunks = [];
      let size = 0;
      while (reader) {
        const chunk = await reader.read();
        if (chunk.done) break;
        size += chunk.value.byteLength;
        if (size > 192) {
          await reader.cancel();
          return new Response(null, { status: 400, headers });
        }
        chunks.push(chunk.value);
      }
      const { token } = JSON.parse(await new Blob(chunks).text());
      if (typeof token !== "string" || !opaqueToken.test(token)) {
        return Response.json({ state: "unavailable" }, { headers });
      }
      const result = await lookup(token);
      const path = result?.state === "pending" && typeof result.avatar_path === "string" &&
        avatarPath.test(result.avatar_path) ? result.avatar_path : null;
      if (new URL(request.url).pathname.endsWith("/avatar")) {
        if (!path) return new Response(null, { status: 404, headers });
        const bytes = await fetchAvatar(path);
        if (!bytes || bytes.byteLength > 2_097_152) return new Response(null, { status: 404, headers });
        headers.set("Content-Type", "image/jpeg");
        return new Response(bytes, { headers });
      }
      if (result?.state !== "pending") {
        return Response.json({ state: result?.state === "expired" ? "expired" : "unavailable" }, { headers });
      }
      return Response.json({
        state: "pending", inviter: result.inviter, teaser: result.teaser,
        has_attachments: result.has_attachments === true, has_avatar: path !== null
      }, { headers });
    } catch (error) {
      if (error instanceof SyntaxError) return new Response(null, { status: 400, headers });
      return new Response(null, { status: 503, headers });
    }
  };
}
