import Foundation

/// 原始 HTML 请求，UA 与 Referer 规则与 Android 版一致。
enum HttpClient {
    static let uaDesktop = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
        "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
    static let uaMobile = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) " +
        "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    static let refererWechat = "https://mp.weixin.qq.com/"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 45
        config.httpShouldSetCookies = true
        return URLSession(configuration: config)
    }()

    private static let imageSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        return URLSession(configuration: config)
    }()

    static func isXiaohongshu(_ url: String) -> Bool {
        guard let host = URLComponents(string: url)?.host?.lowercased() else { return false }
        return host == "xiaohongshu.com" || host.hasSuffix(".xiaohongshu.com")
            || host == "xhslink.com" || host.hasSuffix(".xhslink.com")
    }

    static func data(from urlString: String, referer: String? = nil) async throws -> Data {
        guard let url = URL(string: urlString) else { throw CrawlError.invalidURL }
        var request = URLRequest(url: url)
        request.setValue(isXiaohongshu(urlString) ? uaMobile : uaDesktop, forHTTPHeaderField: "User-Agent")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CrawlError.http(http.statusCode)
        }
        return data
    }

    static func text(from urlString: String, referer: String? = nil) async throws -> String {
        decode(try await data(from: urlString, referer: referer))
    }

    /// 带完整元信息的请求：用于自查日志（最终地址、状态码、类型、字节数）。
    struct FetchResult {
        let text: String
        let finalURL: String
        let status: Int
        let contentType: String?
        let bytes: Int
    }

    static func fetch(_ urlString: String, referer: String? = nil, userAgent: String? = nil) async throws -> FetchResult {
        guard let url = URL(string: urlString) else { throw CrawlError.invalidURL }
        var request = URLRequest(url: url)
        request.setValue(
            userAgent ?? (isXiaohongshu(urlString) ? uaMobile : uaDesktop),
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        let (data, response) = try await session.data(for: request)
        let http = response as? HTTPURLResponse
        if let http, !(200...299).contains(http.statusCode) {
            throw CrawlError.http(http.statusCode)
        }
        return FetchResult(
            text: decode(data),
            finalURL: response.url?.absoluteString ?? urlString,
            status: http?.statusCode ?? 200,
            contentType: http?.value(forHTTPHeaderField: "Content-Type"),
            bytes: data.count
        )
    }

    static func imageData(_ urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else { throw CrawlError.invalidURL }
        var request = URLRequest(url: url)
        let isXhsImage = isXiaohongshu(urlString) || urlString.contains("xhscdn")
        request.setValue(isXhsImage ? uaMobile : uaDesktop, forHTTPHeaderField: "User-Agent")
        if urlString.contains("qpic.cn") || urlString.contains("mmbiz") {
            request.setValue(refererWechat, forHTTPHeaderField: "Referer")
        } else if isXhsImage {
            request.setValue("https://www.xiaohongshu.com/", forHTTPHeaderField: "Referer")
        }
        let (data, response) = try await imageSession.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CrawlError.http(http.statusCode)
        }
        return data
    }

    /// 依次尝试 UTF-8 / GB18030，最后退化为 UTF-8 宽松解码。
    static func decode(_ data: Data) -> String {
        if let text = String(data: data, encoding: .utf8) { return text }
        let gbRaw = CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
        if let text = String(data: data, encoding: String.Encoding(rawValue: gbRaw)) { return text }
        return String(decoding: data, as: UTF8.self)
    }
}

enum CrawlError: LocalizedError {
    case invalidURL
    case http(Int)
    case noImages

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "请输入有效的 http(s) 链接"
        case .http(let code): return "网络请求失败（HTTP \(code)）"
        case .noImages: return "未采集到无水印原图，请更换链接重试"
        }
    }
}
