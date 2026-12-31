import SwiftUI

/// 链接预览卡：读取期间保留底部来源图标与来源名称。
struct LinkPreviewCard: View {
    let preview: LinkPreview?
    let sourceName: String
    let isLoading: Bool

    @Environment(\.theme) private var theme

    private var titleText: String {
        if let preview, !preview.title.isEmpty,
           preview.title != sourceName,
           preview.title != "小红书",
           preview.title != "微信公众号" {
            return preview.title
        }
        if let preview, !preview.description.isEmpty {
            return String(preview.description.prefix(40))
        }
        return isLoading ? "正在读取链接内容…" : "已识别链接"
    }

    private var descriptionText: String? {
        guard let preview, !preview.description.isEmpty else { return nil }
        return preview.description
    }

    private var sourceIcon: String {
        if let preview, preview.isXiaohongshu { return "book.closed.fill" }
        if sourceName.contains("微信") { return "message.fill" }
        return "globe"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            thumbnail

            VStack(alignment: .leading, spacing: 4) {
                Text(titleText)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if let descriptionText {
                    Text(descriptionText)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .multilineTextAlignment(.leading)
                }

                HStack(spacing: 5) {
                    Image(systemName: sourceIcon)
                        .font(.system(size: 10, weight: .semibold))
                    Text(sourceName.isEmpty ? "未知来源" : sourceName)
                        .font(.system(size: 11, weight: .medium))
                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.6)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(theme.textSecondary)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(theme.divider, lineWidth: 1)
        )
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.isDark ? Color(rgb: 0x454545) : Color(rgb: 0xEFEFF2))
            if let url = preview?.thumbnailURL, !url.isEmpty {
                RemoteImageView(url: url, maxPixel: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 18))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .frame(width: 56, height: 56)
    }
}
