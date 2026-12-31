import SwiftUI
import PhotosUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var prefs: Prefs
    @EnvironmentObject private var backgrounds: BackgroundStore
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItem: PhotosPickerItem?
    @State private var backgroundError: String?
    @State private var showDiagnostics = false
    @State private var cropSource: CropSource?
    @State private var backOffset: CGFloat = 0
    @ObservedObject private var diagnostics = DiagnosticsStore.shared

    private var colorSlots: [UInt32] {
        var hexes: [UInt32] = []
        var seen = Set<UInt32>()
        for color in prefs.recentThemeColors where !seen.contains(color) {
            hexes.append(color)
            seen.insert(color)
        }
        for accent in ThemeCatalog.accents.prefix(11) where !seen.contains(accent.hex) {
            hexes.append(accent.hex)
            seen.insert(accent.hex)
        }
        return Array(hexes.prefix(11))
    }

    var body: some View {
        VStack(spacing: 0) {
                header

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        nightCard
                        colorCard
                        backgroundCard
                        filterCard
                        diagnosticsCard
                        aboutCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
                }
            }
        .background(AppBackground())
        .offset(x: backOffset)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task { await applyBackground(from: item) }
        }
        .sheet(isPresented: $showDiagnostics) {
            diagnosticsSheet
        }
        .fullScreenCover(item: $cropSource) { source in
            BackgroundCropView(
                image: source.image,
                onCancel: { cropSource = nil },
                onDone: { commitBackground($0) }
            )
        }
        .overlay(alignment: .leading) {
            // 左边缘右滑返回：页面跟手位移，松手按位移/速度决定回位或退出
            Color.clear
                .frame(width: 24)
                .contentShape(Rectangle())
                .gesture(backSwipe)
        }
    }

    private var backSwipe: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                backOffset = max(0, value.translation.width)
            }
            .onEnded { value in
                let width = UIScreen.main.bounds.width
                let shouldClose = backOffset > width * 0.32
                    || value.predictedEndTranslation.width > width * 0.6
                if shouldClose {
                    withAnimation(.easeOut(duration: 0.2)) { backOffset = width }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { dismiss() }
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                        backOffset = 0
                    }
                }
            }
    }

    private var diagnosticsSheet: some View {
        NavigationView {
            ScrollView {
                Text(diagnostics.exportText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("采集日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { showDiagnostics = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("复制") { diagnostics.copyToPasteboard() }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .frame(width: 40, height: 40)
            }

            Text("设置")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(theme.textPrimary)

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var nightCard: some View {
        card {
            row(title: "夜间模式") {
                Toggle("", isOn: $prefs.nightMode)
                    .labelsHidden()
                    .tint(theme.accent)
            }
            Text("iOS 上切换即时生效，无需重启。")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private var colorCard: some View {
        card {
            Text("主题色")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 6), spacing: 14) {
                ForEach(colorSlots, id: \.self) { hex in
                    dot(hex: hex)
                }
                ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 34, height: 34)
                    .accessibilityLabel("自定义主题色")
            }

            Text("最近使用的颜色排在最前，最多 11 个；后面的颜色会被逐个顶掉。")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private func dot(hex: UInt32) -> some View {
        let isActive = prefs.accentColor == hex
        return Button {
            selectColor(hex)
        } label: {
            Circle()
                .fill(Color(rgb: hex))
                .frame(width: 34, height: 34)
                .overlay {
                    Circle()
                        .stroke(isActive ? theme.textPrimary : Color.black.opacity(0.08), lineWidth: isActive ? 2 : 1)
                }
        }
        .buttonStyle(.plain)
    }

    private var backgroundCard: some View {
        card {
            Text("自定义背景")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            Text("按手机屏幕比例居中缩放裁剪")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: 12) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text("选择图片")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(Capsule().fill(theme.accentSoft))
                }

                Button {
                    backgrounds.clear()
                    prefs.backgroundEnabled = false
                } label: {
                    Text("回到默认")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(Capsule().fill(theme.divider))
                }
            }

            HStack(spacing: 12) {
                Text("背景透明度")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                Slider(value: backgroundMaskBinding, in: 10...90, step: 1)
                    .tint(theme.accent)
                Text("\(prefs.backgroundMask)%")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 42, alignment: .trailing)
            }
            .disabled(!prefs.backgroundEnabled)

            Toggle(isOn: $prefs.backgroundEnabled) {
                Text("启用自定义背景")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
            }
            .tint(theme.accent)

            if let backgroundError {
                Text(backgroundError)
                    .font(.system(size: 11))
                    .foregroundStyle(Color(rgb: 0xE5484D))
            }
        }
    }

    private var filterCard: some View {
        card {
            row(title: "过滤 GIF 动图") {
                Toggle("", isOn: $prefs.filterGif)
                    .labelsHidden()
                    .tint(theme.accent)
            }
            row(title: "过滤小图（头像/Logo/二维码）") {
                Toggle("", isOn: $prefs.filterSmall)
                    .labelsHidden()
                    .tint(theme.accent)
            }
            row(title: "自动识别剪贴板中的新链接") {
                Toggle("", isOn: $prefs.autoCrawlFromClipboard)
                    .labelsHidden()
                    .tint(theme.accent)
            }
            Text("关闭自动识别后，点“粘贴”仍可手动带入剪贴板内容。")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private var diagnosticsCard: some View {
        card {
            Text("采集自查")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Text("解析失败时把这里的记录发给我，能直接定位是风控页、结构未覆盖还是请求失败。")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            HStack(spacing: 10) {
                Button {
                    showDiagnostics = true
                } label: {
                    Text("查看日志（\(diagnostics.logs.count)）")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(theme.accentSoft))
                }
                Button {
                    diagnostics.copyToPasteboard()
                } label: {
                    Text("复制全部")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(theme.accentSoft))
                }
                .disabled(diagnostics.logs.isEmpty)
            }
        }
    }

    private var aboutCard: some View {
        card {
            Text("关于")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Text("这一版先做给老婆试用，存图万岁！")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(theme.surface)
            )
    }

    private func row<Content: View>(title: String, @ViewBuilder trailing: () -> Content) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(theme.textPrimary)
            Spacer()
            trailing()
        }
    }

    private var backgroundMaskBinding: Binding<Double> {
        Binding(
            get: { Double(prefs.backgroundMask) },
            set: { prefs.backgroundMask = Int($0.rounded()) }
        )
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { Color(rgb: prefs.accentColor) },
            set: { newValue in
                guard let hex = newValue.rgbHex else { return }
                prefs.customThemeColor = hex
                prefs.addRecentThemeColor(hex)
            }
        )
    }

    private func selectColor(_ hex: UInt32) {
        if let index = ThemeCatalog.accents.firstIndex(where: { $0.hex == hex }) {
            prefs.customThemeColor = nil
            prefs.themeColorIndex = index
        } else {
            prefs.customThemeColor = hex
        }
        prefs.addRecentThemeColor(hex)
    }

    private func applyBackground(from item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else {
            backgroundError = "图片读取失败，请换一张试试"
            return
        }
        cropSource = CropSource(image: image)
        backgroundError = nil
    }

    private func commitBackground(_ image: UIImage) {
        backgrounds.save(image)
        prefs.backgroundEnabled = true
        cropSource = nil
    }
}

struct CropSource: Identifiable {
    let id = UUID()
    let image: UIImage
}

extension UIImage {
    /// 按目标比例居中缩放裁剪。
    func centerCropped(to size: CGSize) -> UIImage {
        guard size.width > 0, size.height > 0 else { return self }
        let scale = max(size.width / self.size.width, size.height / self.size.height)
        let drawSize = CGSize(width: self.size.width * scale, height: self.size.height * scale)
        let origin = CGPoint(
            x: (size.width - drawSize.width) / 2,
            y: (size.height - drawSize.height) / 2
        )
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            draw(in: CGRect(origin: origin, size: drawSize))
        }
    }
}
