import { buildShareEmailHandler, inviteEmail } from "./handler.mjs";

const origin = Deno.env.get("SUPABASE_URL")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

function rpc(name: string, apikey: string, authorization: string, body: object) {
  return fetch(`${origin}/rest/v1/rpc/${name}`, {
    method: "POST", redirect: "error", signal: AbortSignal.timeout(8_000),
    headers: { apikey, Authorization: authorization, "Content-Type": "application/json" },
    body: JSON.stringify(body)
  });
}

const share = buildShareEmailHandler({
  async prepare(authorization: string, body: object, invitation?: number) {
    const functionName = invitation === 114 ? "multiplayer_prepare_invitation_email_114"
      : invitation === 113 ? "multiplayer_prepare_invitation_email_113" : "multiplayer_prepare_email_share";
    const response = await rpc(functionName, anon, authorization, body);
    const value = await response.json();
    return response.ok ? { id: value } : { error: response.status === 401 ? "401" : value.code };
  },
  async deliver({ id, email, opaqueToken, invitation }: {
    id: string; email: string; opaqueToken: string; invitation?: number;
  }) {
    const key = Deno.env.get("KEBAB_SHARE_RESEND_KEY");
    const from = Deno.env.get("KEBAB_SHARE_FROM");
    const inviteURL = Deno.env.get("KEBAB_SHARE_INVITE_URL");
    if (!key || !from || !inviteURL) throw new Error("Email delivery unavailable");
    const response = await fetch("https://api.resend.com/emails", {
      method: "POST", redirect: "error", signal: AbortSignal.timeout(8_000),
      headers: {
        Authorization: `Bearer ${key}`, "Content-Type": "application/json",
        "Idempotency-Key": `kebab-entry-share/${id}`
      },
      body: JSON.stringify(inviteEmail({ from, email, inviteURL, opaqueToken, invitation }))
    });
    if (!response.ok) throw new Error("Email delivery unavailable");
  },
  async record(id: string, invitation?: number) {
    const functionName = invitation === 114 ? "multiplayer_record_invitation_sent_114"
      : invitation === 113 ? "multiplayer_record_invitation_sent_113" : "multiplayer_record_email_share_sent";
    const response = await rpc(functionName, service, `Bearer ${service}`, { p_link_id: id });
    if (!response.ok || await response.json() !== true) throw new Error("Email receipt unavailable");
  }
});

const avatarPath = /^[a-f0-9-]{36}\/avatar-[a-f0-9-]{36}\.jpg$/;
const avatarHeaders = { "Cache-Control": "private, no-store" };

async function invitationAvatar(request: Request) {
  if (request.method !== "POST") return new Response(null, { status: 405, headers: avatarHeaders });
  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) return new Response(null, { status: 401, headers: avatarHeaders });
  try {
    const raw = await request.text();
    const proof = raw.length < 256 ? JSON.parse(raw) : null;
    if (!proof) return new Response(null, { status: 400, headers: avatarHeaders });
    const response = await rpc("multiplayer_invitation_avatar_113", anon, authorization, {
      p_invite_id: proof.p_invite_id ?? null, p_opaque_token: proof.p_opaque_token ?? null
    });
    const path = response.ok ? await response.json() : null;
    if (typeof path !== "string" || !avatarPath.test(path)) {
      return new Response(null, { status: 404, headers: avatarHeaders });
    }
    // Stream only the authorized current avatar. No storage URL leaves this proxy.
    const image = await fetch(`${origin}/storage/v1/object/authenticated/entry-images/${path}`, {
      headers: { apikey: service, Authorization: `Bearer ${service}` },
      redirect: "error", signal: AbortSignal.timeout(8_000)
    });
    if (!image.ok) return new Response(null, { status: 404, headers: avatarHeaders });
    const bytes = await image.arrayBuffer();
    if (bytes.byteLength > 2_097_152) return new Response(null, { status: 413, headers: avatarHeaders });
    return new Response(bytes, { headers: { ...avatarHeaders, "Content-Type": "image/jpeg" } });
  } catch {
    return new Response(null, { status: 503, headers: avatarHeaders });
  }
}

Deno.serve(request => {
  const path = new URL(request.url).pathname;
  return path.endsWith("/avatar") ? invitationAvatar(request) : share(request);
});
