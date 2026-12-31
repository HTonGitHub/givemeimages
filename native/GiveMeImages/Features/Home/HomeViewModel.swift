import SwiftUI
import UIKit

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var linkText = ""
    @Published var preview: LinkPreview?
    @Published var previewSourceName = ""
    @Published var isPreviewing = false
    @Published var isCollecting = false
    @Published var statusMessage: String?
    @Published var detectedHint = false
    @Published var items: [ImageItem] = []

    var onCollected: (() -> Void)?

    private var previewTask: Task<Void, Never>?
    private var crawlTask: Task<Void, Never>?
    private var lastClipboardLink: String?

    private static let formatPattern = RegexPattern(#"[?&]wx_fmt=([^&]+)"#)

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<9: return "早上好"
        case 9..<12: return "上午好"
        case 12..<18: return "下午好"
        default: return "晚上好"
        }
    }

    /// 输入框里是否已有可识别的链接，用于标题与提示切换。
    var hasLink: Bool {
        LinkCleaner.supportedURL(in: linkText) != nil
            || LinkCleaner.normalizeCrawlURL(linkText) != nil
    }

    // MARK: - 剪贴板

    /// iOS 读取剪贴板会弹一次系统“允许粘贴”提示，因此只在前台首次进入时读一次。
    func detectClipboardOnForeground() {
        guard Prefs.shared.autoCrawlFromClipboard else { return }
        guard UIPasteboard.general.hasStrings else { return }
        guard let text = UIPasteboard.general.string, !text.isEmpty else { return }
        guard let link = LinkCleaner.supportedURL(in: text), link != lastClipboardLink else { return }
        lastClipboardLink = link
        linkText = link
        detectedHint = true
        loadPreview(for: link)
    }

    func pasteFromClipboard() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else { return }
        linkText = text
        detectedHint = false
        if let link = LinkCleaner.normalizeCrawlURL(text) {
            loadPreview(for: link)
        }
    }

    // MARK: - 预览

    func loadPreview(for url: String) {
        previewTask?.cancel()
        preview = nil
        previewSourceName = sourceName(for: url)
        isPreviewing = true
        previewTask = Task { [weak self] in
            let result = try? await LinkPreviewLoader.load(url)
            guard !Task.isCancelled, let self else { return }
            if let result {
                self.preview = result
                if !result.sourceName.isEmpty {
                    self.previewSourceName = result.sourceName
                }
            }
            self.isPreviewing = false
        }
    }

    private func sourceName(for url: String) -> String {
        if HttpClient.isXiaohongshu(url) { return "小红书" }
        if url.lowercased().contains("weixin.qq.com") { return "微信公众号" }
        return URLComponents(string: url)?.host ?? ""
    }

    // MARK: - 采集

    func startCrawl() {
        guard !isCollecting else { return }
        guard let url = LinkCleaner.normalizeCrawlURL(linkText) else {
            statusMessage = "请输入有效的 http(s) 链接"
            return
        }
        performCrawl(url: url)
    }

    func collect(sharedLink: String) {
        linkText = sharedLink
        guard let url = LinkCleaner.normalizeCrawlURL(sharedLink) else {
            statusMessage = "请输入有效的 http(s) 链接"
            return
        }
        loadPreview(for: url)
        performCrawl(url: url)
    }

    private func performCrawl(url: String) {
        crawlTask?.cancel()
        previewTask?.cancel()
        isPreviewing = false
        detectedHint = false
        isCollecting = true
        statusMessage = "正在努力收集图片..."
        items = []

        let filterSmall = Prefs.shared.filterSmall
        let minImageSize = Prefs.shared.minImageSize
        let filterGif = Prefs.shared.filterGif
        let input = linkText

        crawlTask = Task { [weak self] in
            var log = CrawlLog(input: input, requestURL: url)
            do {
                let first = try await HttpClient.fetch(url)
                log.finalURL = first.finalURL
                log.status = first.status
                log.contentType = first.contentType
                log.bytes = first.bytes

                var outcome = await Self.parseOffMain(
                    first.text,
                    base: first.finalURL,
                    filterSmall: filterSmall,
                    minImageSize: minImageSize
                )

                // 短链 / 重定向后拿到的是中间页时，用最终地址再请求一次
                if outcome.urls.isEmpty, first.finalURL != url,
                   let second = try? await HttpClient.fetch(first.finalURL) {
                    let retry = await Self.parseOffMain(
                        second.text,
                        base: second.finalURL,
                        filterSmall: filterSmall,
                        minImageSize: minImageSize
                    )
                    if !retry.urls.isEmpty {
                        outcome = retry
                        outcome.branch += "（重定向重试命中）"
                        log.finalURL = second.finalURL
                        log.bytes = second.bytes
                    }
                }

                // 有些短链返回的是 JS / meta refresh 跳转页，HTTP 层跟不到
                if outcome.urls.isEmpty,
                   let target = Self.redirectTarget(in: first.text),
                   target != first.finalURL,
                   let hop = try? await HttpClient.fetch(target) {
                    let jumped = await Self.parseOffMain(
                        hop.text,
                        base: hop.finalURL,
                        filterSmall: filterSmall,
                        minImageSize: minImageSize
                    )
                    if !jumped.urls.isEmpty {
                        outcome = jumped
                        outcome.branch += "（跳转页命中）"
                        log.finalURL = hop.finalURL
                        log.bytes = hop.bytes
                    }
                }

                // 小红书的分享链带 app_platform / track_code 等参数时只会返回降级壳页（约 60KB），
                // 去掉跟踪参数只保留 xsec_token 后才是带 imageList 的真实笔记页
                if outcome.urls.isEmpty, HttpClient.isXiaohongshu(first.finalURL) {
                    let clean = Self.cleanXhsURL(first.finalURL) ?? first.finalURL
                    if clean != first.finalURL, let cleanFetch = try? await HttpClient.fetch(clean) {
                        let retry = await Self.parseOffMain(
                            cleanFetch.text,
                            base: cleanFetch.finalURL,
                            filterSmall: filterSmall,
                            minImageSize: minImageSize
                        )
                        if !retry.urls.isEmpty {
                            outcome = retry
                            outcome.branch += "（清理分享参数命中）"
                            log.bytes = cleanFetch.bytes
                        }
                    }
                    if outcome.urls.isEmpty,
                       let desktop = try? await HttpClient.fetch(clean, userAgent: HttpClient.uaDesktop) {
                        let retry = await Self.parseOffMain(
                            desktop.text,
                            base: desktop.finalURL,
                            filterSmall: filterSmall,
                            minImageSize: minImageSize
                        )
                        if !retry.urls.isEmpty {
                            outcome = retry
                            outcome.branch += "（桌面UA命中）"
                            log.bytes = desktop.bytes
                        }
                    }
                }

                guard !Task.isCancelled, let self else { return }

                var seen = Set<String>()
                var collected: [ImageItem] = []
                for imageURL in outcome.urls {
                    let format: String
                    if let groups = Self.formatPattern.firstGroups(imageURL), groups.count > 1 {
                        format = groups[1].lowercased()
                    } else {
                        let path = imageURL.split(separator: "?").first.map(String.init) ?? ""
                        format = path.split(separator: ".").last.map { String($0).lowercased() } ?? ""
                    }
                    if filterGif, format == "gif" { continue }
                    guard seen.insert(imageURL).inserted else { continue }
                    collected.append(ImageItem(id: collected.count, url: imageURL, aspect: nil))
                }

                log.branch = outcome.branch
                log.pictureHits = outcome.stats.pictureHits
                log.hasNoencode = outcome.stats.hasNoencode
                log.imgTags = outcome.stats.imgTags
                log.cdnHits = outcome.stats.cdnHits
                log.candidates = outcome.urls.count
                log.samples = Array(outcome.urls.prefix(3))
                DiagnosticsStore.shared.add(log)

                self.isCollecting = false
                if collected.isEmpty {
                    self.statusMessage = "未采集到无水印原图\n" + outcome.diagnostic
                } else {
                    self.items = collected
                    self.statusMessage = "收集到了 \(collected.count) 张图片！"
                    self.detectedHint = false
                    self.onCollected?()
                }
            } catch {
                guard !Task.isCancelled, let self else { return }
                log.branch = "请求失败"
                log.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                DiagnosticsStore.shared.add(log)
                self.isCollecting = false
                self.statusMessage = "收集失败：" + (log.error ?? "")
            }
        }
    }

    /// 解析在后台线程完成：页面常有数 MB，正则不能跑在主线程。
    nonisolated private static func parseOffMain(
        _ html: String,
        base: String,
        filterSmall: Bool,
        minImageSize: Int
    ) async -> ParseOutcome {
        await Task.detached(priority: .userInitiated) {
            let urls = ImageParser.extract(
                html: html,
                baseURL: base,
                filterSmall: filterSmall,
                minImageSize: minImageSize
            )
            let stats = ImageParser.stats(html: html)
            let lowerBase = base.lowercased()
            let branch: String
            if lowerBase.contains("xiaohongshu") || lowerBase.contains("xhslink") {
                branch = urls.isEmpty ? "小红书未命中" : "小红书原图"
            } else if stats.pictureHits > 0 && !urls.isEmpty {
                branch = "贴图号图集"
            } else if stats.hasNoencode && !urls.isEmpty {
                branch = "干净HTML"
            } else if !urls.isEmpty {
                branch = "兜底HTML"
            } else {
                branch = "未命中"
            }
            return ParseOutcome(
                urls: urls,
                branch: branch,
                stats: stats,
                diagnostic: urls.isEmpty ? ImageParser.diagnose(html: html, baseURL: base) : ""
            )
        }.value
    }

    func cancelCrawl() {
        crawlTask?.cancel()
        crawlTask = nil
        isCollecting = false
    }

    /// 小红书笔记地址清洗：只保留笔记 id 与 xsec_token，去掉分享跟踪参数。
    nonisolated private static func cleanXhsURL(_ raw: String) -> String? {
        guard var components = URLComponents(string: raw) else { return nil }
        let parts = components.path.split(separator: "/").map(String.init)
        guard parts.count >= 3, let id = parts.last, !id.isEmpty, id.count > 10 else { return nil }
        components.host = "www.xiaohongshu.com"
        components.path = "/discovery/item/\(id)"
        let keep = (components.queryItems ?? []).filter {
            $0.name == "xsec_token" || $0.name == "xsec_source"
        }
        components.queryItems = keep.isEmpty ? nil : keep
        return components.url?.absoluteString
    }

    /// 从 meta refresh 或 location 跳转里取出真实地址（HTTP 层跟不到这种跳转）。
    nonisolated private static func redirectTarget(in html: String) -> String? {
        let patterns = [
            #"<meta[^>]+http-equiv\s*=\s*[\"']?refresh[\"']?[^>]*content\s*=\s*[\"'][^\"']*url\s*=\s*([^\"'>\s]+)"#,
            #"location\.(?:replace|assign|href)\s*=?\s*\(?\s*[\"']([^\"']+)[\"']"#
        ]
        for pattern in patterns {
            if let groups = RegexPattern(pattern).firstGroups(html), groups.count > 1 {
                let value = groups[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty, value.hasPrefix("http") { return value }
            }
        }
        return nil
    }
}

/// 一次解析结果的摘要，供采集流程与自查日志共用。
struct ParseOutcome {
    var urls: [String]
    var branch: String
    var stats: ImageParser.PageStats
    var diagnostic: String
}
