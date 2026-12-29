import SwiftUI

/// Renders comment body text with any detected URLs presented as lightweight
/// link cards below the text body — identical in appearance to the `LinkCardView`
/// compact fallback used for root-entry URL attachments.
///
/// Plain text remains non-interactive (`.allowsHitTesting(false)`), so taps on
/// the text body pass through to the row's background `NavigationLink`. Each
/// link card is an independent `LinkCardView` that owns its own in-app browser
/// presentation.
struct CommentLinkText: View {

    let text: String
    var showsBody = true
    var usesFormatting = false

    // One shared detector — NSDataDetector is expensive to construct.
    private static let detector: NSDataDetector? =
        try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    // MARK: - Parsed result

    private struct Parsed {
        /// Preserve the author’s layout around linked prose.
        let strippedText: String
        /// Unique URLs in order of first appearance, used to build link cards.
        let urls: [URL]
    }

    /// Runs detection once and returns both the stripped body text and the
    /// deduplicated URL list so `body` only pays the cost once per evaluation.
    private var parsed: Parsed {
        guard !text.isEmpty, let detector = Self.detector else {
            return Parsed(strippedText: text, urls: [])
        }

        let linkText = usesFormatting ? Markup.plainText(text) : text
        let nsRange = NSRange(linkText.startIndex..., in: linkText)
        let matches = detector.matches(in: linkText, options: [], range: nsRange)

        guard !matches.isEmpty else {
            return Parsed(strippedText: text, urls: [])
        }

        // Collect every range for stripping (including duplicate URLs) and
        // unique URLs for card rendering.
        var seen = Set<String>()
        var urls: [URL] = []
        for match in matches {
            guard let url = match.url?.webDestination else { continue }
            if seen.insert(url.absoluteString).inserted {
                urls.append(url)
            }
        }

        let linkOnly = matches.count == 1 && matches[0].range == nsRange && !urls.isEmpty
        return Parsed(strippedText: linkOnly ? "" : text, urls: urls)
    }

    // MARK: - Body

    var body: some View {
        let p = parsed
        VStack(alignment: .leading, spacing: 0) {
            if showsBody, !p.strippedText.isEmpty {
                (usesFormatting ? Text(MarkupText.attributed(p.strippedText)) : Text(p.strippedText))
                    .font(Style.Typography.body())
                    .foregroundColor(Style.Color.primaryText)
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Non-interactive: taps pass through to the row's NavigationLink.
                    .allowsHitTesting(false)
            }

            if !p.urls.isEmpty {
                // Only add the gap when there is body text above the cards.
                if !p.strippedText.isEmpty {
                    Color.clear.frame(height: 8)
                }

                ForEach(Array(p.urls.enumerated()), id: \.element.absoluteString) { index, url in
                    if index > 0 {
                        Color.clear.frame(height: 4)
                    }
                    LinkCardView(urlString: url.absoluteString)
                }
            }
        }
    }
}
