import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

// MARK: - 极简 Markdown
//
// 不引第三方库：只解析「围栏代码块」和「行内语法」两类，
// 覆盖 AI 回复里 99% 的内容（加粗、行内代码、列表、代码块）。

enum MarkdownBlock: Hashable {
    case paragraph(String)
    case code(language: String?, text: String)
}

enum MarkdownParser {
    static func parse(_ raw: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var buffer: [String] = []
        var codeLines: [String] = []
        var inCode = false
        var lang: String?

        func flushParagraph() {
            let text = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { blocks.append(.paragraph(text)) }
            buffer.removeAll()
        }

        for line in raw.components(separatedBy: "\n") {
            if line.hasPrefix("```") {
                if inCode {
                    blocks.append(.code(language: lang, text: codeLines.joined(separator: "\n")))
                    codeLines.removeAll()
                    inCode = false
                    lang = nil
                } else {
                    flushParagraph()
                    let label = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    lang = label.isEmpty ? nil : label
                    inCode = true
                }
                continue
            }
            if inCode { codeLines.append(line) } else { buffer.append(line) }
        }

        if inCode, !codeLines.isEmpty {
            blocks.append(.code(language: lang, text: codeLines.joined(separator: "\n")))
        }
        flushParagraph()
        return blocks
    }

    /// 行内 Markdown：加粗 / 斜体 / 行内代码 / 链接。
    /// 解析失败时原样返回，不会把文本吃掉。
    static func attributed(_ text: String) -> AttributedString {
        guard containsMarkdown(text) else { return AttributedString(text) }

        var options = AttributedString.MarkdownParsingOptions()
        options.interpretedSyntax = .inlineOnlyPreservingWhitespace
        options.failurePolicy = .returnPartiallyParsedIfPossible

        guard let parsed = try? AttributedString(markdown: text, options: options) else {
            return AttributedString(text)
        }

        var result = parsed
        let codeRanges = result.runs
            .filter { $0.inlinePresentationIntent?.contains(.code) == true }
            .map { $0.range }
        for range in codeRanges {
            result[range].font = .system(.callout, design: .monospaced)
            result[range].backgroundColor = Color.primary.opacity(0.07)
        }
        return result
    }

    private static func containsMarkdown(_ text: String) -> Bool {
        for token in ["**", "__", "`", "~~", "](", "*", "_"] where text.contains(token) {
            return true
        }
        return false
    }
}

// MARK: - 渲染

struct MarkdownText: View {
    let text: String
    var tint: Color = .primary

    var body: some View {
        let blocks = MarkdownParser.parse(text)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let value):
                    Text(MarkdownParser.attributed(value))
                        .font(.system(size: 15.5))
                        .lineSpacing(3)
                        .foregroundStyle(tint)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                case .code(let language, let value):
                    CodeBlockView(language: language, code: value)
                }
            }
        }
    }
}

struct CodeBlockView: View {
    let language: String?
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text((language ?? "CODE").uppercased())
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = code
                    #endif
                    withAnimation(.easeOut(duration: 0.15)) { copied = true }
                    Haptics.tap()
                    Task {
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        withAnimation(.easeOut(duration: 0.15)) { copied = false }
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(copied ? Palette.mint : .secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)

            Divider().opacity(0.25)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(size: 12.5, design: .monospaced))
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .padding(11)
            }
        }
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}
