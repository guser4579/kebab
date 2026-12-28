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

Deno.serve(buildShareEmailHandler({
  async prepare(authorization: string, body: object) {
    const response = await rpc("multiplayer_prepare_email_share", anon, authorization, body);
    const value = await response.json();
    return response.ok ? { id: value } : { error: response.status === 401 ? "401" : value.code };
  },
  async deliver({ id, email, opaqueToken }: { id: string; email: string; opaqueToken: string }) {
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
      body: JSON.stringify(inviteEmail({ from, email, inviteURL, opaqueToken }))
    });
    if (!response.ok) throw new Error("Email delivery unavailable");
  },
  async record(id: string) {
    const response = await rpc("multiplayer_record_email_share_sent", service, `Bearer ${service}`, { p_link_id: id });
    if (!response.ok || await response.json() !== true) throw new Error("Email receipt unavailable");
  }
}));
