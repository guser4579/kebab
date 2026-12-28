// Local gateway for real GoTrue and PostgREST processes. There are no
// simulated endpoints. The in-memory signing key is scoped to this run.
import { spawn, spawnSync } from "node:child_process";
import { createHmac, randomBytes } from "node:crypto";
import { createServer, request } from "node:http";

const authExecutable = process.argv[2];
if (!authExecutable) throw new Error("Pass the local GoTrue binary as the first argument");

const gateway = Number(process.env.KEBAB_LOCAL_GATEWAY_PORT ?? 55440);
if (!Number.isInteger(gateway) || gateway < 1026 || gateway > 65531) {
  throw new Error("Use a valid gateway port with room for the adjacent fixture services.");
}
const authPort = gateway + 1;
const restPort = gateway + 2;
const mailPort = gateway + 3;
const smtpPort = gateway + 4;
const db = `postgresql://postgres@127.0.0.1:${gateway - 2}/postgres?sslmode=disable`;
const origin = `http://127.0.0.1:${gateway}`;
const secret = randomBytes(48).toString("hex");
const authEnv = {
  ...process.env,
  API_EXTERNAL_URL: `${origin}/auth/v1`,
  GOTRUE_SITE_URL: origin,
  GOTRUE_API_HOST: "127.0.0.1",
  GOTRUE_API_PORT: String(authPort),
  GOTRUE_DB_DRIVER: "postgres",
  GOTRUE_DB_DATABASE_URL: `${db}&search_path=auth%2Cpublic`,
  GOTRUE_JWT_SECRET: secret,
  GOTRUE_JWT_AUD: "authenticated",
  GOTRUE_JWT_DEFAULT_GROUP_NAME: "authenticated",
  GOTRUE_EXTERNAL_EMAIL_ENABLED: "true",
  GOTRUE_MAILER_OTP_LENGTH: "6",
  GOTRUE_SMTP_HOST: "127.0.0.1",
  GOTRUE_SMTP_PORT: String(smtpPort),
  GOTRUE_SMTP_ADMIN_EMAIL: "local@kebab.example",
  GOTRUE_SMTP_MAX_FREQUENCY: "0",
  GOTRUE_RATE_LIMIT_EMAIL_SENT: "100",
  GOTRUE_MAILER_TEMPLATES_CONFIRMATION: `${origin}/otp-template`,
  GOTRUE_MAILER_TEMPLATES_MAGIC_LINK: `${origin}/otp-template`
};

const services = [];
function start(command, args, env) {
  const child = spawn(command, args, { env, stdio: ["ignore", "ignore", "inherit"] });
  child.on("error", (error) => {
    console.error(error.message);
    stop(1);
  });
  child.on("exit", (code) => {
    if (!stopping) {
      console.error(`${command} stopped with code ${code}`);
      stop(1);
    }
  });
  services.push(child);
  return child;
}
let stopping = false;
function stop(code = 0) {
  stopping = true;
  for (const child of services) child.kill("SIGTERM");
  server.close(() => process.exit(code));
}
process.once("SIGTERM", () => stop());
process.once("SIGINT", () => stop());

const server = createServer((req, res) => {
  if (req.url === "/otp-template") {
    res.writeHead(200, { "Content-Type": "text/html" });
    res.end("<p>Kebab sign-in code: {{ .Token }}</p>");
    return;
  }
  const route = /^\/(auth|rest)\/v1(\/.*)$/.exec(req.url ?? "");
  if (!route) { res.writeHead(404).end(); return; }
  const upstream = request({
    hostname: "127.0.0.1", port: route[1] === "auth" ? authPort : restPort,
    path: route[2], method: req.method, headers: req.headers
  }, (result) => {
    res.writeHead(result.statusCode, result.headers);
    result.pipe(res);
  });
  upstream.on("error", () => res.writeHead(503).end());
  req.pipe(upstream);
});

// Only the anonymous token is for the simulator. The database authenticator
// can switch only into anon/authenticated, and the gateway only binds loopback.
function anonymousToken() {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const message = `${encode({ alg: "HS256", typ: "JWT" })}.${encode({
    role: "anon", exp: Math.floor(Date.now() / 1000) + 86400
  })}`;
  return `${message}.${createHmac("sha256", secret).update(message).digest("base64url")}`;
}

const migrated = spawnSync(authExecutable, ["migrate"], {
  env: { ...authEnv, GOTRUE_DB_DATABASE_URL: db }, stdio: "inherit"
});
if (migrated.status !== 0) process.exit(1);
server.listen(gateway, "127.0.0.1", () => {
  start("mailpit", ["--listen", `127.0.0.1:${mailPort}`, "--smtp", `127.0.0.1:${smtpPort}`], process.env);
  start(authExecutable, ["serve"], authEnv);
  start("postgrest", [], {
    ...process.env,
    PGRST_DB_URI: db.replace("//postgres@", "//authenticator@"),
    PGRST_DB_ANON_ROLE: "anon", PGRST_DB_SCHEMAS: "public",
    PGRST_JWT_SECRET: secret, PGRST_SERVER_HOST: "127.0.0.1", PGRST_SERVER_PORT: String(restPort)
  });
  console.log(`KEBAB_MULTIPLAYER_SUPABASE_URL=${origin}`);
  console.log(`KEBAB_MULTIPLAYER_SUPABASE_KEY=${anonymousToken()}`);
  console.log(`Mailpit at http://127.0.0.1:${mailPort}`);
});
