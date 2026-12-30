import Foundation

/// 链接识别与清洗：输入框保留原文，只在采集前统一提取真实地址。
enum LinkCleaner {
    private static let wechatPattern = RegexPattern(#"https?://(mp\.weixin\.qq\.com|weixin\.qq\.com)/[^\s"'<>]+"#)
    private static let xhsPattern = RegexPattern(#"https?://(?:[\w-]+\.)*(?:xiaohongshu|xhslink)\.com/[^\s"'<>`]+"#)
    private static let candidatePattern = RegexPattern(#"https?://[A-Za-z0-9\-._~:/?#\[\]@!$&()*+,;=%]+"#)

    /// 从分享文本中提取第一个微信或小红书链接。
    static func supportedURL(in text: String) -> String? {
        findSupported(text) ?? findSupported(compact(text))
    }

    /// 任意采集入口都先执行：从混合文本中提取可用的 HTTP(S) 地址。
    static func normalizeCrawlURL(_ text: String) -> String? {
        findNetwork(text) ?? findNetwork(compact(text))
    }

    private static func findSupported(_ text: String) -> String? {
        candidates(text).first { wechatPattern.isMatch($0) || xhsPattern.isMatch($0) }
    }

    private static func findNetwork(_ text: String) -> String? {
        candidates(text).first { candidate in
            guard let components = URLComponents(string: candidate) else { return false }
            let scheme = components.scheme?.lowercased() ?? ""
            return (scheme == "http" || scheme == "https") && !(components.host ?? "").isEmpty
        }
    }

    private static func candidates(_ text: String) -> [String] {
        let trailing: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "}"]
        return candidatePattern.allGroups(text).compactMap { groups -> String? in
            guard let raw = groups.first else { return nil }
            var value = raw
            while let last = value.last, trailing.contains(last) {
                value.removeLast()
            }
            return value.isEmpty ? nil : value
        }
    }

    private static func compact(_ text: String) -> String {
        String(text.filter { !$0.isWhitespace && $0 != "\u{3000}" })
    }
}
