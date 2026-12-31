import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// A text view with ordinary selectable text. List markers occupy the
/// paragraph gutter and never become characters the caret can land in.
final class ComposerDocumentTextView: UITextView {
    var pasteImporter: ComposerAttachmentImport?
    var onPasteRichText: ((NSAttributedString) -> Bool)?
    var onPasteLink: ((URL) -> Void)?
    var onToggleCheckbox: ((Int) -> Void)?
    var onMetricsChange: (() -> Void)?
    var onWindowAttached: (() -> Void)?
    private var gutterViews: [Int: UIView] = [:]
    private var listLines: [Int: (offset: Int, level: Int, kind: Markup.ListKind, text: String)] = [:]
    private var layingOutGutter = false
    private var deferredMeasurement = false

    /// During didProcessEditing, UIKit can synchronously invalidate the
    /// enclosing SwiftUI layout before TextKit has updated its glyphs.
    /// UITextView.sizeThatFits changes its live text container's geometry,
    /// which must wait until the storage finishes processing that edit.
    func measuredTextHeight(width: CGFloat) -> CGFloat? {
        guard textStorage.editedRange.location == NSNotFound else {
            if !deferredMeasurement {
                deferredMeasurement = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.deferredMeasurement = false
                    self.invalidateIntrinsicContentSize()
                }
            }
            return nil
        }
        return sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    // NSLayoutManager references its storage weakly.
    private let documentStorage: NSTextStorage

