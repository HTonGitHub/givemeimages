import Foundation

/// JS 字符串转义与 HTML 实体的统一还原。
enum TextDecoding {

    /// 还原 \x41、\u4E2D、\n、\/ 这类脚本转义。
    static func unescape(_ value: String) -> String {
        var result = ""
        var index = value.startIndex
        while index < value.endIndex {
            let char = value[index]
            guard char == "\\" else {
                result.append(char)
                index = value.index(after: index)
                continue
            }
            let marker = value.index(after: index)
            guard marker < value.endIndex else {
                result.append(char)
                break
            }
            let next = value[marker]
            switch next {
            case "x", "u":
                let length = next == "x" ? 2 : 4
                let hexStart = value.index(after: marker)
                if let hexEnd = value.index(hexStart, offsetBy: length, limitedBy: value.endIndex) {
                    let hex = String(value[hexStart..<hexEnd])
                    if hex.count == length, let code = UInt32(hex, radix: 16), let scalar = UnicodeScalar(code) {
                        result.append(Character(scalar))
                        index = hexEnd
                        continue
                    }
                }
                result.append(char)
                index = value.index(after: index)
            case "n":
                result.append("\n")
                index = value.index(after: marker)
            case "r":
                result.append("\r")
                index = value.index(after: marker)
            case "t":
                result.append("\t")
                index = value.index(after: marker)
            case "/", "\"", "\\", "'":
                result.append(next)
                index = value.index(after: marker)
            default:
                result.append(char)
                index = value.index(after: index)
            }
        }
        return result
    }

    /// 还原常见 HTML 实体。
    static func entities(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }
}
