import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { test } from "node:test";
import { buildShareEmailHandler, inviteEmail } from "./handler.mjs";

const email = "new-recipient@example.invalid";
const id = randomUUID();
const requestBody = {
  p_entry_id: randomUUID(), p_email: email.toUpperCase(), p_mutation_id: randomUUID(),
  p_opaque_token: randomBytes(32).toString("base64url")
};
function share(body = requestBody, authorization = "Bearer signed-in-user") {
  return new Request("http://localhost/functions/v1/multiplayer-share-email", {
    method: "POST", headers: authorization ? { Authorization: authorization } : {},
    body: JSON.stringify(body)
  });
}

test("Direct grants and delivered invitations return the same success response", async () => {
  let deliveryID = id;
  const delivered = [];
  const recorded = [];
  const handler = buildShareEmailHandler({
    prepare: async (auth, params) => {
      assert.equal(auth, "Bearer signed-in-user");
      assert.equal(params.p_email, email);
      return { id: deliveryID };
    },
    deliver: async message => { delivered.push(message); },
    record: async value => { recorded.push(value); }
  });
  assert.deepEqual(await (await handler(share())).json(), { accepted: true });
  deliveryID = null;
  assert.deepEqual(await (await handler(share())).json(), { accepted: true });
  assert.deepEqual(delivered, [{ id, email, opaqueToken: requestBody.p_opaque_token, invitation: false }]);
  assert.deepEqual(recorded, [id]);
});

test("Rejected sharing and delivery failures never return success or a registration hint", async () => {
  let allowed = false;
  let calls = 0;
  const handler = buildShareEmailHandler({
    prepare: async () => allowed ? { id } : { error: "42501" },
    deliver: async () => { calls++; throw new Error("provider failure"); },
    record: async () => assert.fail("A failed delivery cannot be marked sent")
  });
  assert.equal((await handler(share(requestBody, null))).status, 401);
  assert.equal((await handler(share({ ...requestBody, p_email: "bad-address" }))).status, 400);
  assert.equal((await handler(share())).status, 403);
  assert.equal(calls, 0);
  allowed = true;
  const response = await handler(share());
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { code: "share_unavailable" });
  assert.equal(calls, 1);
});

test("Invitation copy preserves privacy and puts the opaque context in a fragment", () => {
  const inviteURL = "https://guser4579.github.io/kebab/";
  const opaqueToken = requestBody.p_opaque_token;
  const emailBody = inviteEmail({ from: "Kebab <invites@example.invalid>", email, inviteURL, opaqueToken });
  assert.match(emailBody.html, /create a Kebab account with this email address/);
  assert(emailBody.text.includes(`${inviteURL}#${opaqueToken}`));
  assert(!emailBody.html.includes(email));
  assert(!JSON.stringify(emailBody).includes(requestBody.p_entry_id));
  assert.throws(() => inviteEmail({ email, inviteURL, opaqueToken: "private <body>" }));
});

test("reusable invitation email preserves the fragment and does not prescribe an account", () => {
  const payload = inviteEmail({
    from: "sender@example.invalid", email: "recipient@example.invalid", invitation: 114, opaqueToken: requestBody.p_opaque_token,
    inviteURL: "https://guser4579.github.io/kebab/"
  });
  assert.match(payload.text, /accept in Kebab/i);
  assert.doesNotMatch(payload.text, /with this email address|one person/i);
});
