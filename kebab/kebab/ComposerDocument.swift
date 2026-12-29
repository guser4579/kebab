import Foundation

/// Editing uses UTF-16 offsets, like UITextView. List metadata belongs to each
/// line and inline attributes belong to its text. Entry content and saved
/// drafts use the existing text format at the persistence boundary.
nonisolated struct ComposerDocument: Equatable {
    struct Line: Equatable {
        var text: String
        var kind: Markup.ListKind?
        var indent: String
        var styles: [Markup.InlineStyle]

        init(_ text: String = "", kind: Markup.ListKind? = nil, indent: String = "",
             styles: [Markup.InlineStyle]? = nil) {
            self.text = text
            self.kind = kind
            self.indent = indent
            self.styles = styles ?? Array(repeating: [], count: text.utf16.count)
        }

        var marker: String {
            switch kind {
            case .bullet: return indent + "- "
            case .numbered(let number): return indent + "\(min(number, 999)). "
            case .checklist(let checked): return indent + (checked ? Checklist.checkedMarker : Checklist.uncheckedMarker)
            case nil: return ""
            }
        }

        var level: Int {
            guard kind != nil else { return 0 }
            return Markup.parseLine(marker).level
        }

        func encoded() -> String {
            var pairs: [(text: String, style: Markup.InlineStyle)] = []
            var offset = 0
            for character in text {
                let style = styles[offset]
                offset += character.utf16.count
                if pairs.last?.style == style {
                    pairs[pairs.count - 1].text.append(character)
                } else {
                    pairs.append((String(character), style))
                }
            }
            let conventional = pairs.map { pair in
                let stars = String(repeating: "*", count:
                    (pair.style.contains(.bold) ? 2 : 0) + (pair.style.contains(.italic) ? 1 : 0))
                let strike = pair.style.contains(.strikethrough) ? "~~" : ""
                return strike + stars + pair.text + stars + strike
            }.joined()
            let decoded = Markup.inline(conventional)
            let equivalent = decoded.plainText == text &&
                decoded.runs.flatMap { run in Array(repeating: run.style, count: run.text.utf16.count) } == styles
            let looksLikeList = kind == nil && Markup.parseLine(conventional).isList
            return marker + (equivalent && !looksLikeList && !text.unicodeScalars.starts(with: Markup.literalInlineHeader.unicodeScalars)
                ? conventional : Markup.encodeLiteralInline(pairs))
        }
    }

    private(set) var lines: [Line]

    init(_ content: String = "") {
        lines = content.components(separatedBy: "\n").map { raw in
            let parsed = Markup.parseLine(raw)
            let runs = Markup.inline(parsed.content).runs
            return Line(runs.map(\.text).joined(), kind: parsed.kind,
                        indent: String(raw.prefix(parsed.indentLength)),
                        styles: runs.flatMap { run in Array(repeating: run.style, count: run.text.utf16.count) })
        }
    }

    var text: String { lines.map(\.text).joined(separator: "\n") }
    var content: String { lines.map { $0.encoded() }.joined(separator: "\n") }
    var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var offsets: [Int] {
        var next = 0
        return lines.map { line in
            defer { next += line.text.utf16.count + 1 }
            return next
        }
    }

    func lineIndex(at offset: Int) -> Int {
        offsets.lastIndex { $0 <= offset } ?? 0
    }

    private func selectedLines(_ selection: NSRange) -> ClosedRange<Int> {
        let first = lineIndex(at: selection.location)
        let last = selection.length == 0 ? first : lineIndex(at: NSMaxRange(selection) - 1)
        return first...last
    }

    private func selectedStyles(_ range: NSRange) -> [Markup.InlineStyle] {
        guard range.length > 0 else { return [] }
        let selection = (text as NSString).rangeOfComposedCharacterSequences(for: range)
        let starts = offsets
        return selectedLines(selection).flatMap { index -> [Markup.InlineStyle] in
            let local = selectionInLine(selection, start: starts[index], length: lines[index].styles.count)
            return Array(lines[index].styles[local])
        }
    }

    private func selectionInLine(_ selection: NSRange, start: Int, length: Int) -> Range<Int> {
        let lower = min(length, max(0, selection.location - start))
        let upper = min(length, max(lower, NSMaxRange(selection) - start))
        return lower..<upper
    }

    func activeFormats(_ selection: NSRange) -> MarkupEditing.ActiveFormats {
        let kind = lines[lineIndex(at: selection.location)].kind
        let styles = selectedStyles(selection)
        func active(_ style: Markup.InlineStyle) -> Bool {
            !styles.isEmpty && styles.allSatisfy { $0.contains(style) }
        }
        var result = MarkupEditing.ActiveFormats()
        if case .bullet = kind { result.bullet = true }
        if case .numbered = kind { result.numbered = true }
        if case .checklist = kind { result.checklist = true }
        result.bold = active(.bold)
        result.italic = active(.italic)
        result.strikethrough = active(.strikethrough)
        result.canIndent = kind != nil
        result.hasSelection = !styles.isEmpty
        return result
    }

    mutating func toggleList(_ action: MarkupEditing.ListAction, at selection: NSRange) {
        let active = activeFormats(selection)
        let kind: Markup.ListKind?
        switch action {
        case .bullet: kind = active.bullet ? nil : .bullet
        case .numbered: kind = active.numbered ? nil : .numbered(1)
        case .checklist: kind = active.checklist ? nil : .checklist(checked: false)
        }
        for index in selectedLines(selection) {
            if case .checklist = kind, case .checklist = lines[index].kind { continue }
            lines[index].kind = kind
            if kind == nil { lines[index].indent = "" }
        }
    }

    mutating func toggleInline(_ style: Markup.InlineStyle, at range: NSRange) {
        let selected = selectedStyles(range)
        guard !selected.isEmpty else { return }
        let selection = (text as NSString).rangeOfComposedCharacterSequences(for: range)
        let removes = selected.allSatisfy { $0.contains(style) }
        let starts = offsets
        for index in selectedLines(selection) {
            let local = selectionInLine(selection, start: starts[index], length: lines[index].styles.count)
            for offset in local {
                if removes { lines[index].styles[offset].remove(style) }
                else { lines[index].styles[offset].insert(style) }
            }
        }
    }

    mutating func toggleCheckbox(at index: Int) {
        guard lines.indices.contains(index), case .checklist(let checked) = lines[index].kind else { return }
        lines[index].kind = .checklist(checked: !checked)
    }

    mutating func changeIndent(at selection: NSRange, by delta: Int) {
        for index in selectedLines(selection) where lines[index].kind != nil {
            let level = min(Markup.maxIndentLevel, max(0, lines[index].level + delta))
            lines[index].indent = String(repeating: " ", count: level * Markup.spacesPerIndent)
        }
    }

    /// Return on an empty item ends the list without inserting a blank line.
    /// Other Returns split the item, keeping the original checked state only
    /// on the first half.
    mutating func insertReturn(at range: NSRange) -> Int? {
        let index = lineIndex(at: range.location)
        guard let kind = lines[index].kind else { return nil }
        if range.length == 0 && lines[index].text.trimmingCharacters(in: .whitespaces).isEmpty {
            let start = offsets[index]
            lines[index] = Line()
            return start
        }
        replace(range, with: "\n")
        switch kind {
        case .bullet: lines[index + 1].kind = .bullet
        case .numbered(let n): lines[index + 1].kind = .numbered(n + 1)
        case .checklist: lines[index + 1].kind = .checklist(checked: false)
        }
        lines[index + 1].indent = lines[index].indent
        return range.location + 1
    }

    /// Adopts native text edits without converting pasted text into a
    /// technical editing mode. Inserted text is unstyled; existing text
    /// preserves both attributes and paragraph metadata when moved or split.
    mutating func replace(_ range: NSRange, with replacement: String, styles: [Markup.InlineStyle]? = nil) {
        let starts = offsets
        let first = lineIndex(at: range.location)
        let last = lineIndex(at: NSMaxRange(range))
        var leading = lines[first]
        let trailing = lines[last]
        let prefixLength = range.location - starts[first]
        let suffixOffset = NSMaxRange(range) - starts[last]
        let prefix = (leading.text as NSString).substring(to: prefixLength)
        let suffix = (trailing.text as NSString).substring(from: suffixOffset)
        let chunks = replacement.components(separatedBy: "\n")
        if first != last && prefixLength == 0 && replacement.isEmpty {
            leading.kind = trailing.kind
            leading.indent = trailing.indent
        }
        var styleOffset = 0
        var revised = chunks.map { chunk in
            let start = styleOffset
            let end = start + chunk.utf16.count
            styleOffset = end + 1
            return Line(chunk, styles: styles.map { Array($0[start..<end]) })
        }
        revised[0].text = prefix + revised[0].text
        revised[0].styles.insert(contentsOf: leading.styles.prefix(prefixLength), at: 0)
        revised[0].kind = leading.kind
        revised[0].indent = leading.indent
        let final = revised.count - 1
        revised[final].text += suffix
        revised[final].styles.append(contentsOf: trailing.styles.dropFirst(suffixOffset))
        if final > 0 && first != last {
            revised[final].kind = trailing.kind
            revised[final].indent = trailing.indent
        }
        for index in revised.indices {
            var offset = 0
            for character in revised[index].text {
                let length = character.utf16.count
                if length > 1 {
                    let style = revised[index].styles[offset]
                    for unit in (offset + 1)..<(offset + length) {
                        revised[index].styles[unit] = style
                    }
                }
                offset += length
            }
        }
        lines.replaceSubrange(first...last, with: revised)
    }

    /// The numbering renderer shares the same run rules as posted entries.
    var displayNumbers: [Int: Int] {
        Markup.displayNumbers(for: lines.map { $0.marker })
    }
}
