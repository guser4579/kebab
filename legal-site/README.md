# Kebab legal pages

The iOS reader loads `kebab/kebab/LegalPolicies.json` from its app bundle. Edit the notice, titles, headings and policy paragraphs there. The mirror renders that file to plain HTML. No account, JavaScript, server code or third-party assets are required.

From the repository root, generate a fresh publishing directory for each release.

```sh
python3 legal-site/build.py /path/to/empty/publish-directory
```

Serve the directory contents at a static HTTPS origin with directory indexes enabled. Build both the app and web mirror from the same approved revision and publish them together. Older installed apps retain the version bundled with them. Discard prior build output when building a new version.

| Public page | URL pending hosting approval |
| --- | --- |
| Privacy Policy | `<APPROVED_HTTPS_ORIGIN>/privacy/` |
| Terms of Service | `<APPROVED_HTTPS_ORIGIN>/terms/` |

## Release checks

1. Resolve the attorney-review items in both policies, verify operational practices with the operator, then set the approved effective date and text in the canonical file.
2. Build the app and site. Compare both rendered documents with the bundled source. Check both onboarding and Settings, Back, large text, and the two direct web routes from a fresh browser session.
3. After deployment, verify both final HTTPS URLs without signing in. Enter the verified privacy policy URL and review the app privacy responses in App Store Connect. [Apple’s App Store Connect instructions](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)

Account-deletion validation on staging remains deferred pending an approved staging project and disposable accounts. The draft makes no claim about verified server-side erasure or backup expiry.
