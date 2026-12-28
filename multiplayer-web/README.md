# Kebab multiplayer invite landing

Build 101 sends onboarding invitations to
[the Kebab invite landing](https://guser4579.github.io/kebab/).
The email places the opaque token in a URL fragment so the static host never
receives it. The page renders generic entry context and offers **Open in
Kebab** and the existing public **Get the Kebab beta** link. After installing,
the recipient returns to the original email to open the invitation and signs
in with the address that received it.

The app passes only the token to Supabase. The claim RPC checks the
recipient's verified email, the active sharing context and the token's
expiry or revocation before granting access. No entry ID, content, sender
details, recipient details or token is embedded in the static assets.
The page uses no analytics or browser storage.

## Deployment

GitHub Pages serves the isolated `multiplayer-invite-pages` branch of
`guser4579/kebab`. Its root contains only the contents of `public/`
and an empty `.nojekyll` file. Publish changes by updating that static branch
and confirming the join link and fragment behavior over HTTPS. Existing
TestFlight group enrollment settings control beta access.

The Edge Function uses `KEBAB_SHARE_INVITE_URL` for the HTTPS base URL. Keep
the URL free of query strings and fragments. The app handoff still uses its
registered URL scheme and requires an explicit tap. Apple Associated Domains
and automatic handoff after installing remain follow-ups.

## Local verification

Node 20 or later is sufficient.

```sh
cd multiplayer-web
npm test
npm start
```

Open `http://127.0.0.1:4173/#5sVgNe44dNQ8qE8Eo8uBRK8cyVfAisWMhfXeJxKjXz4`
to test the static behavior. The loopback server also supports the earlier
`/invite/<opaque-token>` URL for development and emits no token-bearing log.
