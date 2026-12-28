// 32 random bytes encoded as unpadded base64url. This exact grammar is shared
// with the iOS router and the proposed SQL contract.
const tokenPattern = /^[A-Za-z0-9_-]{43}$/;

export function inviteTokenFromPath(pathname) {
  const match = /^\/invite\/([A-Za-z0-9_-]{43})$/.exec(pathname);
  return match && tokenPattern.test(match[1]) ? match[1] : null;
}

export function inviteTokenFromLocation({ hash, pathname, search }) {
  if (search) return null;
  if (hash) return tokenPattern.test(hash.slice(1)) ? hash.slice(1) : null;
  return inviteTokenFromPath(pathname);
}

export function deepLinkForInviteToken(token) {
  if (!tokenPattern.test(token)) {
    throw new TypeError("Invalid invite token");
  }
  return `kebab-multiplayer://invite/${encodeURIComponent(token)}`;
}

function installLandingBehavior() {
  const token = inviteTokenFromLocation(window.location);
  if (token) {
    const openButton = document.querySelector("#open-kebab");
    openButton.href = deepLinkForInviteToken(token);
    openButton.hidden = false;
  }
}

if (typeof document !== "undefined" && typeof window !== "undefined") {
  installLandingBehavior();
}
