import Foundation

/// 对 NSRegularExpression 的轻量包装，统一返回分组数组。
struct RegexPattern {
    private let regex: NSRegularExpression

    init(_ pattern: String, ignoreCase: Bool = true, dotAll: Bool = true) {
        var options: NSRegularExpression.Options = []
        if ignoreCase { options.insert(.caseInsensitive) }
        if dotAll { options.insert(.dotMatchesLineSeparators) }
        if let compiled = try? NSRegularExpression(pattern: pattern, options: options) {
            regex = compiled
        } else {
            regex = try! NSRegularExpression(pattern: "(?!)", options: [])
        }
    }

    func firstGroups(_ text: String) -> [String]? {
        allMatches(text).first?.groups
    }

    func allGroups(_ text: String) -> [[String]] {
        allMatches(text).map { $0.groups }
    }

    func isMatch(_ text: String) -> Bool {
        firstGroups(text) != nil
    }

    func replacing(_ text: String, template: String) -> String {
        let ns = text as NSString
        return regex.stringByReplacingMatches(
            in: text,
            options: [],
            range: NSRange(location: 0, length: ns.length),
            withTemplate: template
        )
    }

    func allMatches(_ text: String) -> [(range: Range<String.Index>, groups: [String])] {
        let ns = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        return matches.compactMap { match in
            guard let fullRange = Range(match.range, in: text) else { return nil }
            let groups: [String] = (0..<match.numberOfRanges).map { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
            return (fullRange, groups)
        }
    }
}
