import Foundation
import Photos
import UIKit

/// 下载网络图片并写入系统相册。
enum PhotoSaver {

    static func saveAll(_ urls: [String]) async -> (success: Int, failed: Int) {
        guard !urls.isEmpty else { return (0, 0) }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return (0, urls.count)
        }

        var success = 0
        var failed = 0
        var iterator = urls.makeIterator()

        await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<min(4, urls.count) {
                if let url = iterator.next() {
                    group.addTask { await saveOne(url) }
                }
            }
            while let ok = await group.next() {
                if ok { success += 1 } else { failed += 1 }
                if let url = iterator.next() {
                    group.addTask { await saveOne(url) }
                }
            }
        }
        return (success, failed)
    }

    private static func saveOne(_ url: String) async -> Bool {
        do {
            let data = try await HttpClient.imageData(url)
            guard let image = UIImage(data: data) else { return false }
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            return true
        } catch {
            return false
        }
    }
}
