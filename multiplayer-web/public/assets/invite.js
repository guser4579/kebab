// 32 random bytes encoded as unpadded base64url. This exact grammar is shared
// with the iOS router and the proposed SQL contract.
const tokenPattern = /^[A-Za-z0-9_-]{43}$/;

export function inviteTokenFromPath(pathname) {
  const match = /^\/invite\/([A-Za-z0-9_-]{43})$/.exec(pathname);
  return match && tokenPattern.test(match[1]) ? match[1] : null;
}

export function deepLinkForInviteToken(token) {
  if (!tokenPattern.test(token)) {
    throw new TypeError("Invalid invite token");
  }
  return `https://kebab.example/invite/${encodeURIComponent(token)}`;
}

function configuredAppStoreURL() {
  const raw = document.querySelector('meta[name="kebab-app-store-url"]')?.content;
  try {
    const url = new URL(raw);
    return url.protocol === "https:" && url.hostname === "apps.apple.com" ? url.href : null;
  } catch {
    return null;
  }
}

function installLandingBehavior() {
  const token = inviteTokenFromPath(window.location.pathname);
  const openButton = document.querySelector("#open-kebab");
  const storeButton = document.querySelector("#get-kebab");
  const appStoreURL = configuredAppStoreURL();

  if (!token || !openButton || !storeButton || !appStoreURL) {
    window.location.replace("/not-found");
    return;
  }

  const deepLink = deepLinkForInviteToken(token);
  openButton.href = deepLink;
  storeButton.href = appStoreURL;

  openButton.addEventListener("click", () => {
    window.setTimeout(() => {
      if (document.visibilityState === "visible") {
        window.location.assign(appStoreURL);
      }
    }, 1400);
  });
}

if (typeof document !== "undefined" && typeof window !== "undefined") {
  installLandingBehavior();
}
