# Kebab multiplayer invite landing

This is a deliberately generic landing page for `GET /invite/<opaque-token>`.
It does not identify the inviter, recipient, entry, thread, or attachments. The
server validates the route but never reflects or logs the token. Browser code
uses it to build `kebab-multiplayer://invite/<opaque-token>` when the user taps
**Open in Kebab**. The app keeps the token through email sign-in and claims it
against the verified recipient address. Existing Kebab users receive direct
access and have no reason to use this landing page.

There is no Supabase key, resource lookup, analytics, cookie, local storage,
session storage, or token-bearing server log. Invite responses are `no-store`
and carry `noindex`, `nofollow`, `noarchive`, `nosnippet`, and `noimageindex`
directives in both HTTP headers and page metadata.

## Run locally

Node 20 or later is sufficient; there are no package dependencies.

```sh
cd multiplayer-web
npm test
npm start
```

Open a valid fixture URL such as:

```text
http://127.0.0.1:4173/invite/5sVgNe44dNQ8qE8Eo8uBRK8cyVfAisWMhfXeJxKjXz4
```

Invalid, short, encoded, nested, or query-bearing invite paths return a generic
404. The local server binds only to `127.0.0.1` and intentionally prints no
request logs.

## Configure the App Store fallback

After the approved App Store destination exists, replace the
`kebab-app-store-url` meta value in `public/index.html`. The browser accepts
only an HTTPS `apps.apple.com` URL. Until then, the checked-in fallback is the
generic App Store home page.

`kebab.example` is the placeholder HTTPS host. Once an approved domain is
available, update the iOS link builder/parser and configure Associated Domains.

## Hosting contract and current blockers

This directory does not alter deployment configuration. A production host
must explicitly:

1. route only `/invite/<opaque-token>` to `public/index.html` without embedding
   the token into generated HTML or logs;
2. serve `public/assets/` from the same HTTPS origin;
3. preserve the security and `X-Robots-Tag` headers in `server.mjs`;
4. configure access-log redaction so invite paths and tokens are never retained;
5. publish an approved, placeholder-free AASA document as
   `/.well-known/apple-app-site-association` with `application/json` and no
   redirect; and
6. keep the landing page generic even after invite lookup exists.

The checked-in AASA file is a template. `APP_TEAM_ID` must be replaced only
after the Apple team, bundle identifier, approved domain, and association are
confirmed.

The following remain blocked outside this static slice:

- approved production domain and HTTPS hosting;
- iOS Associated Domains entitlement and real-device association verification;
- post-install continuation (the recipient can reopen the link after install);
- authenticated canonical entry/thread reading on the web;
- App Store destination approval; and
- deployment and real-device universal-link verification.

Do not present this local landing page as production-ready multiplayer. It
proves only the privacy-preserving route and handoff contract.
