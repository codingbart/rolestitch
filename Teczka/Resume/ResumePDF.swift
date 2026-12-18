import CoreGraphics
import CoreText
import Foundation

enum ResumeTemplate: String, CaseIterable {
    case classic = "Classic"
    case modern = "Modern"

    func render(_ document: ResumeDocument) throws -> Data {
        let data = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &page, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let layout = ResumeLayout(context: context, page: page, modern: self == .modern)
        layout.draw(document)
        context.closePDF()
        return data as Data
    }
}

private final class ResumeLayout {
    private let context: CGContext
    private let page: CGRect
    private let modern: Bool
    private let margin: CGFloat = 46
    private let ink = CGColor(gray: 0.12, alpha: 1)
    private let muted = CGColor(gray: 0.32, alpha: 1)
    private let teal = CGColor(srgbRed: 0.02, green: 0.35, blue: 0.33, alpha: 1)
    private var y: CGFloat = 0

    init(context: CGContext, page: CGRect, modern: Bool) {
        self.context = context
        self.page = page
        self.modern = modern
    }

    private struct Line {
        let text: CTLine
        let height: CGFloat
        let ascent: CGFloat
        let gap: CGFloat
        let indent: CGFloat
        let centered: Bool
    }

    private func lines(_ value: String, size: CGFloat = 11, bold: Bool = false,
                       color: CGColor? = nil, gap: CGFloat = 4, header: Bool = false,
                       bullet: Bool = false) -> [Line] {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        let fontName = modern ? (bold ? "HelveticaNeue-Bold" : "HelveticaNeue")
                              : (bold ? "Georgia-Bold" : "Georgia")
        let font = CTFontCreateWithName(fontName as CFString, size, nil)
        let string = NSAttributedString(string: text, attributes: [
            .init(kCTFontAttributeName as String): font,
            .init(kCTForegroundColorAttributeName as String): color ?? ink
        ])
        let typesetter = CTTypesetterCreateWithAttributedString(string)
        var offset = 0
        var result: [Line] = []
        while offset < string.length {
            let indent: CGFloat = bullet && offset > 0 ? 11 : 0
            let count = CTTypesetterSuggestLineBreak(typesetter, offset, page.width - 2 * margin - indent)
            guard count > 0 else { break }
            let line = CTTypesetterCreateLine(typesetter, CFRange(location: offset, length: count))
            var ascent: CGFloat = 0, descent: CGFloat = 0
            CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            result.append(Line(text: line, height: ceil(max(size * 1.36, ascent + descent)),
                               ascent: ascent, gap: offset == 0 ? gap : 0, indent: indent,
                               centered: header && !modern))
            offset += count
        }
        return result
    }

    private func beginPage() {
        context.beginPDFPage(nil)
        context.textMatrix = .identity
        y = page.height - margin
        if modern {
            context.setFillColor(teal)
            context.fill(CGRect(x: margin, y: y + 13, width: 42, height: 4))
        }
    }

    private func drawBlock(_ block: [Line]) {
        // Keep short entries together and reserve space for the heading and first lines of long ones.
        let available = page.height - 2 * margin
        let total = block.reduce(CGFloat.zero) { $0 + $1.height + $1.gap }
        let needed = total <= available ? total : block.prefix(4).reduce(CGFloat.zero) { $0 + $1.height + $1.gap }
        if y - needed < margin && y < page.height - margin {
            context.endPDFPage()
            beginPage()
        }
        for line in block {
            if y - line.gap - line.height < margin {
                context.endPDFPage()
                beginPage()
            }
            if y < page.height - margin { y -= line.gap }
            let x = line.centered ? CTLineGetPenOffsetForFlush(line.text, 0.5, page.width) : margin + line.indent
            context.textPosition = CGPoint(x: x, y: y - line.ascent)
            CTLineDraw(line.text, context)
            y -= line.height
        }
    }

    func draw(_ document: ResumeDocument) {
        beginPage()
        let basics = document.fields["basics"] as? [String: Any] ?? [:]
        let contact = joined(basics, ["email", "phone", "url"])
        drawBlock(lines(document.name, size: 28, bold: true, gap: 0, header: true)
                  + lines(document.headline ?? "", size: 15, color: modern ? teal : ink, gap: 1, header: true)
                  + lines(contact, size: 10, color: muted, gap: 6, header: true))
        drawBlock(lines(document.summary ?? "", gap: 15))
        section(document, "work", "Work Experience", ["position", "name"])
        section(document, "skills", "Skills", ["name", "level"])
        section(document, "projects", "Projects", ["name"])
        section(document, "education", "Education", ["institution", "studyType", "area"])
        section(document, "certificates", "Certificates", ["name", "issuer"])
        section(document, "languages", "Languages", ["language", "fluency"])
        section(document, "volunteer", "Volunteering", ["position", "organization"])
        section(document, "awards", "Awards", ["title", "awarder"])
        section(document, "publications", "Publications", ["name", "publisher"])
        section(document, "interests", "Interests", ["name"])
        section(document, "references", "References", ["name"])
        context.endPDFPage()
    }

    private func joined(_ item: [String: Any], _ keys: [String], separator: String = "  ·  ") -> String {
        keys.compactMap { item[$0] as? String }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: separator)
    }

    private func section(_ document: ResumeDocument, _ key: String, _ title: String, _ headings: [String]) {
        var first = true
        for item in document.fields[key] as? [[String: Any]] ?? [] {
            let heading = joined(item, headings)
            let dates = joined(item, ["startDate", "endDate", "date", "releaseDate"], separator: " – ")
            var block = lines(heading, size: 12, bold: true, gap: first ? 6 : 11)
            block += lines(dates, size: 10, color: muted, gap: 2)
            block += lines(joined(item, ["summary", "description", "reference"], separator: "\n"))
            for highlight in item["highlights"] as? [String] ?? [] where !highlight.isEmpty {
                block += lines("•  " + highlight, gap: 2, bullet: true)
            }
            for field in ["keywords", "courses"] {
                block += lines((item[field] as? [String] ?? []).joined(separator: ", "))
            }
            block += lines(item["url"] as? String ?? "", size: 10, color: modern ? teal : muted)
            guard !block.isEmpty else { continue }
            if first {
                block = lines(modern ? title.uppercased() : title, size: modern ? 11 : 15,
                              bold: true, color: modern ? teal : ink, gap: 18) + block
                first = false
            }
            drawBlock(block)
        }
    }
}
