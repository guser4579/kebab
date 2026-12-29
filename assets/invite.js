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

export function canonicalInvitationURL(token) {
  if (!tokenPattern.test(token)) throw new TypeError("Invalid invite token");
  return `https://guser4579.github.io/kebab/#${token}`;
}

function installLandingBehavior() {
  const token = inviteTokenFromLocation(window.location);
  const title = document.querySelector("#invite-title");
  const lead = document.querySelector(".lede");
  const open = document.querySelector("#open-kebab");
  const copy = document.querySelector("#copy-invitation");
  const feedback = document.querySelector("#invite-feedback");

  if (!token) {
    title.textContent = "Invitation unavailable";
    lead.textContent = "Open the original invitation to continue.";
    document.querySelector(".privacy").hidden = true;
    return;
  }

  open.href = deepLinkForInviteToken(token);
  open.hidden = false;
  copy.hidden = false;
  copy.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(canonicalInvitationURL(token));
      feedback.textContent = "Invitation link copied.";
    } catch {
      feedback.textContent = "Reopen your original link after installing.";
    }
  });
}

if (typeof document !== "undefined" && typeof window !== "undefined") {
  installLandingBehavior();
}
