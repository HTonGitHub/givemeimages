import SwiftUI
import UIKit

/// 自定义背景：保存一张图片到沙盒，按屏幕比例居中填充，并叠加可调透明度的遮罩。
final class BackgroundStore: ObservableObject {
    static let shared = BackgroundStore()

    @Published private(set) var image: UIImage?

    private let fileURL: URL

    private init() {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = base.appendingPathComponent("background.jpg")
        if let data = try? Data(contentsOf: fileURL) {
            image = UIImage(data: data)
        }
    }

    func save(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.9) else { return }
        try? data.write(to: fileURL, options: .atomic)
        self.image = image
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
        image = nil
    }
}

/// 全屏背景：无自定义图片时使用主题底色。
struct AppBackground: View {
    @EnvironmentObject private var prefs: Prefs
    @EnvironmentObject private var backgrounds: BackgroundStore
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.background
            if prefs.backgroundEnabled, let image = backgrounds.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipped()
                theme.background.opacity(Double(prefs.backgroundMask) / 100.0)
            }
        }
        .ignoresSafeArea()
    }
}