    init() {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: CGFloat.zero, height: CGFloat.greatestFiniteMagnitude))
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        documentStorage = storage
        super.init(frame: .zero, textContainer: container)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { onWindowAttached?() }
    }

    static let listMarkerWidth: CGFloat = 32
    static let listIndent: CGFloat = 20
    static let numberMarkerWidth: CGFloat = 44

    static func markerWidth(_ kind: Markup.ListKind) -> CGFloat {
        if case .numbered = kind { return numberMarkerWidth }
        return listMarkerWidth
    }

    override func setContentOffset(_ contentOffset: CGPoint, animated: Bool) {
        if isScrollEnabled || contentOffset == .zero {
            super.setContentOffset(contentOffset, animated: animated)
        }
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)), pasteImporter != nil {
            let board = UIPasteboard.general
            if board.hasImages || board.types.contains(UTType.fileURL.identifier) ||
                ComposerPasteItem.attachmentType(in: board.types) != nil { return true }
        }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        let board = UIPasteboard.general
        if let importer = pasteImporter {
            if board.types.contains(UTType.fileURL.identifier),
               let files = board.urls?.filter(\.isFileURL), !files.isEmpty {
                importer.importFiles(files)
                return
            }
            if (board.hasImages || ComposerPasteItem.attachmentType(in: board.types) != nil),
               importer.importPasteItems(board.itemProviders) { return }
            if board.hasImages, let images = board.images, !images.isEmpty {
                importer.addImages(images)
                return
            }
        }
        if let onPasteLink, let url = PastedLink.current() {
            onPasteLink(url)
            return
        }
        if let onPasteRichText, board.types.contains(UTType.rtf.identifier),
           let data = board.data(forPasteboardType: UTType.rtf.identifier),
           let richText = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                                  documentAttributes: nil),
           onPasteRichText(richText) { return }
        super.paste(sender)
    }

    override func paste(itemProviders: [NSItemProvider]) {
        if pasteImporter?.importPasteItems(itemProviders) == true { return }
        super.paste(itemProviders: itemProviders)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            onMetricsChange?()
        }
    }

    func updateGutter(_ document: ComposerDocument) {
        let starts = document.offsets
        let numbers = document.displayNumbers
        listLines = [:]
        for (index, line) in document.lines.enumerated() {
            guard let kind = line.kind else { continue }
            let marker = numbers[index].map(Markup.ListKind.numbered) ?? kind
            listLines[index] = (starts[index], line.level, marker, line.text)
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        guard !layingOutGutter else { return }
        layingOutGutter = true
        defer { layingOutGutter = false }
        super.layoutSubviews()
        guard bounds.width > 0 else { return }

        var visible: Set<Int> = []
        let inset = textContainerInset
        let viewport = bounds.offsetBy(dx: -inset.left, dy: -inset.top)
        let layout = layoutManager
        layout.ensureLayout(forBoundingRect: viewport, in: textContainer)
        let glyphs = layout.glyphRange(forBoundingRect: viewport, in: textContainer)
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let length = textStorage.length

        // The line fragment, rather than a nearest insertion position, is
        // authoritative after a Return or after the viewport changes height.
        // NSTextStorage offsets keep the marker attached to its own paragraph.
        for (index, line) in listLines where !isScrollEnabled ||
            (line.offset >= characters.location && line.offset <= NSMaxRange(characters)) || line.offset == length {
            let fragment: CGRect
            if line.offset < length {
                let glyph = layout.glyphIndexForCharacter(at: line.offset)
                fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                    .offsetBy(dx: inset.left, dy: inset.top)
            } else if !layout.extraLineFragmentRect.isEmpty {
                fragment = layout.extraLineFragmentRect.offsetBy(dx: inset.left, dy: inset.top)
            } else if let position = position(from: beginningOfDocument, offset: line.offset) {
                fragment = caretRect(for: position)
            } else {
                continue
            }
            guard !fragment.isNull, !fragment.isInfinite,
                  fragment.maxY > bounds.minY, fragment.minY < bounds.maxY else { continue }
            visible.insert(index)
            let width = Self.markerWidth(line.kind)
            let frame = CGRect(x: inset.left + CGFloat(line.level) * Self.listIndent,
                               y: fragment.minY, width: width, height: max(fragment.height, 22))
            let old = gutterViews[index]
            let view: UIView
            switch line.kind {
            case .checklist(let checked):
                let button = old as? UIButton ?? makeCheckbox(index)
                button.setImage(ChecklistGlyph.image(checked: checked), for: .normal)
                button.tintColor = ChecklistGlyph.color(checked: checked)
                button.accessibilityLabel = line.text.isEmpty ? "Checklist item" : line.text
                button.accessibilityValue = ChecklistGlyph.value(checked: checked)
                view = button
            case .bullet, .numbered:
                let label = old as? UILabel ?? UILabel()
                label.font = .monospacedDigitSystemFont(ofSize: min(font?.pointSize ?? 16, 24), weight: .regular)
                label.textAlignment = .center
                label.textColor = Style.Color.secondaryUIColor
                label.isAccessibilityElement = false
                label.isUserInteractionEnabled = false
                if case .numbered(let number) = line.kind { label.text = "\(number)." }
                else { label.text = "•" }
                view = label
            }
            if view !== old {
                old?.removeFromSuperview()
                addSubview(view)
                gutterViews[index] = view
            }
            view.frame = frame.insetBy(dx: 1, dy: 0)
            bringSubviewToFront(view)
        }
        for index in Array(gutterViews.keys) where !visible.contains(index) {
            gutterViews.removeValue(forKey: index)?.removeFromSuperview()
        }
    }

    private func makeCheckbox(_ index: Int) -> UIButton {
        let button = UIButton(type: .system)
        button.accessibilityIdentifier = "draft-checkbox-\(index)"
        button.addAction(UIAction { [weak self] _ in self?.onToggleCheckbox?(index) }, for: .primaryActionTriggered)
        return button
    }
}

@MainActor
final class ComposerDocumentEditor {
    private(set) var document: ComposerDocument
    private(set) var content: String
    weak var view: ComposerDocumentTextView?
    var onChange: (String) -> Void = { _ in }
    var onSelection: (MarkupEditing.ActiveFormats) -> Void = { _ in }
    var onUserEdit: () -> Void = {}
    var showsFormatting = true
    private var isRendering = false
    private var pendingNativeEdit: (range: NSRange, replacement: String)?

    init(content: String) {
        self.content = content
        document = ComposerDocument(content)
    }

    func connect(to view: ComposerDocumentTextView) {
        self.view = view
        view.onToggleCheckbox = { [weak self] index in self?.toggleCheckbox(index) }
        view.onMetricsChange = { [weak self] in self?.render() }
        view.onPasteRichText = { [weak self] in self?.pasteRichText($0) ?? false }
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.text = document.text
        view.selectedRange = NSRange(location: document.text.utf16.count, length: 0)
        render()
    }

