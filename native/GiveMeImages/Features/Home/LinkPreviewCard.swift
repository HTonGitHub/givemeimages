import SwiftUI

/// 链接预览卡：读取期间保留底部来源图标与来源名称。
struct LinkPreviewCard: View {
    let preview: LinkPreview?
    let sourceName: String
    let isLoading: Bool

    @Environment(\.theme) private var theme

    private var titleText: String {
        if let preview, !preview.title.isEmpty { return preview.title }
        return isLoading ? "正在读取链接内容…" : "链接内容"
    }

    private var descriptionText: String {
        guard let preview else { return " " }
        return preview.description.isEmpty ? " " : preview.description
    }

    private var sourceIcon: String {
        if let preview, preview.isXiaohongshu { return "book.closed.fill" }
        if sourceName.contains("微信") { return "message.fill" }
        return "globe"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                thumbnail
                VStack(alignment: .leading, spacing: 5) {
                    Text(titleText)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(descriptionText)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            HStack(spacing: 6) {
                Image(systemName: sourceIcon)
                    .font(.system(size: 11, weight: .semibold))
                Text(sourceName.isEmpty ? "未知来源" : sourceName)
                    .font(.system(size: 12, weight: .medium))
                Spacer(minLength: 0)
                if isLoading {
                    ProgressView()
                        .scaleEffect(0.7)
                }
            }
            .foregroundStyle(theme.textSecondary)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(theme.divider, lineWidth: 1)
        )
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme.isDark ? Color(rgb: 0x454545) : Color(rgb: 0xEFEFF2))
            if let url = preview?.thumbnailURL, !url.isEmpty {
                RemoteImageView(url: url, maxPixel: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 20))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .frame(width: 68, height: 68)
    }
}
