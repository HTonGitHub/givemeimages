import Foundation

struct LinkPreview {
    let title: String
    let description: String
    let thumbnailURL: String?
    let sourceName: String
    let isXiaohongshu: Bool
}

enum LinkPreviewLoader {
    static func load(_ url: String) async throws -> LinkPreview {
        let html = try await HttpClient.text(from: url)
        return LinkPreviewParser.parse(html: html, baseURL: url)
    }
}

enum LinkPreviewParser {
    private static let metaTagPattern = RegexPattern(#"<meta\b[^>]*>"#)
    private static let attrPattern = RegexPattern(#"([\w:-]+)\s*=\s*["'](.*?)["']"#)
    private static let titlePattern = RegexPattern(#"<title\b[^>]*>(.*?)</title>"#)
    private static let whitespacePattern = RegexPattern(#"\s+"#)
    private static let xhsNotePattern = RegexPattern(#""[^"]*note[^"]*"\s*:\s*\{"#)
    private static let xhsNoteTitlePattern = RegexPattern(#""title"\s*:\s*"((?:[^"\\]|\\.)*)""#)
    private static let xhsNoteDescPattern = RegexPattern(#""desc"\s*:\s*"((?:[^"\\]|\\.)*)""#)

    static func parse(html: String, baseURL: String) -> LinkPreview {
        var metadata: [String: String] = [:]
        for match in metaTagPattern.allGroups(html) where !match.isEmpty {
            var attrs: [String: String] = [:]
            for pairs in attrPattern.allGroups(match[0]) where pairs.count > 2 {
                attrs[pairs[1].lowercased()] = decode(pairs[2]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let key = (attrs["property"] ?? attrs["name"] ?? attrs["itemprop"])?.lowercased()
            guard let key, !key.isEmpty, let content = attrs["content"], !content.isEmpty else { continue }
            if metadata[key] == nil { metadata[key] = content }
        }

        let isXhs = HttpClient.isXiaohongshu(baseURL)
        let xhsNote = isXhs ? extractXhsNote(html) : nil
        let extractedImage = ImageParser.extract(html: html, baseURL: baseURL, filterSmall: false).first
        let metaImage = metadata["og:image"] ?? metadata["twitter:image"]
        let thumbnail: String?
        if isXhs {
            thumbnail = extractedImage ?? metaImage.flatMap { normalizeURL($0, baseURL: baseURL) }
        } else {
            thumbnail = metaImage.flatMap { normalizeURL($0, baseURL: baseURL) } ?? extractedImage
        }

        var title = xhsNote?.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if title.isEmpty {
            title = metadata["og:title"] ?? metadata["twitter:title"] ?? ""
        }
        if title.isEmpty, let groups = titlePattern.firstGroups(html), groups.count > 1 {
            title = cleanText(groups[1])
        }

        var description = xhsNote?.description ?? ""
        if description.isEmpty {
            description = metadata["og:description"] ?? metadata["description"] ?? metadata["twitter:description"] ?? ""
        }

        let sourceName: String
        if isXhs {
            sourceName = "小红书"
        } else if baseURL.lowercased().contains("weixin.qq.com") {
            sourceName = "微信公众号"
        } else {
            sourceName = URLComponents(string: baseURL)?.host ?? ""
        }

        return LinkPreview(
            title: title,
            description: description,
            thumbnailURL: thumbnail,
            sourceName: sourceName,
            isXiaohongshu: isXhs
        )
    }

    private static func extractXhsNote(_ html: String) -> (title: String?, description: String?)? {
        for match in xhsNotePattern.allMatches(html) {
            guard let brace = html.bracketAfter(match.range.upperBound) else { continue }
            guard let end = scanJsonObjectEnd(html, from: brace) else { continue }
            let note = String(html[brace...end])
            if !note.contains("\"imageList\"") { continue }
            let title = xhsNoteTitlePattern.firstGroups(note).flatMap { $0.count > 1 ? decodeJsonString($0[1]) : nil }
            let description = xhsNoteDescPattern.firstGroups(note).flatMap { $0.count > 1 ? decodeJsonString($0[1]) : nil }
            if title != nil || description != nil {
                return (title, description)
            }
        }
        return nil
    }

    private static func scanJsonObjectEnd(_ text: String, from start: String.Index) -> String.Index? {
        var depth = 0
        var inString = false
        var escaped = false
        var index = start
        while index < text.endIndex {
            let char = text[index]
            if inString {
                if escaped { escaped = false }
                else if char == "\\" { escaped = true }
                else if char == "\"" { inString = false }
            } else {
                switch char {
                case "\"": inString = true
                case "{": depth += 1
                case "}":
                    depth -= 1
                    if depth == 0 { return index }
                default: break
                }
            }
            index = text.index(after: index)
        }
        return nil
    }

    private static func decodeJsonString(_ value: String) -> String {
        TextDecoding.entities(TextDecoding.unescape(value))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizeURL(_ raw: String, baseURL: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        if value.hasPrefix("//") { return "https:" + value }
        if value.hasPrefix("http://") || value.hasPrefix("https://") { return value }
        if let base = URL(string: baseURL), let resolved = URL(string: value, relativeTo: base) {
            return resolved.absoluteString
        }
        return nil
    }

    private static func cleanText(_ value: String) -> String {
        let stripped = RegexPattern(#"<[^>]+>"#).replacing(decode(value), template: " ")
        return whitespacePattern.replacing(stripped, template: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decode(_ value: String) -> String {
        TextDecoding.entities(value)
    }
}

private extension String {
    func bracketAfter(_ index: String.Index) -> String.Index? {
        range(of: "{", range: index..<endIndex)?.lowerBound
    }
}
