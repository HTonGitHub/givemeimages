import SwiftUI
import UIKit

/// 首页与图片页是同一个场景的两个状态：
/// 起始态标题居中、输入框与按钮在下方；激活态收进顶栏、下方出现瀑布流。
/// 形变曲线按 Android 端 main_scene.xml 的关键帧还原（400ms easeInOut，
/// 标题类元素在 32% 帧淡出，按钮走弧线，顶栏落位前有 −4/−6/−8pt 阻尼回弹）。
struct MainSceneView: View {
    @ObservedObject var model: HomeViewModel

    @EnvironmentObject private var prefs: Prefs
    @Environment(\.theme) private var theme

    @State private var progress: CGFloat = 0
    @State private var starTrigger = 0
    @State private var showSettings = false
    @State private var edgeDrag: CGFloat = 0
    @State private var verticalDrag: CGFloat = 0
    @FocusState private var fieldFocused: Bool

    private let morphDuration: Double = 0.4

    var body: some View {
        GeometryReader { proxy in
            let insets = screenInsets
            ZStack(alignment: .topLeading) {
                AppBackground()

                scene(size: proxy.size, insets: insets)

                if progress > 0.99 {
                    edgeBackStrip(size: proxy.size, insets: insets)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .onChange(of: model.isCollecting) { collecting in
            if collecting { setScene(1) }
        }
        .onChange(of: model.items.count) { count in
            if count > 0 { setScene(1) }
        }
        .onChange(of: model.detectedHint) { detected in
            if detected { starTrigger += 1 }
        }
        .onChange(of: model.preview != nil) { hasPreview in
            if hasPreview { starTrigger += 1 }
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(prefs)
                .environment(\.theme, prefs.theme)
        }
    }

    // MARK: - 场景主体

    private func scene(size: CGSize, insets: EdgeInsets) -> some View {
        let top = insets.top
        let bottom = insets.bottom
        let t = progress

        let fieldIdle = CGRect(x: 24, y: size.height * 0.46, width: size.width - 48, height: 60)
        let pasteIdle = CGRect(
            x: (size.width - 224) / 2,
            y: fieldIdle.maxY + 18,
            width: 108,
            height: 48
        )
        let startIdle = CGRect(
            x: pasteIdle.maxX + 12,
            y: pasteIdle.minY,
            width: 104,
            height: 48
        )

        let gearSize: CGFloat = 44
        let gap: CGFloat = 8
        let pasteW: CGFloat = 72
        let startW: CGFloat = 76
        let topBarY = top + 10
        let fieldActive = CGRect(
            x: 16,
            y: topBarY,
            width: size.width - 16 - gap - pasteW - gap - startW - 4 - gearSize - 16,
            height: 48
        )
        let pasteActive = CGRect(
            x: fieldActive.maxX + gap,
            y: topBarY,
            width: pasteW,
            height: 48
        )
        let startActive = CGRect(
            x: pasteActive.maxX + gap,
            y: topBarY,
            width: startW,
            height: 48
        )
        let gearFrame = CGRect(
            x: size.width - 16 - gearSize,
            y: topBarY,
            width: gearSize,
            height: 48
        )

        let fieldFrame = lerp(fieldIdle, fieldActive, t)
            .offsetBy(dx: 0, dy: bounce(t, start: 0.76, amount: -4))
        let pasteFrame = curve(from: pasteIdle, to: pasteActive, t: t, control: CGPoint(x: size.width * 0.72, y: topBarY + size.height * 0.16 - topBarY))
            .offsetBy(dx: 0, dy: bounce(t, start: 0.80, amount: -6))
        let startFrame = curve(from: startIdle, to: startActive, t: t, control: CGPoint(x: size.width * 0.84, y: size.height * 0.20))
            .offsetBy(dx: 0, dy: bounce(t, start: 0.84, amount: -8))

        let idleAlpha = max(0, min(1, 1 - t / 0.32))
        let gridAlpha = max(0, min(1, (t - 0.42) / 0.4))

        return ZStack(alignment: .topLeading) {
            // 图片页内容（瀑布流 + 底部条），首次进入时铺骨架
            VStack(spacing: 0) {
                Color.clear.frame(height: topBarY + 48 + 8)
                ZStack {
                    if model.items.isEmpty {
                        if model.isCollecting {
                            SkeletonGridView()
                        } else {
                            emptyState
                        }
                    } else {
                        GalleryView(items: model.items, embedded: true, bottomInset: bottom)
                    }
                }
                .opacity(gridAlpha)
                .offset(y: (1 - t) * 24)
            }
            .opacity(t > 0.01 ? 1 : 0)
            .allowsHitTesting(t > 0.99)

            // 起始态：标题 / 检测提示 / 预览卡 / 说明
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                titleBlock
                    .padding(.bottom, 18)
                LinkPreviewCard(
                    preview: model.preview,
                    sourceName: model.previewSourceName,
                    isLoading: model.isPreviewing
                )
                .opacity(model.isPreviewing || model.preview != nil ? 1 : 0)
                .padding(.horizontal, 24)
                .padding(.top, 6)
                Spacer(minLength: 0)
            }
            .frame(width: size.width, height: fieldIdle.minY + 6, alignment: .bottom)
            .opacity(idleAlpha)
            .allowsHitTesting(t < 0.5)

            // 形变中的输入框与按钮
            fieldView
                .frame(width: fieldFrame.width, height: fieldFrame.height)
                .offset(x: fieldFrame.minX + edgeDrag, y: fieldFrame.minY)
                .opacity(t > 0.02 ? 1 : 0.001)

            buttonRow(pasteFrame: pasteFrame, startFrame: startFrame)
                .opacity(t > 0.02 ? 1 : 0.001)

            settingsButton
                .frame(width: gearFrame.width, height: gearFrame.height)
                .offset(x: gearFrame.minX + edgeDrag * 0.5, y: gearFrame.minY)

            if let message = model.statusMessage, t > 0.9, model.items.isEmpty, !model.isCollecting {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .padding(14)
                    .frame(maxWidth: size.width - 48, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(theme.fieldFill)
                    )
                    .padding(.horizontal, 24)
                    .offset(y: topBarY + 48 + 24)
            }

            if t < 0.01 {
                verticalSwitchHint(size: size, bottom: bottom)
            }
        }
        // 只在起始态拦截上下滑，图片页的滚动不能被父手势抢走
        .highPriorityGesture(verticalSwipe, including: t < 0.5 ? .all : .subviews)
    }

    // MARK: - 子视图

    private var titleBlock: some View {
        VStack(spacing: 10) {
            ZStack {
                Text(model.detectedHint ? "检测到新链接！" : "\(model.greeting)！想要什么图片？")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .overlay {
                        StarBurstView(trigger: starTrigger)
                            .allowsHitTesting(false)
                    }
            }
            if model.detectedHint, let link = LinkCleaner.supportedURL(in: model.linkText) {
                Text(link)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(theme.fieldFill)
                    )
                Text("点击「开始」获取图片")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.accent)
            } else {
                Text("复制公众号文章链接，回到本应用即可自动采集")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .animation(.easeInOut(duration: 0.22), value: model.detectedHint)
    }

    private var fieldView: some View {
        HStack(spacing: 6) {
            TextField("粘贴或输入文章链接", text: $model.linkText)
                .font(.system(size: 14))
                .foregroundStyle(theme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.go)
                .focused($fieldFocused)
                .onSubmit { beginCrawl() }
        }
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(theme.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(theme.divider, lineWidth: 1)
        )
    }

    private func buttonRow(pasteFrame: CGRect, startFrame: CGRect) -> some View {
        ZStack(alignment: .topLeading) {
            Button {
                fieldFocused = false
                model.pasteFromClipboard()
            } label: {
                Text("粘贴")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Capsule().fill(theme.accentSoft))
            }
            .frame(width: pasteFrame.width, height: pasteFrame.height)
            .offset(x: pasteFrame.minX + edgeDrag, y: pasteFrame.minY)

            Button {
                beginCrawl()
            } label: {
                HStack(spacing: 6) {
                    if model.isCollecting {
                        ProgressView().tint(.white).scaleEffect(0.8)
                    }
                    Text(model.isCollecting ? "采集中" : "开始")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule().fill(theme.accent.opacity(model.isCollecting ? 0.7 : 1)))
            }
            .frame(width: startFrame.width, height: startFrame.height)
            .offset(x: startFrame.minX + edgeDrag, y: startFrame.minY)
            .disabled(model.isCollecting)
        }
    }

    private var settingsButton: some View {
        Button {
            fieldFocused = false
            showSettings = true
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityLabel("设置")
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 26))
                .foregroundStyle(theme.textSecondary.opacity(0.6))
            Text(model.isCollecting ? "正在收集图片…" : "还没有图片")
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func verticalSwitchHint(size: CGSize, bottom: CGFloat) -> some View {
        Text("向上滑动进入图片页")
            .font(.system(size: 11))
            .foregroundStyle(theme.textSecondary.opacity(0.7))
            .frame(width: size.width)
            .offset(y: size.height - bottom - 28)
    }

    /// 左边缘右滑返回起始态
    private func edgeBackStrip(size: CGSize, insets: EdgeInsets) -> some View {
        Color.clear
            .frame(width: 24, height: size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        edgeDrag = max(0, value.translation.width)
                    }
                    .onEnded { value in
                        if value.translation.width > 80 || value.predictedEndTranslation.width > 200 {
                            edgeDrag = 0
                            setScene(0)
                        } else {
                            withAnimation(.easeOut(duration: 0.16)) { edgeDrag = 0 }
                        }
                    }
            )
    }