    func adopt(_ content: String) {
        guard self.content != content, let view, view.markedTextRange == nil else { return }
        let previous = view.selectedRange
        let atEnd = NSMaxRange(previous) == document.text.utf16.count
        self.content = content
        let incoming = ComposerDocument(content)
        // An equivalent external assignment must not move the caret.
        guard incoming != document else { return }
        document = incoming
        let count = incoming.text.utf16.count
        let location = atEnd ? count : min(previous.location, count)
        present(selection: NSRange(location: location, length: atEnd ? 0 : min(previous.length, count - location)))
    }

    func selectionDidChange() {
        guard !isRendering, let view, view.markedTextRange == nil else { return }
        let selection = view.selectedRange
        guard NSMaxRange(selection) <= document.text.utf16.count else { return }
        let index = document.lineIndex(at: selection.location)
        view.typingAttributes = attributes(for: document.lines[index], style: [])
        let active = document.activeFormats(selection)
        onSelection(active)
        if showsFormatting && active.checklist {
            let checked = document.lines[index].kind == .checklist(checked: true)
            view.accessibilityCustomActions = [
                UIAccessibilityCustomAction(name: checked ? "Uncheck item" : "Check item") { [weak self] _ in
                    self?.toggleCheckbox(index)
                    return self != nil
                }
            ]
        } else {
            view.accessibilityCustomActions = nil
        }
    }

    func shouldChange(_ range: NSRange, replacement: String) -> Bool {
        guard !isRendering, let view, view.markedTextRange == nil else { return true }
        guard NSMaxRange(range) <= document.text.utf16.count else { return true }
        if showsFormatting && replacement == "\n" {
            var updated = document
            if let caret = updated.insertReturn(at: range) {
                commit(updated, selection: NSRange(location: caret, length: 0))
                return false
            }
        }
        if showsFormatting, replacement.isEmpty, range.length == 1, view.selectedRange.length == 0 {
            let index = document.lineIndex(at: view.selectedRange.location)
            if index > 0, document.offsets[index] == view.selectedRange.location,
               let kind = document.lines[index].kind {
                let action: MarkupEditing.ListAction = switch kind {
                case .bullet: .bullet
                case .numbered: .numbered
                case .checklist: .checklist
                }
                perform(.list(action))
                return false
            }
        }
        pendingNativeEdit = (range, replacement)
        return true
    }

    func textDidChange() {
        guard !isRendering, let view, view.markedTextRange == nil else { return }
        let before = document.text
        let after = view.text ?? ""
        let edit = pendingNativeEdit
        pendingNativeEdit = nil
        let replacement = edit.flatMap { change in
            NSMaxRange(change.range) <= before.utf16.count &&
            (before as NSString).replacingCharacters(in: change.range, with: change.replacement) == after
                ? (range: change.range, text: change.replacement) : nil
        } ?? MarkupEditing.replacement(from: before, to: after)
        if let replacement {
            onUserEdit()
            document.replace(replacement.range, with: replacement.text)
            publish()
        }
        render()
    }

