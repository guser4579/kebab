import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";

const project = "bjhyaqjimicxtgulvnrl";
const componentNames = [
  "20261228_multiplayer_v1.sql",
  "20261229_multiplayer_direct_share.sql",
  "20261230090000_multiplayer_v1_hosted_compat.sql",
  "20261231090000_multiplayer_v1_security_hardening.sql",
  "20261231101500_multiplayer_v1_account_retirement.sql",
  "20261231103000_multiplayer_v1_read_projections.sql"
];
const edge = "multiplayer-media";
const sha256 = (text) => createHash("sha256").update(text).digest("hex");
const [mode, target, reviewedHash] = process.argv.slice(2);
const revisionPatch = mode?.startsWith("--patch-");
const client99 = mode?.startsWith("--client-99-");
const client100 = mode?.startsWith("--client-100-");
const client101 = mode?.startsWith("--client-101-");
const client102 = mode?.startsWith("--client-102-");
const client107 = mode?.startsWith("--client-107-");
const client113 = mode?.startsWith("--client-113-");
const client114 = mode?.startsWith("--client-114-");
const client119 = mode?.startsWith("--client-119-");
const client118 = mode?.startsWith("--client-118-");
const activityAuthorization = mode?.startsWith("--activity-authorization-");
const activityCenter = mode?.startsWith("--activity-center-");
const sharedActivity = mode?.startsWith("--shared-activity-130-");
const directAlertActivation = mode?.startsWith("--direct-alert-activation-139-");
const directAlerts = mode?.startsWith("--direct-alerts-139-");
const notificationLatency = mode?.startsWith("--notification-latency-138-");
const appIconBadge = mode?.startsWith("--app-icon-badge-137-");
const shareLinkActivity = mode?.startsWith("--share-link-activity-136-");
const device147 = mode?.startsWith("--device-refinement-147-");
const reliability146 = mode?.startsWith("--reliability-146-");
const notificationDelivery = mode?.startsWith("--notification-delivery-");
const activityPolish = mode?.startsWith("--activity-polish-128-");
const reactionActivity = mode?.startsWith("--reaction-activity-");
const invitePreview = mode?.endsWith("-invitation-preview");
const notificationDispatch = mode?.endsWith("-notification-dispatch");
const shareEmail = mode?.endsWith("-share-email");

function token() {
  return process.env.SUPABASE_ACCESS_TOKEN ?? execFileSync(
    "/usr/bin/security", ["find-generic-password", "-s", "Supabase CLI", "-w"],
    { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }
  ).trim();
}

async function api(auth, path, options) {
  const response = await fetch(`https://api.supabase.com/v1/projects/${project}${path}`, {
    ...options, redirect: "error", signal: AbortSignal.timeout(120_000),
    headers: { Authorization: `Bearer ${auth}`, ...options?.headers }
  });
  if (!response.ok) throw new Error(`Management API ${path} returned HTTP ${response.status}`);
  return response.json();
}