    private var verticalSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { value in
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                verticalDrag = value.translation.height
            }
            .onEnded { value in
                defer { verticalDrag = 0 }
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                if value.translation.height < -70, progress < 0.5, !model.items.isEmpty || model.isCollecting {
                    setScene(1)
                } else if value.translation.height > 70, progress > 0.5 {
                    setScene(0)
                }
            }
    }

    // MARK: - 状态与几何

    /// 窗口安全区：状态栏 / 灵动岛 / 底部小白条，随机型自动变化。
    private var screenInsets: EdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        guard let window else { return EdgeInsets(top: 47, leading: 0, bottom: 34, trailing: 0) }
        let area = window.safeAreaInsets
        return EdgeInsets(top: area.top, leading: area.left, bottom: area.bottom, trailing: area.right)
    }

    private func beginCrawl() {
        fieldFocused = false
        starTrigger += 1
        model.startCrawl()
    }

    private func setScene(_ target: CGFloat) {
        withAnimation(.easeInOut(duration: morphDuration)) {
            progress = target
        }
        if target == 0 {
            model.cancelCrawl()
            fieldFocused = false
        }
    }

    private func lerp(_ a: CGRect, _ b: CGRect, _ t: CGFloat) -> CGRect {
        CGRect(
            x: a.minX + (b.minX - a.minX) * t,
            y: a.minY + (b.minY - a.minY) * t,
            width: a.width + (b.width - a.width) * t,
            height: a.height + (b.height - a.height) * t
        )
    }

    /// 二次贝塞尔路径：还原按钮从下方先向右上、再落到顶栏的弧线。
    private func curve(from a: CGRect, to b: CGRect, t: CGFloat, control: CGPoint) -> CGRect {
        let mt = 1 - t
        let x = mt * mt * a.minX + 2 * mt * t * control.x + t * t * b.minX
        let y = mt * mt * a.minY + 2 * mt * t * control.y + t * t * b.minY
        return CGRect(
            x: x,
            y: y,
            width: a.width + (b.width - a.width) * t,
            height: a.height + (b.height - a.height) * t
        )
    }

    /// 落位前的阻尼回弹：在 start 之后做一个 −amount 的负向脉冲。
    private func bounce(_ t: CGFloat, start: CGFloat, amount: CGFloat) -> CGFloat {
        guard t > start else { return 0 }
        let local = (t - start) / max(0.0001, 1 - start)
        return amount * sin(.pi * min(1, local))
    }
}

/// 采集中的骨架：两列圆角块 + 缓慢流动的高光。
struct SkeletonGridView: View {
    @State private var phase: CGFloat = -1

    private let heights: [CGFloat] = [150, 210, 180, 240, 160, 200, 190, 230, 170, 205]

    var body: some View {
        GeometryReader { proxy in
            let width = (proxy.size.width - 16 * 2 - 8) / 2
            ScrollView(.vertical, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    column(indices: stride(from: 0, to: heights.count, by: 2).map { $0 }, width: width)
                    column(indices: stride(from: 1, to: heights.count, by: 2).map { $0 }, width: width)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
        .mask(
            LinearGradient(
                colors: [.clear, .white, .clear],
                startPoint: UnitPoint(x: phase, y: 0),
                endPoint: UnitPoint(x: phase + 0.6, y: 1)
            )
        )
        .onAppear {
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: false)) {
                phase = 1.6
            }
        }
    }

    private func column(indices: [Int], width: CGFloat) -> some View {
        VStack(spacing: 8) {
            ForEach(indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.14))
                    .frame(width: width, height: heights[index])
            }
        }
    }
}
