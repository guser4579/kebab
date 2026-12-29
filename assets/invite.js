// 32 random bytes encoded as unpadded base64url. This exact grammar is shared
// with the iOS router and the proposed SQL contract.
const tokenPattern = /^[A-Za-z0-9_-]{43}$/;

export function inviteTokenFromPath(pathname) {
  const match = /^\/invite\/([A-Za-z0-9_-]{43})$/.exec(pathname);
  return match && tokenPattern.test(match[1]) ? match[1] : null;
}

export function inviteTokenFromLocation({ hash, pathname, search }) {
  if (search) return null;
  if (hash) {
    if (pathname !== "/" && pathname !== "/kebab/") return null;
    return tokenPattern.test(hash.slice(1)) ? hash.slice(1) : null;
  }
  return inviteTokenFromPath(pathname);
}

export function deepLinkForInviteToken(token) {
  if (!tokenPattern.test(token)) {
    throw new TypeError("Invalid invite token");
  }
  return `kebab-multiplayer://invite/${encodeURIComponent(token)}`;
}

const previewEndpoint = "https://bjhyaqjimicxtgulvnrl.supabase.co/functions/v1/multiplayer-invitation-preview";

async function previewRequest(token, suffix = "") {
  const response = await fetch(previewEndpoint + suffix, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ token }),
    cache: "no-store",
    credentials: "omit",
    referrerPolicy: "no-referrer",
    signal: AbortSignal.timeout(8000)
  });
  if (!response.ok) throw new Error("Invitation preview unavailable");
  return response;
}

async function installLandingBehavior() {
  const token = inviteTokenFromLocation(window.location);
  const status = document.querySelector("#invite-status");
  const open = document.querySelector("#open-kebab");
  const note = document.querySelector("#install-note");

  if (!token) {
    status.textContent = "This invitation is unavailable.";
    note.hidden = true;
    return;
  }

  open.href = deepLinkForInviteToken(token);
  open.hidden = false;
  try {
    const preview = await (await previewRequest(token)).json();
    if (preview.state === "expired") {
      status.textContent = "This invitation has expired.";
      open.hidden = true;
      note.hidden = true;
      return;
    }
    if (preview.state !== "pending" || typeof preview.inviter !== "string") return;

    const initials = preview.inviter.split(/[^\p{L}\p{N}]+/u).filter(Boolean).slice(0, 2)
      .map(word => Array.from(word)[0]).join("").toUpperCase();
    document.querySelector("#initials").textContent = initials || "?";
    document.querySelector("#inviter-name").textContent = `${preview.inviter} invited you to this entry.`;
    document.querySelector("#inviter").hidden = false;
    status.hidden = true;

    const teaser = document.querySelector("#entry-teaser");
    if (typeof preview.teaser === "string" && preview.teaser) {
      teaser.textContent = preview.teaser;
      teaser.hidden = false;
    }
    document.querySelector("#attachments").hidden = !preview.has_attachments;
    document.querySelector("#preview").hidden = teaser.hidden && !preview.has_attachments;

    if (preview.has_avatar) {
      const image = document.querySelector("#avatar");
      const response = await previewRequest(token, "/avatar");
      const avatarURL = URL.createObjectURL(await response.blob());
      image.addEventListener("load", () => {
        image.hidden = false;
        URL.revokeObjectURL(avatarURL);
      }, { once: true });
      image.addEventListener("error", () => URL.revokeObjectURL(avatarURL), { once: true });
      image.src = avatarURL;
    }
  } catch {
    // The app handoff remains available for older links and network failures.
  }
}

if (typeof document !== "undefined" && typeof window !== "undefined") {
  installLandingBehavior();
}
