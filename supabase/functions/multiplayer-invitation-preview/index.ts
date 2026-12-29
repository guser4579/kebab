import { buildPreviewHandler } from "./handler.mjs";

const origin = Deno.env.get("SUPABASE_URL")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const auth = { apikey: service, Authorization: `Bearer ${service}` };

Deno.serve(buildPreviewHandler({
  async lookup(token: string) {
    const response = await fetch(`${origin}/rest/v1/rpc/multiplayer_web_invitation_114`, {
      method: "POST",
      headers: { ...auth, "Content-Type": "application/json" },
      body: JSON.stringify({ p_opaque_token: token }),
      redirect: "error",
      signal: AbortSignal.timeout(8_000)
    });
    if (!response.ok) throw new Error("Preview lookup unavailable");
    return response.json();
  },
  async fetchAvatar(path: string) {
    const response = await fetch(`${origin}/storage/v1/object/authenticated/entry-images/${path}`, {
      headers: auth, redirect: "error", signal: AbortSignal.timeout(8_000)
    });
    if (!response.ok || Number(response.headers.get("Content-Length")) > 2_097_152) return null;
    return response.arrayBuffer();
  }
}));
