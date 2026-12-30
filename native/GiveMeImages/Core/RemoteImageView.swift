import SwiftUI
import UIKit
import ImageIO

/// 带内存 + 磁盘缓存的图片加载器，按需降采样，避免大图占满内存。
@MainActor
final class RemoteImageStore {
    static let shared = RemoteImageStore()

    private let memory = NSCache<NSString, UIImage>()
    private let fileManager = FileManager.default

    private lazy var cacheDirectory: URL = {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("RemoteImages", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private init() {
        memory.countLimit = 120
    }

    func image(for url: String, maxPixel: CGFloat) async -> UIImage? {
        let key = cacheKey(url, maxPixel)
        if let cached = memory.object(forKey: key as NSString) { return cached }

        let diskURL = cacheDirectory.appendingPathComponent(key)
        var data: Data?
        if let diskData = try? Data(contentsOf: diskURL) {
            data = diskData
        } else if let downloaded = try? await HttpClient.imageData(url) {
            data = downloaded
            try? downloaded.write(to: diskURL, options: .atomic)
        }

        guard let data else { return nil }
        guard let image = await Self.downsample(data, maxPixel: maxPixel) else { return nil }
        memory.setObject(image, forKey: key as NSString)
        return image
    }

    private func cacheKey(_ url: String, _ maxPixel: CGFloat) -> String {
        let raw = "\(url)|\(Int(maxPixel))"
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in raw.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }

    private static func downsample(_ data: Data, maxPixel: CGFloat) async -> UIImage? {
        await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: max(maxPixel, 64)
            ]
            guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }
            return UIImage(cgImage: cgImage)
        }.value
    }
}

struct RemoteImageView: View {
    let url: String
    var maxPixel: CGFloat = 1200
    var fit = false
    var onAspect: ((CGFloat) -> Void)? = nil

    @State private var image: UIImage?
    @State private var failed = false
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.isDark ? Color(rgb: 0x3A3A3A) : Color(rgb: 0xEDEDF0)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fit ? .fit : .fill)
            } else if failed {
                Image(systemName: "photo")
                    .font(.system(size: 22))
                    .foregroundStyle(theme.textSecondary)
            } else {
                ProgressView()
                    .tint(theme.textSecondary)
            }
        }
        .clipped()
        .task(id: url) {
            failed = false
            let loaded = await RemoteImageStore.shared.image(for: url, maxPixel: maxPixel)
            image = loaded
            failed = loaded == nil
            if let loaded, loaded.size.height > 0 {
                onAspect?(loaded.size.width / loaded.size.height)
            }
        }
    }
}
