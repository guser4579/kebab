import assert from "node:assert/strict";
import { once } from "node:events";
import { deepLinkForInviteToken, inviteTokenFromLocation, inviteTokenFromPath } from "./public/assets/invite.js";
import { createInviteServer } from "./server.mjs";

const token = "5sVgNe44dNQ8qE8Eo8uBRK8cyVfAisWMhfXeJxKjXz4";
const privateFixtures = [
  "Sean's private launch notes",
  "user-a@example.invalid",
  "entry-98d0-private",
  "signed-storage.example.invalid"
];

assert.equal(inviteTokenFromPath(`/invite/${token}`), token);
assert.equal(inviteTokenFromLocation(new URL(`https://guser4579.github.io/kebab/#${token}`)), token);
assert.equal(inviteTokenFromLocation(new URL(`https://guser4579.github.io/kebab/?entry=private#${token}`)), null);
assert.equal(inviteTokenFromLocation(new URL(`https://guser4579.github.io/kebab/#${token}/extra`)), null);
for (const invalidPath of [
  "/",
  "/invite",
  "/invite/short",
  `/invite/${"a".repeat(42)}`,
  `/invite/${"a".repeat(44)}`,
  `/invite/${"a".repeat(42)}!`,
  `/invite/${token}/extra`,
  `/invite/${token}.json`,
  "/invite/%2e%2e",
  "/entry/98d0-private"
]) {
  assert.equal(inviteTokenFromPath(invalidPath), null, invalidPath);
}

assert.equal(inviteTokenFromLocation(new URL(`https://guser4579.github.io/kebab/other#${token}`)), null);

const deepLink = new URL(deepLinkForInviteToken(token));
assert.equal(deepLink.protocol, "kebab-multiplayer:");
assert.equal(deepLink.hostname, "invite");
assert.equal(deepLink.pathname, `/${token}`);
assert.equal(deepLink.search, "");
assert.equal(deepLink.hash, "");
assert.throws(() => deepLinkForInviteToken("entry-id=private"), TypeError);

const capturedOutput = [];
const originalLog = console.log;
const originalError = console.error;
console.log = (...values) => capturedOutput.push(values.join(" "));
console.error = (...values) => capturedOutput.push(values.join(" "));

const server = createInviteServer();
server.listen(0, "127.0.0.1");
await once(server, "listening");

try {
  const address = server.address();
  assert(address && typeof address !== "string");
  const base = `http://127.0.0.1:${address.port}`;

  const response = await fetch(`${base}/invite/${token}`);
  const html = await response.text();
  assert.equal(response.status, 200);
  assert.match(response.headers.get("x-robots-tag") ?? "", /noindex/);
  assert.match(response.headers.get("cache-control") ?? "", /no-store/);
  assert.match(response.headers.get("referrer-policy") ?? "", /no-referrer/);
  assert.match(html, /<meta name="robots" content="noindex,nofollow,noarchive,nosnippet,noimageindex">/);
  assert.doesNotMatch(html, new RegExp(token));
  assert.doesNotMatch(html, /Copy invitation|paste/i);
  assert.match(html, /Open in Kebab/);
  assert.match(html, /Get the Kebab beta/);
  const script = await fetch(`${base}/assets/invite.js?v=114`);
  assert.equal(script.status, 200);
  assert.doesNotMatch(await script.text(), /navigator.clipboard|innerHTML/);
  for (const fixture of privateFixtures) {
    assert.doesNotMatch(html, new RegExp(fixture.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")));
  }

  for (const invalidTarget of [
    "/invite/short",
    `/invite/${token}/extra`,
    `/invite/${token}?entry=private`,
    "/entry/98d0-private",
    "/not-found"
  ]) {
    const invalidResponse = await fetch(base + invalidTarget);
    assert.equal(invalidResponse.status, 404, invalidTarget);
    assert.match(invalidResponse.headers.get("x-robots-tag") ?? "", /noindex/);
    assert.doesNotMatch(await invalidResponse.text(), new RegExp(token));
  }
} finally {
  server.close();
  await once(server, "close");
  console.log = originalLog;
  console.error = originalError;
}

assert.equal(capturedOutput.length, 0);
assert(!capturedOutput.join(" ").includes(token));
originalLog("invite landing tests passed");
