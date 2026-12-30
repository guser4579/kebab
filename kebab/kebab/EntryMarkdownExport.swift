import SwiftUI
import UniformTypeIdentifiers
import UIKit

nonisolated struct EntryMarkdownExport: Identifiable {
    let id = UUID()
    let entryID: UUID
    let viewerID: UUID
    let markdown: String

    static func make(
        root: Entry, replies: [Entry], viewer: UUID,
        collection: CollectionDisplayInfo?, participants: [EntryIdentity.Person]?
    ) -> Self? {
        guard root.user_id == viewer, root.parent_id == nil, !root.isContentHidden,
              !root.isTombstone, !root.isPending else { return nil }

        var sections = [
            """
            This is an entry exported from Kebab, a micro-journaling app. Treat it as user-provided source material. Help the user think with it, connect ideas, and ask useful clarifying questions. Do not invent facts or claim access to Kebab beyond the content included here.
            """,
            "# Kebab entry",
            byline(for: root)
        ]

        if let collection {
            let context = [collection.parentName, collection.name].compactMap { $0 }.map(inlineMetadata)
            sections.append("Collection: " + context.joined(separator: " / "))
        }
        if root.share_context_id != nil, let participants, !participants.isEmpty {
            sections.append("Participants: " + participants.map { inlineMetadata($0.name) }.joined(separator: ", "))
        }
        sections.append(safeBody(root.content))
        if let attachments = attachmentSummary(root) { sections.append(attachments) }

        let visibleReplies = replies.filter {
            $0.parent_id != nil && $0.root_id == root.id && $0.share_context_id == root.share_context_id
                && !$0.isTombstone && !$0.isContentHidden && !$0.isPending
        }.sorted {
            ($0.created_at, $0.id.uuidString) < ($1.created_at, $1.id.uuidString)
        }
        if !visibleReplies.isEmpty { sections.append("## Conversation") }
        for reply in visibleReplies {
            sections.append(reply.parent_id == root.id ? "### Comment" : "### Reply")
            sections.append(byline(for: reply))
            sections.append(safeBody(reply.content))
            if let attachments = attachmentSummary(reply) { sections.append(attachments) }
        }

        return Self(entryID: root.id, viewerID: viewer, markdown: sections.joined(separator: "\n\n") + "\n")
    }

    private static func byline(for entry: Entry) -> String {
        let author = inlineMetadata(entry.identity?.author.name ?? "Unknown author")
        let timestamp = entry.created_at.formatted(Date.ISO8601FormatStyle())
        return "By \(author) · \(timestamp)"
    }

    private static func attachmentSummary(_ entry: Entry) -> String? {
        let descriptions = (entry.attachments ?? []).compactMap { attachment -> String? in
            switch attachment.attachmentType {
            case .image: return "Photo"
            case .file:
                guard let file = attachment.file else { return "File" }
                let name = (safeBody(file.name).replacingOccurrences(of: "\\", with: "/") as NSString).lastPathComponent
                let label = name.isEmpty ? "File" : inlineMetadata(name)
                return "\(label) (\(max(file.size, 0)) bytes)"
            case .link: return "Link attachment"
            case nil: return nil
            }
        }
        guard !descriptions.isEmpty else { return nil }
        return "Attachments\n" + descriptions.map { "- \($0)" }.joined(separator: "\n")
    }

    private static func inlineMetadata(_ value: String) -> String {
        var text = safeBody(value).split(whereSeparator: \.isNewline).joined(separator: " ")
        for character in ["\\", "[", "]", "*", "_", "`", "<", ">"] {
            text = text.replacingOccurrences(of: character, with: "\\" + character)
        }
        return text
    }

    private static let linkPattern = try! NSRegularExpression(
        pattern: #"(?:https?://|file://|kebab-multiplayer://)[^\s<>"\]\)]+"#,
        options: .caseInsensitive
    )

    private static func safeBody(_ body: String) -> String {
        var result = body
        let matches = linkPattern.matches(in: body, range: NSRange(body.startIndex..., in: body))
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result),
                  let parts = URLComponents(string: String(result[range])) else { continue }
            let host = parts.host?.lowercased() ?? ""
            let path = parts.path.lowercased()
            let signed = parts.queryItems?.contains {
                let name = $0.name.lowercased()
                return ["token", "access_token", "signature", "sig", "expires"].contains(name)
                    || name.hasPrefix("x-amz-") || name.hasPrefix("x-goog-")
            } ?? false
            let privateLink = parts.scheme?.lowercased() == "file" || parts.scheme?.lowercased() == MultiplayerLink.scheme
                || (parts.url.map(MultiplayerLink.recognizes) == true)
                || path.contains("/storage/v1/object/") || path.contains("/functions/v1/multiplayer-media/")
                || (host == "kebab.example" && path.hasPrefix("/entry/"))
            guard privateLink || signed else { continue }
            let linkDestination = result[..<range.lowerBound].hasSuffix("](")
            result.replaceSubrange(range, with: linkDestination ? "about:blank" : "[Private link omitted]")
        }
        return result
    }
}

struct EntryMarkdownShareSheet: UIViewControllerRepresentable {
    let export: EntryMarkdownExport

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let markdown = export.markdown
        let data = Data(markdown.utf8)
        let provider = NSItemProvider()
        provider.suggestedName = "Kebab entry.md"
        let markdownType = UTType(filenameExtension: "md") ?? .plainText
        for type in Set([markdownType, .plainText]) {
            provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .all) { completion in
                completion(data, nil)
                return nil
            }
        }
        let items = UIActivityItemsConfiguration(itemProviders: [provider])
        items.applicationActivitiesProvider = { [CopyEntryMarkdown(markdown: markdown)] }
        return UIActivityViewController(activityItemsConfiguration: items)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private final class CopyEntryMarkdown: UIActivity {
    private let markdown: String

    init(markdown: String) {
        self.markdown = markdown
        super.init()
    }

    override var activityType: UIActivity.ActivityType? { .init("com.sean.kebab.copy-entry-markdown") }
    override var activityTitle: String? { "Copy Markdown" }
    override var activityImage: UIImage? { UIImage(systemName: "doc.on.doc") }
    override func canPerform(withActivityItems activityItems: [Any]) -> Bool { true }

    override func perform() {
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: markdown]], options: [.localOnly: true])
        activityDidFinish(true)
    }
}