async function migrationPlan() {
  const statements = ["set local lock_timeout = '5s';", "set local statement_timeout = '2min';"];
  const components = [];
  let selected = componentNames;
  if (revisionPatch) selected = ["20261231110000_multiplayer_v1_http_conflicts.sql"];
  if (client99) selected = ["20261231120000_multiplayer_client_99.sql"];
  if (client100) selected = ["20261231130000_multiplayer_client_100.sql"];
  if (client101) selected = [
    "20261231140000_multiplayer_client_101_identity.sql",
    "20261231141500_multiplayer_client_101_email.sql"
  ];
  if (client102) selected = ["20261231150000_multiplayer_client_102.sql"];
  if (client107) selected = ["20261231160000_multiplayer_composer_107.sql"];
  if (client113) selected = ["20261231170000_multiplayer_invitation_113.sql"];
  if (client114) selected = ["20261231180000_multiplayer_invitation_114.sql"];
  if (client119) selected = ["20261231200000_multiplayer_legacy_invitation_media_119.sql"];
  if (client118) selected = ["20261231190000_multiplayer_invitation_media_118.sql"];
  if (activityAuthorization) selected = ["20261231210000_multiplayer_activity_authorization.sql"];
  if (activityCenter) selected = ["20261231220000_multiplayer_activity_center_125.sql"];
  if (sharedActivity) selected = ["20270101010000_shared_feed_activity_130.sql"];
  if (directAlertActivation) selected = ["20270101061000_direct_alert_activation_139.sql"];
  if (directAlerts) selected = ["20270101060000_direct_alerts_139.sql"];
  if (notificationLatency) selected = ["20270101050000_notification_latency_138.sql"];
  if (appIconBadge) selected = ["20270101040000_app_icon_badge_137.sql"];
  if (shareLinkActivity) selected = ["20270101030000_shared_activity_136.sql"];
  if (notificationDelivery) selected = ["20270101020000_notification_delivery_135.sql"];
  if (activityPolish) selected = ["20270101000000_reminder_activity_cutover_128.sql"];
  if (device147) selected = ["20270101080000_share_links_and_reminder_ack_147.sql"];
  if (reliability146) selected = ["20270101070000_reminder_feed_and_private_root_146.sql"];
  if (reactionActivity) selected = ["20261231230000_reactions_activity_127.sql"];
  for (const name of selected) {
    const source = await readFile(new URL(`../migrations/${name}`, import.meta.url), "utf8");
    const transaction = /^\s*begin;\s*([\s\S]*?)\s*commit;\s*$/i.exec(source);
    if (!transaction) throw new Error(`Unexpected transaction boundary in ${name}`);
    const digest = sha256(source);
    components.push({ name, sha256: digest });
    statements.push(`-- ${name} SHA-256 ${digest}\n${transaction[1]}`);
  }
  statements.push("notify pgrst, 'reload schema';");
  const query = statements.join("\n\n") + "\n";
  const digest = sha256(query);
  let prefix = "kebab_multiplayer_v1_hosted";
  if (revisionPatch) prefix = "kebab_multiplayer_v1_http_conflicts";
  if (client99) prefix = "kebab_multiplayer_client_99";
  if (client100) prefix = "kebab_multiplayer_client_100";
  if (client101) prefix = "kebab_multiplayer_client_101";
  if (client102) prefix = "kebab_multiplayer_client_102";
  if (client107) prefix = "kebab_multiplayer_composer_107";
  if (client113) prefix = "kebab_multiplayer_invitation_113";
  if (client114) prefix = "kebab_multiplayer_invitation_114";
  if (client119) prefix = "kebab_multiplayer_legacy_invitation_media_119";
  if (client118) prefix = "kebab_multiplayer_invitation_media_118";
  if (activityAuthorization) prefix = "kebab_multiplayer_activity_authorization";
  if (activityCenter) prefix = "kebab_multiplayer_activity_center_125";
  if (sharedActivity) prefix = "kebab_shared_feed_activity_130";
  if (directAlertActivation) prefix = "kebab_direct_alert_activation_139";
  if (directAlerts) prefix = "kebab_direct_alerts_139";
  if (notificationLatency) prefix = "kebab_notification_latency_138";
  if (appIconBadge) prefix = "kebab_app_icon_badge_137";
  if (shareLinkActivity) prefix = "kebab_share_link_activity_136";
  if (notificationDelivery) prefix = "kebab_notification_delivery_135";
  if (activityPolish) prefix = "kebab_reminder_activity_cutover_128";
  if (device147) prefix = "kebab_share_links_and_reminder_ack_147";
  if (reliability146) prefix = "kebab_reminder_feed_and_private_root_146";
  if (reactionActivity) prefix = "kebab_reactions_activity_127";
  return { query, sha256: digest, components, name: `${prefix}_${digest.slice(0, 12)}` };
}

async function verifyApplied(auth, name) {
  const applied = await api(auth, "/database/migrations");
  return applied.find((row) => row.name === name);
}

async function edgeSource() {
  const functionName = notificationDispatch ? "notification-dispatch" : invitePreview ? "multiplayer-invitation-preview" : shareEmail ? "multiplayer-share-email" : edge;
  const names = ["index.ts", "handler.mjs"];
  if (notificationDispatch) names.push("direct.mjs");
  const sources = await Promise.all(names.map((name) => readFile(
    new URL(`../functions/${functionName}/${name}`, import.meta.url), "utf8"
  )));
  const files = names.map((name, index) => ({ name, source: sources[index] }));
  return { functionName, files, sha256: sha256(JSON.stringify(files)) };
}

