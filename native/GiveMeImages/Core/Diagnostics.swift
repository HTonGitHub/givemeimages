import SwiftUI
import UIKit

/// 一次采集的完整链路记录，用于定位"为什么这个链接爬不下来"。
struct CrawlLog: Identifiable {
    let id = UUID()
    let date = Date()
    let input: String
    let requestURL: String
    var finalURL: String?
    var status: Int?
    var contentType: String?
    var bytes: Int?
    var branch: String = "未开始"
    var pictureHits: Int = 0
    var hasNoencode: Bool = false
    var imgTags: Int = 0
    var cdnHits: Int = 0
    var candidates: Int = 0
    var samples: [String] = []
    var error: String?

    var summary: String {
        let time = Self.formatter.string(from: date)
        var lines: [String] = ["[\(time)] \(branch)"]
        lines.append("请求: \(requestURL)")
        if let finalURL, finalURL != requestURL {
            lines.append("最终: \(finalURL)")
        }
        var meta: [String] = []
        if let status { meta.append("HTTP \(status)") }
        if let contentType { meta.append(contentType) }
        if let bytes { meta.append("\(bytes) B") }
        if !meta.isEmpty { lines.append(meta.joined(separator: " · ")) }
        lines.append("结构: 图集标记 \(pictureHits) · 干净HTML \(hasNoencode ? "有" : "无") · img \(imgTags) · cdn_url \(cdnHits)")
        lines.append("候选: \(candidates)")
        for sample in samples.prefix(3) {
            lines.append("样例: \(String(sample.prefix(120)))")
        }
        if let error { lines.append("错误: \(error)") }
        return lines.joined(separator: "\n")
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss"
        return f
    }()
}

final class DiagnosticsStore: ObservableObject {
    static let shared = DiagnosticsStore()

    @Published private(set) var logs: [CrawlLog] = []

    func add(_ log: CrawlLog) {
        logs.insert(log, at: 0)
        if logs.count > 25 {
            logs.removeLast(logs.count - 25)
        }
    }

    func clear() {
        logs.removeAll()
    }

    var exportText: String {
        guard !logs.isEmpty else { return "暂无采集记录" }
        return logs
            .map { $0.summary }
            .enumerated()
            .map { "#\($0.offset + 1)\n\($0.element)" }
            .joined(separator: "\n\n")
    }

    func copyToPasteboard() {
        UIPasteboard.general.string = exportText
    }
}
