import { importPKCS8, SignJWT } from "npm:jose@6.2.2";
import { buildDispatcher } from "./handler.mjs";
import { buildDirectDispatcher } from "./direct.mjs";

const origin = Deno.env.get("SUPABASE_URL");
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
let signed: { value: string; created: number } | undefined;

async function configuration() {
  if (Deno.env.get("KEBAB_APNS_DISPATCH_ENABLED") !== "true") return null;
  const key = Deno.env.get("KEBAB_APNS_PRIVATE_KEY");
  const team = Deno.env.get("KEBAB_APNS_TEAM_ID");
  const keyID = Deno.env.get("KEBAB_APNS_KEY_ID");
  const environment = Deno.env.get("KEBAB_APNS_ENVIRONMENT");
  if (!key || !team || !keyID || !origin || !service ||
    (environment !== "sandbox" && environment !== "production")) return null;
  const now = Math.floor(Date.now() / 1000);
  if (!signed || now - signed.created >= 45 * 60) {
    const privateKey = await importPKCS8(key, "ES256");
    const value = await new SignJWT({})
      .setProtectedHeader({ alg: "ES256", kid: keyID })
      .setIssuer(team).setIssuedAt(now).sign(privateKey);
    signed = { value, created: now };
  }
  return {
    bearer: signed.value,
    topic: "com.sean.kebab",
    endpoint: environment === "production" ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com"
  };
}

async function rpc(name: string, body = {}) {
  const response = await fetch(`${origin}/rest/v1/rpc/${name}`, {
    method: "POST", redirect: "error", signal: AbortSignal.timeout(6_000),
    headers: { apikey: service!, authorization: `Bearer ${service}`, "content-type": "application/json" },
    body: JSON.stringify(body)
  });
  if (!response.ok) throw new Error("Notification delivery RPC unavailable");
  // PostgREST returns an empty 204 for a successful void RPC.
  if (response.status === 204) return null;
  return await response.json();
}

const secret = Deno.env.get("KEBAB_APNS_DISPATCH_SECRET");
const trace = (event: object) => console.log(JSON.stringify(event));
const invalidate = (token: string, before: string) => rpc("notification_invalidate_token_135", {
  p_token: token, p_before: before,
});

const legacyDispatch = buildDispatcher({
  secret,
  config: configuration,
  claim: () => rpc("notification_dispatch_135"),
  trace,
  invalidate,
  badgeClaim: () => rpc("notification_badge_wakes_137"),
  badgeSignaled: (device: { device_id: string; badge_binding: string; scan_at: string; badge_count: number }) =>
    rpc("notification_badge_signaled_137", {
      p_device: device.device_id, p_binding: device.badge_binding, p_scan: device.scan_at, p_count: device.badge_count,
  }),
});

const directDispatch = buildDirectDispatcher({
  secret,
  config: configuration,
  dueAt: (job: string) => rpc("notification_job_due_139", { p_job: job }),
  pending: () => rpc("notification_pending_jobs_139"),
  claim: (job: string) => rpc("notification_take_job_139", { p_job: job }),
  finish: (device: { route_id: string, request_id: string }, state: string, delay = 0) =>
    rpc("notification_finish_attempt_139", {
      p_route: device.route_id, p_request: device.request_id, p_state: state, p_retry_after_seconds: delay,
    }),
  invalidate,
  trace,
  defer: (task: Promise<void>) => EdgeRuntime.waitUntil(task),
});

Deno.serve(request => {
  const path = new URL(request.url).pathname;
  return path.endsWith("/direct-event") || path.endsWith("/direct-recovery")
    ? directDispatch(request) : legacyDispatch(request);
});
