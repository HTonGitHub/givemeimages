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

        crawlTask = Task { [weak self] in
            do {
                let html = try await HttpClient.text(from: url)
                guard !Task.isCancelled else { return }
                // 公众号页面常有数 MB，正则解析必须离开主线程，否则首页动画会卡住
                let parsed = await Task.detached(priority: .userInitiated) {
                    () -> (urls: [String], diagnostic: String) in
                    let urls = ImageParser.extract(
                        html: html,
                        baseURL: url,
                        filterSmall: filterSmall,
                        minImageSize: minImageSize
                    )
                    let diagnostic = urls.isEmpty ? ImageParser.diagnose(html: html, baseURL: url) : ""
                    return (urls, diagnostic)
                }.value
                guard !Task.isCancelled, let self else { return }
                var seen = Set<String>()
                var collected: [ImageItem] = []
                for imageURL in parsed.urls {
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
                self.isCollecting = false
                if collected.isEmpty {
                    self.statusMessage = "未采集到无水印原图\n" + parsed.diagnostic
                } else {
                    self.items = collected
                    self.statusMessage = "收集到了 \(collected.count) 张图片！"
                    self.detectedHint = false
                    self.onCollected?()
                }
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.isCollecting = false
                let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.statusMessage = "收集失败：" + reason
            }
        }
    }

    func cancelCrawl() {
        crawlTask?.cancel()
        crawlTask = nil
        isCollecting = false
    }
}
