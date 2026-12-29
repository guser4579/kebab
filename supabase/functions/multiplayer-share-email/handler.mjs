const uuid = /^[a-f\d]{8}-(?:[a-f\d]{4}-){3}[a-f\d]{12}$/i;
const token = /^[A-Za-z0-9_-]{43}$/;
const reply = (status, code) => Response.json(code ? { code } : { accepted: true }, {
  status, headers: { "Cache-Control": "no-store" }
});

export function inviteEmail({ from, email, inviteURL, opaqueToken, invitation = undefined }) {
  const link = new URL(inviteURL);
  if (link.protocol !== "https:" || link.search || link.hash || link.username || link.password ||
      !token.test(opaqueToken)) throw new Error("Invalid invite configuration");
  link.hash = opaqueToken;
  const url = link.href;
  const lead = invitation ? "You’re invited to a private entry in Kebab." : "Someone shared a private entry with you in Kebab.";
  const instructions = invitation
    ? invitation === 114
      ? "Open the invitation and accept in Kebab when you’re ready to join the conversation."
      : "Open the invitation, then sign in or create a Kebab account with this email address. Accept in Kebab when you’re ready to join the conversation."
    : "Open the invitation, then sign in or create a Kebab account with this email address to see the entry.";
  return {
    from, to: [email], subject: "An entry was shared with you in Kebab",
    html: `<p>${lead}</p><p>${instructions}</p><p><a href="${url}">Open your Kebab invitation</a></p><p>This invitation expires after seven days.</p>`,
    text: `${lead}\n\n${instructions}\n\nOpen your Kebab invitation: ${url}\n\nThis invitation expires after seven days.`
  };
}

export function buildShareEmailHandler({ prepare, deliver, record }) {
  return async request => {
    if (request.method !== "POST") return reply(405, "method_not_allowed");
    const authorization = request.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) return reply(401, "sign_in_required");

    try {
      const raw = await request.text();
      const body = raw.length <= 2048 ? JSON.parse(raw) : null;
      const email = typeof body?.p_email === "string" ? body.p_email.trim().toLowerCase() : "";
      if (!uuid.test(body?.p_entry_id ?? "") || !uuid.test(body?.p_mutation_id ?? "") ||
          !token.test(body?.p_opaque_token ?? "") || email.length > 254 ||
          !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return reply(400, "invalid_share");

      const { invitation, ...payload } = body;
      if (invitation !== undefined && invitation !== 113 && invitation !== 114) return reply(400, "invalid_share");
      const version = invitation ?? false;
      const result = await prepare(authorization, {
        p_entry_id: payload.p_entry_id, p_email: email, p_opaque_token: payload.p_opaque_token,
        p_mutation_id: payload.p_mutation_id
      }, version);
      if (result.error) {
        if (result.error === "22023") return reply(400, "invalid_share");
        if (result.error === "54000") return reply(429, "too_many_shares");
        if (result.error === "42501") return reply(403, "share_unavailable");
        if (result.error === "28000" || result.error === "401") return reply(401, "sign_in_required");
        return reply(503, "share_unavailable");
      }

      if (result.id !== null) {
        if (!uuid.test(result.id ?? "")) return reply(503, "share_unavailable");
        await deliver({ id: result.id, email, opaqueToken: body.p_opaque_token, invitation: version });
        await record(result.id, version);
      }
      return reply(200);
    } catch (error) {
      if (error instanceof SyntaxError) return reply(400, "invalid_share");
      return reply(503, "share_unavailable");
    }
  };
}
