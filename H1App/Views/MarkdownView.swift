import SwiftUI

// MARK: - Model

enum MDBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case code(lang: String?, code: String)
    case quote(String)
    case list([MDListItem])
    case rule
    case table(header: [String], rows: [[String]])
}

struct MDListItem {
    var level: Int
    var marker: String
    var text: String
}

// MARK: - Parser

/// HackerOne raporlarında kullanılan Markdown'ın (GitHub benzeri) blok düzeyinde ayrıştırıcısı.
/// Satır içi biçimler (kalın, italik, `kod`, link) AttributedString ile işlenir.
enum MarkdownParser {
    private final class Box { let blocks: [MDBlock]; init(_ b: [MDBlock]) { blocks = b } }
    private static let cache = NSCache<NSString, Box>()

    static func parse(_ source: String) -> [MDBlock] {
        if let hit = cache.object(forKey: source as NSString) { return hit.blocks }
        let result = parseUncached(source)
        cache.setObject(Box(result), forKey: source as NSString)
        return result
    }

    private static func parseUncached(_ source: String) -> [MDBlock] {
        let lines = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var blocks: [MDBlock] = []
        var para: [String] = []
        var i = 0

        func flush() {
            let text = para.joined(separator: "\n").trimmingCharacters(in: .newlines)
            if !text.trimmingCharacters(in: .whitespaces).isEmpty { blocks.append(.paragraph(text)) }
            para = []
        }

        while i < lines.count {
            let line = lines[i]
            let t = line.trimmingCharacters(in: .whitespaces)

            // ``` veya ~~~ kod bloğu
            if t.hasPrefix("```") || t.hasPrefix("~~~") {
                flush()
                let fence = String(t.prefix(3))
                let lang = t.dropFirst(3).trimmingCharacters(in: .whitespaces)
                var code: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
                    code.append(lines[i])
                    i += 1
                }
                i += 1
                blocks.append(.code(lang: lang.isEmpty ? nil : lang, code: code.joined(separator: "\n")))
                continue
            }

            if t.isEmpty { flush(); i += 1; continue }

            // 4 boşluk / tab ile girintili kod bloğu (yalnızca paragraf dışında ve liste ardından değilse)
            let prevIsList: Bool = { if case .list = blocks.last { return true } else { return false } }()
            if para.isEmpty, !prevIsList, line.hasPrefix("    ") || line.hasPrefix("\t"), listItem(t) == nil {
                var code: [String] = []
                while i < lines.count {
                    let l = lines[i]
                    if l.hasPrefix("    ") { code.append(String(l.dropFirst(4))) }
                    else if l.hasPrefix("\t") { code.append(String(l.dropFirst(1))) }
                    else if l.trimmingCharacters(in: .whitespaces).isEmpty { code.append("") }
                    else { break }
                    i += 1
                }
                while code.last?.isEmpty == true { code.removeLast() }
                blocks.append(.code(lang: nil, code: code.joined(separator: "\n")))
                continue
            }

            // Setext başlık (alt satırı === veya ---)
            if !para.isEmpty, t.count >= 2, t.allSatisfy({ $0 == "=" }) || t.allSatisfy({ $0 == "-" }) {
                let title = para.removeLast()
                flush()
                blocks.append(.heading(level: t.first == "=" ? 1 : 2, text: title.trimmingCharacters(in: .whitespaces)))
                i += 1
                continue
            }

            // # Başlık
            if let h = heading(t) { flush(); blocks.append(.heading(level: h.0, text: h.1)); i += 1; continue }

            // --- yatay çizgi
            if isRule(t) { flush(); blocks.append(.rule); i += 1; continue }

            // > alıntı
            if t.hasPrefix(">") {
                flush()
                var q: [String] = []
                while i < lines.count {
                    let lt = lines[i].trimmingCharacters(in: .whitespaces)
                    guard lt.hasPrefix(">") else { break }
                    var rest = lt.dropFirst()
                    if rest.first == " " { rest = rest.dropFirst() }
                    q.append(String(rest))
                    i += 1
                }
                blocks.append(.quote(q.joined(separator: "\n")))
                continue
            }

            // | tablo |
            if t.hasPrefix("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                flush()
                let header = cells(t)
                i += 2
                var rows: [[String]] = []
                while i < lines.count {
                    let lt = lines[i].trimmingCharacters(in: .whitespaces)
                    guard lt.hasPrefix("|") else { break }
                    rows.append(cells(lt))
                    i += 1
                }
                blocks.append(.table(header: header, rows: rows))
                continue
            }

            // - liste / 1. liste
            if listItem(t) != nil {
                flush()
                var items: [MDListItem] = []
                while i < lines.count {
                    let l = lines[i]
                    let lt = l.trimmingCharacters(in: .whitespaces)
                    if lt.isEmpty {
                        if i + 1 < lines.count, listItem(lines[i + 1].trimmingCharacters(in: .whitespaces)) != nil { i += 1; continue }
                        break
                    }
                    let indent = l.prefix(while: { $0 == " " || $0 == "\t" }).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
                    if let (marker, text) = listItem(lt) {
                        items.append(MDListItem(level: min(indent / 2, 4), marker: marker, text: text))
                    } else if indent >= 2, !items.isEmpty {
                        items[items.count - 1].text += "\n" + lt
                    } else {
                        break
                    }
                    i += 1
                }
                blocks.append(.list(items))
                continue
            }

            para.append(line)
            i += 1
        }
        flush()
        return blocks
    }

    private static func heading(_ t: String) -> (Int, String)? {
        let hashes = t.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(hashes) else { return nil }
        let rest = t.dropFirst(hashes)
        guard rest.isEmpty || rest.first == " " else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        while text.hasSuffix("#") { text.removeLast() }
        return (hashes, text.trimmingCharacters(in: .whitespaces))
    }

    private static func isRule(_ t: String) -> Bool {
        let s = t.replacingOccurrences(of: " ", with: "")
        guard s.count >= 3, let f = s.first, "-*_".contains(f) else { return false }
        return s.allSatisfy { $0 == f }
    }

    static func listItem(_ t: String) -> (String, String)? {
        if let f = t.first, "-*+".contains(f), t.dropFirst().first == " " {
            var text = String(t.dropFirst(2))
            // GitHub görev kutuları
            if text.hasPrefix("[ ] ") { return ("☐", String(text.dropFirst(4))) }
            if text.hasPrefix("[x] ") || text.hasPrefix("[X] ") { text = String(text.dropFirst(4)); return ("☑", text) }
            return ("•", text)
        }
        let digits = t.prefix(while: { $0.isNumber })
        if !digits.isEmpty, digits.count <= 3 {
            let rest = t.dropFirst(digits.count)
            if let c = rest.first, c == "." || c == ")", rest.dropFirst().first == " " {
                return (digits + ".", String(rest.dropFirst(2)))
            }
        }
        return nil
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.contains("-") else { return false }
        return t.allSatisfy { "|-: ".contains($0) }
    }

    private static func cells(_ t: String) -> [String] {
        var s = t
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    // MARK: Inline

    private static let imageRegex = try! NSRegularExpression(pattern: #"!\[([^\]]*)\]\(([^)\s]+)[^)]*\)"#)
    private static let attachmentRegex = try! NSRegularExpression(pattern: #"\{F(\d+)\}"#)
    private static let bareURLRegex = try! NSRegularExpression(pattern: #"(?<![\(<\[])\bhttps?://[^\s<>\)\]]+"#)

    /// Satır içi Markdown → AttributedString. Görseller otomatik yüklenmez, link olarak gösterilir.
    /// `{F123}` HackerOne ek referansları tıklanabilir hale gelir.
    private final class InlineBox { let value: AttributedString; init(_ v: AttributedString) { value = v } }
    private static let inlineCache = NSCache<NSString, InlineBox>()

    static func inline(_ raw: String, codeColor: Color) -> AttributedString {
        let cacheKey = raw as NSString
        if let hit = inlineCache.object(forKey: cacheKey) { return hit.value }
        let result = inlineUncached(raw, codeColor: codeColor)
        inlineCache.setObject(InlineBox(result), forKey: cacheKey)
        return result
    }

    private static func inlineUncached(_ raw: String, codeColor: Color) -> AttributedString {
        var s = raw
        s = replace(imageRegex, in: s) { m in "[🖼 \(m[1].isEmpty ? "görsel" : m[1])](\(m[2]))" }
        s = replace(attachmentRegex, in: s) { m in "[📎 F\(m[1])](h1attachment://\(m[1]))" }
        // Çıplak URL'leri tıklanabilir yap — ama `kod` içindekilere dokunma.
        if !s.contains("](") {
            let parts = s.components(separatedBy: "`")
            s = parts.enumerated().map { idx, part in
                idx % 2 == 0 ? replace(bareURLRegex, in: part) { m in "<\(m[0])>" } : part
            }.joined(separator: "`")
        }

        let opts = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: false,
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        var attr = (try? AttributedString(markdown: s, options: opts)) ?? AttributedString(raw)

        for run in attr.runs {
            if let intent = run.inlinePresentationIntent, intent.contains(.code) {
                attr[run.range].font = .system(.callout, design: .monospaced)
                attr[run.range].foregroundColor = codeColor
                attr[run.range].backgroundColor = codeColor.opacity(0.12)
            }
        }
        return attr
    }

    private static func replace(_ re: NSRegularExpression, in s: String, with make: ([String]) -> String) -> String {
        let ns = s as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let groups = (0..<m.numberOfRanges).map { idx -> String in
                let r = m.range(at: idx)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
            out += make(groups)
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return out
    }
}

// MARK: - View

struct MarkdownView: View {
    let source: String
    var onAttachment: ((String) -> Void)? = nil
    var onLink: ((URL) -> Void)? = nil

    private var blocks: [MDBlock] { MarkdownParser.parse(source) }
    private let codeColor = Theme.violet

    init(_ source: String, onAttachment: ((String) -> Void)? = nil, onLink: ((URL) -> Void)? = nil) {
        self.source = source
        self.onAttachment = onAttachment
        self.onLink = onLink
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.openURL, OpenURLAction { url in
            if url.scheme == "h1attachment" {
                onAttachment?(url.host ?? url.absoluteString.replacingOccurrences(of: "h1attachment://", with: ""))
            } else if let onLink {
                onLink(url)
            } else {
                return .systemAction
            }
            return .handled
        })
    }

    @ViewBuilder
    private func blockView(_ block: MDBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            VStack(alignment: .leading, spacing: 4) {
                inlineText(text)
                    .font(headingFont(level))
                if level <= 2 { Divider() }
            }
            .padding(.top, level <= 2 ? 6 : 2)

        case .paragraph(let text):
            inlineText(text)
                .font(.callout)
                .lineSpacing(3)

        case .code(let lang, let code):
            CodeBlockView(lang: lang, code: code)

        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.secondary.opacity(0.4))
                    .frame(width: 4)
                MarkdownView(text, onAttachment: onAttachment, onLink: onLink)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

        case .list(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(item.level > 0 && item.marker == "•" ? "◦" : item.marker)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 16, alignment: .trailing)
                        inlineText(item.text)
                            .font(.callout)
                    }
                    .padding(.leading, CGFloat(item.level) * 18)
                }
            }

        case .rule:
            Divider().padding(.vertical, 4)

        case .table(let header, let rows):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        ForEach(Array(header.enumerated()), id: \.offset) { _, h in
                            inlineText(h).font(.caption.weight(.bold)).padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.secondary.opacity(0.12))
                        }
                    }
                    ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                        GridRow {
                            ForEach(0..<header.count, id: \.self) { c in
                                inlineText(c < row.count ? row[c] : "").font(.caption).padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(idx % 2 == 1 ? Color.secondary.opacity(0.05) : .clear)
                            }
                        }
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.25)))
            }
        }
    }

    private func inlineText(_ s: String) -> some View {
        Text(MarkdownParser.inline(s, codeColor: codeColor))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .title2.bold()
        case 2: return .title3.bold()
        case 3: return .headline
        default: return .subheadline.bold()
        }
    }
}

struct CodeBlockView: View {
    let lang: String?
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(lang?.uppercased() ?? L("KOD"))
                    .font(.caption2.weight(.semibold).monospaced())
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    Label(copied ? L("Kopyalandı") : L("Kopyala"), systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.primary.opacity(0.05))

            Divider()

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(12)
            }
        }
        .background(Theme.surface2)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08)))
        .sensoryFeedback(.success, trigger: copied) { _, new in new }
    }
}