if (mode === "--maintenance") {
  if (target !== project) throw new Error("Pass the exact hosted project ref.");
  const keys = await api(token(), "/api-keys?reveal=true");
  const service = keys.find((key) => key.type === "legacy" && key.name === "service_role")?.api_key;
  if (!service) throw new Error("Existing service-role credential unavailable.");
  const response = await fetch(`https://${project}.supabase.co/functions/v1/${edge}/cleanup`, {
    method: "POST", redirect: "error", signal: AbortSignal.timeout(120_000),
    headers: { apikey: service, Authorization: `Bearer ${service}` }
  });
  if (!response.ok) throw new Error(`Multiplayer maintenance returned HTTP ${response.status}.`);
  const { leased, removed } = await response.json();
  console.log(JSON.stringify({ leased, removed }));
} else if (mode === "--edge-plan" || mode === "--plan-share-email" || mode === "--plan-invitation-preview" || mode === "--plan-notification-dispatch") {
  const { functionName, files, sha256 } = await edgeSource();
  console.log(JSON.stringify({ name: functionName, files: files.map((file) => file.name), sha256 }, null, 2));
} else if (["--deploy-edge", "--bundle-edge", "--deploy-share-email", "--bundle-share-email", "--deploy-invitation-preview", "--bundle-invitation-preview", "--deploy-notification-dispatch", "--bundle-notification-dispatch"].includes(mode)) {
  const { functionName, files, sha256 } = await edgeSource();
  if (target !== project || reviewedHash !== sha256) throw new Error("Project and reviewed Edge hash must match.");
  const auth = token();
  const metadata = { name: functionName, entrypoint_path: "index.ts", verify_jwt: !invitePreview && !notificationDispatch };
  const body = new FormData();
  body.append("metadata", JSON.stringify(metadata));
  for (const { name, source } of files) body.append("file", new Blob([source]), name);
  const options = new URLSearchParams({ slug: functionName });
  if (mode.startsWith("--bundle-")) options.set("bundleOnly", "1");
  const result = await api(auth, `/functions/deploy?${options}`, { method: "POST", body });
  console.log(JSON.stringify({ name: functionName, status: result.status, version: result.version, sha256 }));
} else {
  const { query, name, sha256, components } = await migrationPlan();
  if (["--sql", "--patch-sql", "--client-99-sql", "--client-100-sql", "--client-101-sql", "--client-102-sql", "--client-107-sql", "--client-113-sql", "--client-114-sql", "--client-118-sql", "--client-119-sql", "--activity-authorization-sql", "--activity-center-sql", "--reaction-activity-sql", "--activity-polish-128-sql", "--shared-activity-130-sql", "--notification-delivery-sql", "--share-link-activity-136-sql", "--app-icon-badge-137-sql", "--notification-latency-138-sql", "--direct-alerts-139-sql", "--direct-alert-activation-139-sql", "--reliability-146-sql", "--device-refinement-147-sql"].includes(mode)) {
    process.stdout.write(query);
  } else if (["--plan", "--patch-plan", "--client-99-plan", "--client-100-plan", "--client-101-plan", "--client-102-plan", "--client-107-plan", "--client-113-plan", "--client-114-plan", "--client-118-plan", "--client-119-plan", "--activity-authorization-plan", "--activity-center-plan", "--reaction-activity-plan", "--activity-polish-128-plan", "--shared-activity-130-plan", "--notification-delivery-plan", "--share-link-activity-136-plan", "--app-icon-badge-137-plan", "--notification-latency-138-plan", "--direct-alerts-139-plan", "--direct-alert-activation-139-plan", "--reliability-146-plan", "--device-refinement-147-plan"].includes(mode)) {
    console.log(JSON.stringify({ name, sha256, components }, null, 2));
  } else if (["--apply", "--patch-apply", "--client-99-apply", "--client-100-apply", "--client-101-apply", "--client-102-apply", "--client-107-apply", "--client-113-apply", "--client-114-apply", "--client-118-apply", "--client-119-apply", "--activity-authorization-apply", "--activity-center-apply", "--reaction-activity-apply", "--activity-polish-128-apply", "--shared-activity-130-apply", "--notification-delivery-apply", "--share-link-activity-136-apply", "--app-icon-badge-137-apply", "--notification-latency-138-apply", "--direct-alerts-139-apply", "--direct-alert-activation-139-apply", "--reliability-146-apply", "--device-refinement-147-apply"].includes(mode)) {
    if (target !== project || reviewedHash !== sha256) throw new Error("Project and reviewed SQL hash must match.");
    const auth = token();
    if (!await verifyApplied(auth, name)) {
      await api(auth, "/database/migrations", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name, query })
      });
    }
    const applied = await verifyApplied(auth, name);
    if (!applied) throw new Error("Could not verify the migration ledger.");
    console.log(JSON.stringify({ name, version: applied.version, sha256, components }, null, 2));
  } else {
    throw new Error("Use a migration plan/SQL/apply mode, an Edge deployment mode or --maintenance.");
  }
}