    private func pasteRichText(_ text: NSAttributedString) -> Bool {
        guard showsFormatting, let view, view.markedTextRange == nil else { return false }
        let selection = view.selectedRange
        guard !text.string.isEmpty, NSMaxRange(selection) <= document.text.utf16.count else { return false }

        var styles = Array(repeating: Markup.InlineStyle(), count: text.length)
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, range, _ in
            var style = Markup.InlineStyle()
            if let font = attributes[.font] as? UIFont {
                if font.fontDescriptor.symbolicTraits.contains(.traitBold) { style.insert(.bold) }
                if font.fontDescriptor.symbolicTraits.contains(.traitItalic) { style.insert(.italic) }
            }
            if let strike = attributes[.strikethroughStyle] as? Int, strike != 0 {
                style.insert(.strikethrough)
            }
            styles.replaceSubrange(range.location..<NSMaxRange(range), with: repeatElement(style, count: range.length))
        }
        guard styles.contains(where: { !$0.isEmpty }) else { return false }
        var updated = document
        updated.replace(selection, with: text.string, styles: styles)
        commit(updated, selection: NSRange(location: selection.location + text.length, length: 0))
        return true
    }

    func perform(_ action: FormattingAction) {
        guard let view, view.markedTextRange == nil else { return }
        let selection = view.selectedRange
        guard NSMaxRange(selection) <= document.text.utf16.count else { return }
        var updated = document
        switch action {
        case .list(let kind): updated.toggleList(kind, at: selection)
        case .inline(.bold): updated.toggleInline(.bold, at: selection)
        case .inline(.italic): updated.toggleInline(.italic, at: selection)
        case .inline(.strikethrough): updated.toggleInline(.strikethrough, at: selection)
        case .indent: updated.changeIndent(at: selection, by: 1)
        case .outdent: updated.changeIndent(at: selection, by: -1)
        }
        commit(updated, selection: selection)
    }

    private func toggleCheckbox(_ index: Int) {
        guard let view, view.markedTextRange == nil else { return }
        var updated = document
        updated.toggleCheckbox(at: index)
        commit(updated, selection: view.selectedRange)
    }

    private func commit(_ new: ComposerDocument, selection: NSRange) {
        guard let view, new != document else { return }
        let previous = document
        let previousSelection = view.selectedRange
        view.undoManager?.registerUndo(withTarget: self) { editor in
            MainActor.assumeIsolated { editor.commit(previous, selection: previousSelection) }
        }
        document = new
        present(selection: selection)
        publish()
    }

    private func publish() {
        content = document.content
        onChange(content)
    }

    private func present(selection: NSRange) {
        guard let view else { return }
        isRendering = true
        let changedText = view.text != document.text
        let changedSelection = view.selectedRange != selection
        if changedText {
            view.textStorage.replaceCharacters(in: NSRange(location: 0, length: view.textStorage.length), with: document.text)
        }
        view.selectedRange = selection
        isRendering = false
        render()
        if view.isFirstResponder && (changedText || changedSelection) { view.scrollRangeToVisible(selection) }
    }

    private func render() {
        guard let view, !isRendering, view.markedTextRange == nil,
              view.textStorage.length == document.text.utf16.count else { return }
        isRendering = true
        let selection = view.selectedRange
        let starts = document.offsets
        let storage = view.textStorage
        storage.beginEditing()
        for (index, line) in document.lines.enumerated() {
            let length = line.styles.count + (index < document.lines.count - 1 ? 1 : 0)
            guard length > 0 else { continue }
            let checked = line.kind == .checklist(checked: true)
            let paragraph = attributes(for: line, style: [])
            storage.setAttributes(paragraph, range: NSRange(location: starts[index], length: length))
            var start = 0
            while start < line.styles.count {
                let style = line.styles[start]
                var end = start + 1
                while end < line.styles.count && line.styles[end] == style { end += 1 }
                if !style.isEmpty || checked {
                    storage.addAttributes(attributes(for: line, style: style),
                                          range: NSRange(location: starts[index] + start, length: end - start))
                }
                start = end
            }
        }
        storage.endEditing()
        if view.selectedRange != selection { view.selectedRange = selection }
        view.updateGutter(showsFormatting ? document : ComposerDocument())
        view.invalidateIntrinsicContentSize()
        isRendering = false
        selectionDidChange()
    }

    private func attributes(for line: ComposerDocument.Line, style: Markup.InlineStyle) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        if showsFormatting, let kind = line.kind {
            let indent = CGFloat(line.level) * ComposerDocumentTextView.listIndent + ComposerDocumentTextView.markerWidth(kind)
            paragraph.firstLineHeadIndent = indent
            paragraph.headIndent = indent
        }
        let checked = showsFormatting && line.kind == .checklist(checked: true)
        return [
            .paragraphStyle: paragraph,
            .font: Style.Typography.faceUIFont(
                16, MarkupText.weight(for: showsFormatting ? style : []) ?? .regular,
                compatibleWith: view?.traitCollection
            ),
            .foregroundColor: checked ? Style.Color.secondaryUIColor : Style.Color.primaryTextUIColor,
            .strikethroughStyle: (checked || (showsFormatting && style.contains(.strikethrough))) ? NSUnderlineStyle.single.rawValue : 0
        ]
    }
}
