# Build 121 composer and paste audit

Reviewed Build 120 source at `7ba3a4893fc437bf1f48ce3a7af48106e2753b92` before changing behavior.

## Feed and composer

The feed's outer composer view applies a full-width gradient and extends it into the bottom safe area whenever Show Less is absent. This is separate from the compact composer's Liquid Glass capsule. The pill's ten-second task is owned by the feed, so it starts when the expansion is requested. A feed refresh can also clear the expansion when the expanded row temporarily leaves the visible snapshot.

The Build 120 iPhone SE expanded feed and iPhone 17 focused composer captures establish the surface and spacing. Preserve the feed layout, individual composer and pill capsules, action controls, and 12-point gap. Remove the outer gradient and confine the feed composer’s glass to its outline, including its optical shadow. Start the time interval from the rendered pill once the existing expansion transaction completes. Keep feed expansion independent of the pill and of the composer surface.

## Link behavior

| Path | Build 120 behavior |
| --- | --- |
| Compact new entry | A pasted bare URL uses `PastedLink` and becomes a staged attachment. The value survives editor handoff and relaunch. The compact view omits the existing link chip. |
| Full-screen new entry | The same bare-URL detector stages a link. The existing removable tile shows the domain. It survives compact/full-screen handoff and relaunch. |
| Typed URL or pasted prose in a new entry | Text remains editable. `FeedViewModel.extractFirstLink` extracts the first web URL at send time, without stripping it from the posted body. An explicit staged link takes precedence. |
| New comment or reply | Compact and full-screen composers treat pastes as text. On posting, `CommentLinkText` detects all unique web URLs, shows a standalone URL as a card, and preserves surrounding prose and formatting. |
| Entry editing | The editor can keep or remove existing link attachments. A newly pasted URL becomes body text. Root rendering only shows a card for an attachment, so a URL added through Edit can lack a preview. |
| Comment and reply editing | Newly pasted links become text and can display through the same comment renderer after save. There is no staged preview. |
| Posted metadata | The root outbox persists the original URL before enrichment. Existing LinkPresentation and HTML metadata services enrich eligible posted links in the background. Rich cards reuse that metadata. The compact fallback uses the domain and favicon or link glyph. Local and literal-address links receive no automatic metadata fetch. |
| Sharing and offline | Reply text, root link drafts, revision-aware edit records, and the outbox are already durable. Shared editor attachment RPCs only accept owned photos/files or retained descriptors. The existing comment URL renderer works from the authenticated entry body on both devices and offline. |

Reuse the compact link chip, full-screen tile, and posted card renderers. Comments, replies and edits will stage bare links locally and use an ordinary URL paragraph on save. This keeps existing private/shared mutation and authorization paths, avoids introducing a server attachment type, and leaves older clients able to read the link. Root edits can use the existing compact card fallback for an edited standalone URL. Current root metadata enrichment remains in its established post-save path.

## Clipboard and attachments

The UIKit responder handles keyboard and edit-menu paste for every compact and full-screen editor. Full-screen editing already stages decoded clipboard images via the same photo importer as the picker. Compact editing omits that callback, and the responder has no path for provider-only images or files. Text uses native paste. The text editor persists its supported markup but previously drops incoming formatting. Kebab has no separate composer Paste button.

Keep native plain-text paste. Route image and file providers from explicit paste into the existing photo slots and file stager, including limits, progress, removal, outbox copy, retry, and private upload rules. Use the editor's existing markup for supported incoming bold, italic, and strike formatting. Stage file bytes while the provider's temporary URL is valid. Never read clipboard contents merely to render the composer.

Platform references for the native action and provider lifetime are Apple's [paste(itemProviders:)](https://developer.apple.com/documentation/uikit/uipasteconfigurationsupporting/paste%28itemproviders%3A%29) and [loadFileRepresentation](https://developer.apple.com/documentation/foundation/nsitemprovider/loadfilerepresentation%28fortypeidentifier%3Acompletionhandler%3A%29).
