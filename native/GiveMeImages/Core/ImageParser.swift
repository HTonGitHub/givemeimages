import Foundation

/// 从微信图文 / 贴图号 / 小红书页面里提取无水印原图地址。
enum ImageParser {

    private static let imgTag = RegexPattern(#"<img\b[^>]*>"#)
    private static let attrPattern = RegexPattern(#"([\w:-]+)\s*=\s*["'](.*?)["']"#)
    private static let bgUrlPattern = RegexPattern(#"url\(\s*["']?(.*?)["']?\s*\)"#)
    private static let styleTagPattern = RegexPattern(#"<[^>]+?\bstyle\s*=\s*["']([^"']*)["'][^>]*>"#)

    // 贴图号 / 图集：图片在 JS 的 cdn_url 字段里
    private static let cdnUrlPattern = RegexPattern(#"(?<![\w.])cdn_url\s*:\s*['"]([^'"]+)['"]"#)
    private static let pictureWidthPattern = RegexPattern(#"(?<![\w.])width\s*:\s*['"]?(\d+)"#)
    private static let pictureHeightPattern = RegexPattern(#"(?<![\w.])height\s*:\s*['"]?(\d+)"#)
    private static let watermarkCdnPattern = RegexPattern(#"watermark_info\s*:\s*\{[^}]*?cdn_url\s*:\s*['"]([^'"]+)['"]"#)
    private static let contentNoencodePattern = RegexPattern(#"content_noencode\s*:\s*'((?:[^'\\]|\\.)*)'"#)

    private static let mmbizTokenPattern = RegexPattern(#"https?://mmbiz\.qpic\.cn/[^/]+/([^/?]+)"#)
    private static let videoCdnPattern = RegexPattern(#"(wxapp\.tc\.qq\.com|mpvideo\.qpic\.cn|/videomy|\.mp4(?:\?|$))"#)

    private static let xhsImageListPattern = RegexPattern(#""imageList"\s*:\s*\["#)
    private static let xhsFileIdPattern = RegexPattern(#""fileId"\s*:\s*"((?:[^"\\]|\\.)*)""#)
    private static let xhsTraceIdPattern = RegexPattern(#""traceId"\s*:\s*"((?:[^"\\]|\\.)*)""#)
    private static let xhsWidthPattern = RegexPattern(#""width"\s*:\s*(\d+)"#)
    private static let xhsHeightPattern = RegexPattern(#""height"\s*:\s*(\d+)"#)
    /// 新版笔记页的图片地址直接放在 "url" 字段里（sns-webpic 域名）。
    private static let xhsDirectUrlPattern = RegexPattern(#""url"\s*:\s*"((?:[^"\\]|\\.)*)""#)

    private static let srcKeys = [
        "data-src", "data-original", "data-lazy-src", "data-echo",
        "data-actualsrc", "data-url", "data-cover", "src"
    ]
    private static let watermarkKeys = ["watermark", "tp", "wxfrom", "wx_lazy"]

    static func extract(
        html: String,
        baseURL: String,
        filterSmall: Bool = true,
        minImageSize: Int = 200
    ) -> [String] {
        if HttpClient.isXiaohongshu(baseURL) {
            return extractXhsOriginals(html: html, filterSmall: filterSmall, minImageSize: minImageSize)
        }

        var seen = Set<String>()
        var results: [String] = []
        var watermarkURLs = Set<String>()

        for groups in watermarkCdnPattern.allGroups(html) where groups.count > 1 {
            watermarkURLs.insert(decodeEscapes(groups[1]))
        }

        var hasClean = false

        func add(_ raw: String?) {
            guard let raw, !raw.isEmpty else { return }
            var url = decodeEscapes(raw)
            guard let normalized = normalize(url, base: baseURL) else { return }
            url = normalized
            if url.hasPrefix("data:") || url.hasPrefix("blob:") || url.hasPrefix("javascript:") { return }
            url = stripWatermarkParams(url)
            if videoCdnPattern.isMatch(url) { return }
            let key = imageKey(url)
            if seen.contains(key) { return }
            seen.insert(key)
            results.append(url)
        }

        // 1) 贴图号 / 图集：取每个条目最外层 cdn_url
        for url in extractPictureCdnUrls(html: html, filterSmall: filterSmall, minImageSize: minImageSize) {
            if watermarkURLs.contains(decodeEscapes(url)) { continue }
            add(url)
            hasClean = true
        }

        // 2) 普通图文：content_noencode 里是无水印 HTML
        if !hasClean, let groups = contentNoencodePattern.firstGroups(html), groups.count > 1 {
            let cleanHTML = decodeEscapes(groups[1])
            let urls = extractFromHTML(cleanHTML, filterSmall: filterSmall, minImageSize: minImageSize)
            if !urls.isEmpty {
                urls.forEach { add($0) }
                hasClean = true
            }
        }

        // 3) 兜底：整页 HTML
        if !hasClean {
            extractFromHTML(html, filterSmall: filterSmall, minImageSize: minImageSize).forEach { add($0) }
        }

        return results
    }

    // MARK: - 贴图号 / 图集

    private static func extractPictureCdnUrls(
        html: String,
        filterSmall: Bool,
        minImageSize: Int
    ) -> [String] {
        guard let keyRange = html.range(of: "picture_page_info_list") else { return [] }
        guard let bracket = html[bracket: "[", after: keyRange.upperBound] else { return [] }
        guard let end = scanBalancedArrayEnd(html, from: bracket) else { return [] }
        let contentStart = html.index(after: bracket)
        guard contentStart < end else { return [] }
        let content = String(html[contentStart..<end])

        var result: [String] = []
        var depth = 0
        var objectStart = -1
        var inString = false
        var escaped = false
        let chars = Array(content)

        for index in 0..<chars.count {
            let c = chars[index]
            if inString {
                if escaped { escaped = false }
                else if c == "\\" { escaped = true }
                else if c == "'" { inString = false }
            } else {
                switch c {
                case "'":
                    inString = true
                case "{":
                    if depth == 0 { objectStart = index }
                    depth += 1
                case "}":
                    depth -= 1
                    if depth == 0 && objectStart >= 0 {
                        let object = String(chars[objectStart...index])
                        if let groups = cdnUrlPattern.firstGroups(object), groups.count > 1 {
                            let width = pictureWidthPattern.firstGroups(object).flatMap { Int($0[1]) } ?? 0
                            let height = pictureHeightPattern.firstGroups(object).flatMap { Int($0[1]) } ?? 0
                            if !isTooSmall(width: width, height: height, filterSmall: filterSmall, minImageSize: minImageSize) {
                                result.append(groups[1])
                            }
                        }
                        objectStart = -1
                    }
                default:
                    break
                }
            }
        }
        return result
    }

    // MARK: - 小红书

    private static func extractXhsOriginals(
        html: String,
        filterSmall: Bool,
        minImageSize: Int
    ) -> [String] {
        var results: [String] = []
        var seenIds = Set<String>()
        for match in xhsImageListPattern.allMatches(html) {
            guard let bracket = html[bracket: "[", after: match.range.upperBound] else { continue }
            guard let end = scanBalancedArrayEnd(html, from: bracket) else { continue }
            let contentStart = html.index(after: bracket)
            guard contentStart < end else { continue }
            let content = String(html[contentStart..<end])
            for object in extractJsonObjects(content) {
                let width = xhsWidthPattern.firstGroups(object).flatMap { Int($0[1]) } ?? 0
                let height = xhsHeightPattern.firstGroups(object).flatMap { Int($0[1]) } ?? 0
                if isTooSmall(width: width, height: height, filterSmall: filterSmall, minImageSize: minImageSize) { continue }
                // fileId 是稳定标识：用它拼原图地址，同时天然去重（同一张图会有 H5_DTL / H5_PRV 多个变体）
                if let groups = xhsFileIdPattern.firstGroups(object), groups.count > 1,
                   let fileId = decodeXhsImageId(groups[1]) {
                    guard seenIds.insert(fileId).inserted else { continue }
                    results.append("https://ci.xiaohongshu.com/\(fileId)")
                    continue
                }
                if let direct = xhsDirectUrlPattern.firstGroups(object).flatMap({ $0.count > 1 ? $0[1] : nil }),
                   let normalized = normalizeXhsDirect(direct) {
                    if let id = xhsIdFromURL(normalized), !seenIds.insert(id).inserted { continue }
                    results.append(normalized)
                }
            }
        }
        return results
    }

    /// 从 webpic 地址里取出图片 id 用于去重。
    private static func xhsIdFromURL(_ url: String) -> String? {
        let path = url.split(separator: "?").first.map(String.init) ?? url
        guard let last = path.split(separator: "/").last.map(String.init), !last.isEmpty else { return nil }
        return last.split(separator: "!").first.map(String.init)
    }

    private static func decodeXhsImageId(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        let id = decodeEscapes(value)
            .replacingOccurrences(of: "\\/", with: "/")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return nil }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789/_-")
        guard id.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return id
    }

    /// 还原 \u002F 转义并把 http 升级为 https，保留 !h5_1080jpg 这类尺寸后缀。
    private static func normalizeXhsDirect(_ raw: String) -> String? {
        var value = decodeEscapes(raw).replacingOccurrences(of: "\\/", with: "/")
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.hasPrefix("http") else { return nil }
        if value.hasPrefix("http://") {
            value = "https://" + String(value.dropFirst("http://".count))
        }
        return value.contains("xhscdn") ? value : nil
    }

    // MARK: - HTML 解析
    private static func extractFromHTML(
        _ fragment: String,
        filterSmall: Bool,
        minImageSize: Int
    ) -> [String] {
        var urls: [String] = []
        for match in imgTag.allGroups(fragment) where !match.isEmpty {
            let tag = match[0]
            var attrs: [String: String] = [:]
            for pairs in attrPattern.allGroups(tag) where pairs.count > 2 {
                attrs[pairs[1].lowercased()] = pairs[2]
            }
            let width = (attrs["data-w"] ?? attrs["data-width"] ?? attrs["width"]).flatMap { Int($0) } ?? 0
            let ratio = attrs["data-ratio"].flatMap { Double($0) } ?? 0
            var height = (attrs["data-height"] ?? attrs["height"]).flatMap { Int($0) } ?? 0
            if height == 0, width > 0, ratio > 0 {
                height = Int(Double(width) * ratio)
            }
            if isTooSmall(width: width, height: height, filterSmall: filterSmall, minImageSize: minImageSize) { continue }
            var source: String?
            for key in srcKeys {
                if let value = attrs[key], !value.isEmpty {
                    source = value
                    break
                }
            }
            if let source { urls.append(source) }
            if let style = attrs["style"] {
                for groups in bgUrlPattern.allGroups(style) where groups.count > 1 {
                    urls.append(groups[1])
                }
            }
        }
        for groups in styleTagPattern.allGroups(fragment) where groups.count > 1 {
            for match in bgUrlPattern.allGroups(groups[1]) where match.count > 1 {
                urls.append(match[1])
            }
        }
        return urls
    }

    private static func isTooSmall(width: Int, height: Int, filterSmall: Bool, minImageSize: Int) -> Bool {
        if !filterSmall || minImageSize <= 0 { return false }
        return (width > 0 && width < minImageSize) || (height > 0 && height < minImageSize)
    }

    private static func imageKey(_ url: String) -> String {
        if let groups = mmbizTokenPattern.firstGroups(url), groups.count > 1 {
            return "mmbiz:" + groups[1]
        }
        return url
    }

    /// 还原 \x41 / \u4E2D 这类转义与 HTML 实体。
    private static func decodeEscapes(_ value: String) -> String {
        TextDecoding.entities(TextDecoding.unescape(value))
    }

    private static func stripWatermarkParams(_ url: String) -> String {
        guard let queryIndex = url.firstIndex(of: "?") else { return url }
        let base = String(url[url.startIndex..<queryIndex])
        var rest = String(url[url.index(after: queryIndex)...])
        var fragment = ""
        if let hashIndex = rest.firstIndex(of: "#") {
            fragment = String(rest[hashIndex...])
            rest = String(rest[rest.startIndex..<hashIndex])
        }
        let parts = rest.split(separator: "&", omittingEmptySubsequences: false).filter { part in
            let value = String(part)
            if value.isEmpty { return false }
            return !watermarkKeys.contains { key in value == key || value.hasPrefix(key + "=") }
        }
        let query = parts.isEmpty ? "" : "?" + parts.joined(separator: "&")
        return base + query + fragment
    }

    private static func normalize(_ raw: String, base: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        if value.hasPrefix("//") { return "https:" + value }
        if value.hasPrefix("http://") || value.hasPrefix("https://") { return value }
        return resolve(base: base, reference: value)
    }

    private static func resolve(base: String, reference: String) -> String {
        if let baseURL = URL(string: base), let resolved = URL(string: reference, relativeTo: baseURL) {
            return resolved.absoluteString
        }
        let trimmedBase = base.hasSuffix("/") ? String(base.dropLast()) : base
        let trimmedRef = reference.hasPrefix("/") ? String(reference.dropFirst()) : reference
        return trimmedBase + "/" + trimmedRef
    }

    // MARK: - 扫描辅助

    private static func scanBalancedArrayEnd(_ text: String, from start: String.Index) -> String.Index? {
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
                case "[": depth += 1
                case "]":
                    depth -= 1
                    if depth == 0 { return index }
                default: break
                }
            }
            index = text.index(after: index)
        }
        return nil
    }

    private static func extractJsonObjects(_ content: String) -> [String] {
        let chars = Array(content)
        var objects: [String] = []
        var depth = 0
        var objectStart = -1
        var inString = false
        var escaped = false
        for index in 0..<chars.count {
            let char = chars[index]
            if inString {
                if escaped { escaped = false }
                else if char == "\\" { escaped = true }
                else if char == "\"" { inString = false }
            } else {
                switch char {
                case "\"": inString = true
                case "{":
                    if depth == 0 { objectStart = index }
                    depth += 1
                case "}":
                    depth -= 1
                    if depth == 0 && objectStart >= 0 {
                        objects.append(String(chars[objectStart...index]))
                        objectStart = -1
                    }
                default: break
                }
            }
        }
        return objects
    }
    // MARK: - 诊断

    struct PageStats {
        let pictureHits: Int
        let hasNoencode: Bool
        let imgTags: Int
        let cdnHits: Int
        let watermarkHits: Int
    }

    static func stats(html: String) -> PageStats {
        PageStats(
            pictureHits: occurrences(of: "picture_page_info_list", in: html),
            hasNoencode: contentNoencodePattern.firstGroups(html) != nil,
            imgTags: imgTag.allMatches(html).count,
            cdnHits: cdnUrlPattern.allMatches(html).count,
            watermarkHits: watermarkCdnPattern.allMatches(html).count
        )
    }

    /// 采集为空时给出页面结构摘要，用于区分“被风控”与“结构没覆盖”。
    static func diagnose(html: String, baseURL: String) -> String {
        let sizeMB = String(format: "%.1f", Double(html.utf8.count) / 1_048_576)
        let lower = html.lowercased()
        var flags: [String] = []
        if lower.contains("环境异常") || lower.contains("请输入验证码") { flags.append("疑似风控页") }
        if lower.contains("该内容已被发布者删除") { flags.append("内容已删除") }
        if lower.contains("参数错误") && html.count < 20_000 { flags.append("参数错误页") }
        let s = stats(html: html)
        let candidates = extract(html: html, baseURL: baseURL, filterSmall: false, minImageSize: 0)
        var lines: [String] = []
        lines.append("页面 \(sizeMB)MB｜图集标记 \(s.pictureHits)｜干净HTML \(s.hasNoencode ? "有" : "无")")
        lines.append("img标签 \(s.imgTags)｜cdn_url \(s.cdnHits)｜水印块 \(s.watermarkHits)｜候选 \(candidates.count)")
        if !flags.isEmpty { lines.append("提示：" + flags.joined(separator: "、")) }
        for item in candidates.prefix(2) {
            lines.append("样例：" + String(item.prefix(90)))
        }
        return lines.joined(separator: "\n")
    }

    private static func occurrences(of needle: String, in text: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        var count = 0
        var searchRange = text.startIndex..<text.endIndex
        while let found = text.range(of: needle, range: searchRange) {
            count += 1
            searchRange = found.upperBound..<text.endIndex
        }
        return count
    }
}

private extension String {
    subscript(bracket char: Character, after index: String.Index) -> String.Index? {
        guard let found = range(of: String(char), range: index..<endIndex) else { return nil }
        return found.lowerBound
    }
}
