import SwiftUI

/// 首页与图片页是同一个场景的两个状态：
/// 起始态标题居中、输入框与按钮在下方；激活态收进顶栏、下方出现瀑布流。
/// 形变参数按 Android 端 main_scene.xml 还原：
/// 400ms easeInOut、标题类元素 32% 帧淡出、按钮走弧线、
/// 顶栏落位前 −4/−6/−8pt 阻尼回弹。
struct MainSceneView: View {
    @ObservedObject var model: HomeViewModel

    @EnvironmentObject private var prefs: Prefs
    @Environment(\.theme) private var theme

    @State private var progress: CGFloat = 0
    @State private var starTrigger = 0
    @State private var showSettings = false
    @State private var edgeDrag: CGFloat = 0
    @State private var homeToken = 0
    @FocusState private var fieldFocused: Bool

    private let morphDuration: Double = 0.4

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                scene(size: proxy.size)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                    .background(AppBackground())
            }

            if showSettings {
                SettingsView(onClose: {
                    withAnimation(.easeInOut(duration: 0.28)) { showSettings = false }
                })
                .environment(\.theme, prefs.theme)
                .transition(.move(edge: .bottom))
                .zIndex(2)
            }
        }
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
    }

    // MARK: - 场景

    private func scene(size: CGSize) -> some View {
        let t = progress
        let topBarY: CGFloat = 8
        let gearSize: CGFloat = 44
        let gap: CGFloat = 8
        let pasteW: CGFloat = 72
        let startW: CGFloat = 76

        // 起始态：输入框居中偏下，两个按钮在其下方一行
        let fieldIdle = CGRect(x: 24, y: size.height * 0.52, width: size.width - 48, height: 72)
        let pasteIdle = CGRect(
            x: (size.width - 224) / 2,
            y: fieldIdle.maxY + 18,
            width: 108,
            height: 48
        )
        let startIdle = CGRect(x: pasteIdle.maxX + 12, y: pasteIdle.minY, width: 104, height: 48)

        // 激活态：三者收进同一行顶栏
        let fieldActive = CGRect(
            x: 16,
            y: topBarY,
            width: size.width - 16 - gap - pasteW - gap - startW - 4 - gearSize - 16,
            height: 48
        )
        let pasteActive = CGRect(x: fieldActive.maxX + gap, y: topBarY, width: pasteW, height: 48)
        let startActive = CGRect(x: pasteActive.maxX + gap, y: topBarY, width: startW, height: 48)
        let gearFrame = CGRect(x: size.width - 16 - gearSize, y: topBarY, width: gearSize, height: 48)

        let fieldFrame = lerp(fieldIdle, fieldActive, t)
            .offsetBy(dx: 0, dy: bounce(t, start: 0.76, amount: -4))
        let pasteFrame = curve(
            from: pasteIdle,
            to: pasteActive,
            t: t,
            control: CGPoint(x: size.width * 0.72, y: size.height * 0.16)
        )
        .offsetBy(dx: 0, dy: bounce(t, start: 0.80, amount: -6))
        let startFrame = curve(
            from: startIdle,
            to: startActive,
            t: t,
            control: CGPoint(x: size.width * 0.84, y: size.height * 0.20)
        )
        .offsetBy(dx: 0, dy: bounce(t, start: 0.84, amount: -8))

        let idleAlpha = max(0, min(1, 1 - t / 0.32))
        let gridAlpha = max(0, min(1, (t - 0.42) / 0.4))

        return ZStack(alignment: .topLeading) {
            // 图片页：瀑布流（含底部「已选 / 保存」条）
            VStack(spacing: 0) {
                Color.clear.frame(height: topBarY + 48 + 8)
                ZStack(alignment: .top) {
                    if model.items.isEmpty {
                        if model.isCollecting {
                            SkeletonGridView()
                        } else {
                            emptyState
                        }
                    } else {
                        GalleryView(items: model.items, embedded: true)
                    }

                    if let message = model.statusMessage,
                       model.items.isEmpty,
                       !model.isCollecting {
                        diagnosticCard(message: message, width: size.width - 48)
                            .padding(.top, 8)
                    }
                }
                .opacity(gridAlpha)
                .offset(y: (1 - t) * 24)
            }
            .opacity(t > 0.001 ? 1 : 0)
            .allowsHitTesting(t > 0.5)

            // 起始态：标题 / 预览卡 / 提示
            VStack(spacing: 12) {
                titleLine
                    .modifier(StaggeredAppear(index: 0))
                previewBlock
                    .modifier(StaggeredAppear(index: 1))
                promptLine
                    .modifier(StaggeredAppear(index: 2))
            }
            .frame(width: size.width - 48, height: max(0, fieldIdle.minY - 18), alignment: .bottom)
            .offset(x: 24)
            .opacity(idleAlpha)
            .allowsHitTesting(t < 0.35)
            .id(homeToken)

            // 形变中的输入框
            fieldView(isActive: t > 0.5)
                .frame(width: fieldFrame.width, height: fieldFrame.height)
                .offset(x: fieldFrame.minX + edgeDrag, y: fieldFrame.minY)
                .modifier(StaggeredAppear(index: 3))

            // 形变中的两个按钮
            buttonRow(pasteFrame: pasteFrame, startFrame: startFrame)
                .modifier(StaggeredAppear(index: 4))

            // 设置入口
            settingsButton
                .frame(width: gearFrame.width, height: gearFrame.height)
                .offset(x: gearFrame.minX + edgeDrag * 0.5, y: gearFrame.minY)

            if t < 0.35 {
                Text(model.items.isEmpty ? "向上滑动进入图片页" : "向上滑动查看图片")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary.opacity(0.75))
                    .frame(width: size.width)
                    .offset(y: size.height - 26)
                    .opacity(idleAlpha)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .simultaneousGesture(verticalSwipe)
        .overlay(alignment: .topLeading) {
            if t > 0.99 {
                Color.clear
                    .frame(width: 24, height: size.height)
                    .contentShape(Rectangle())
                    .gesture(edgeBackGesture)
            }
        }
    }

    // MARK: - 起始态内容

    private var titleLine: some View {
        Text(detected ? "检测到新链接！" : "\(model.greeting)！想要什么图片？")
            .font(.system(size: 26, weight: .bold))
            .foregroundStyle(theme.textPrimary)
            .multilineTextAlignment(.center)
            .overlay {
                StarBurstView(trigger: starTrigger)
                    .allowsHitTesting(false)
            }
    }

    @ViewBuilder
    private var previewBlock: some View {
        if model.isPreviewing || model.preview != nil {
            LinkPreviewCard(
                preview: model.preview,
                sourceName: model.previewSourceName,
                isLoading: model.isPreviewing
            )
            .transition(.opacity.combined(with: .offset(y: 12)))
        }
    }

    private var promptLine: some View {
        Text(detected ? "点击「开始」获取图片" : "复制公众号文章链接，回到本应用即可自动采集")
            .font(.system(size: 12, weight: detected ? .semibold : .regular))
            .foregroundStyle(detected ? theme.accent : theme.textSecondary)
            .multilineTextAlignment(.center)
    }

    /// 输入框里有可识别链接时，标题与提示切到"检测到新链接"状态。
    private var detected: Bool {
        model.detectedHint || model.hasLink
    }

    private func diagnosticCard(message: String, width: CGFloat) -> some View {
        Text(message)
            .font(.system(size: 12))
            .foregroundStyle(theme.textSecondary)
            .multilineTextAlignment(.leading)
            .padding(14)
            .frame(width: width, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.fieldFill)
            )
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 26))
                .foregroundStyle(theme.textSecondary.opacity(0.6))
            Text("还没有图片")
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    // MARK: - 形变控件

    private func fieldView(isActive: Bool) -> some View {
        TextField(
            isActive ? "输入新连接以获取新的图片" : "粘贴或输入文章链接",
            text: $model.linkText
        )
        .font(.system(size: 16))
        .foregroundStyle(theme.textPrimary)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(.URL)
        .submitLabel(.go)
        .focused($fieldFocused)
        .onSubmit { beginCrawl() }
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
                    .background(
                        Capsule()
                            .fill(theme.accent.opacity(0.14))
                            .overlay(Capsule().stroke(theme.accent.opacity(0.45), lineWidth: 1))
                    )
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
            withAnimation(.easeInOut(duration: 0.3)) { showSettings = true }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityLabel("设置")
    }

    // MARK: - 手势

    private var verticalSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                guard progress < 0.5 else { return }
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                guard value.translation.height < -60 else { return }
                guard !model.items.isEmpty || model.isCollecting else { return }
                setScene(1)
            }
    }

    private var edgeBackGesture: some Gesture {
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
    }

    // MARK: - 状态与几何

    private func beginCrawl() {
        fieldFocused = false
        starTrigger += 1
        model.startCrawl()
    }

    private func setScene(_ target: CGFloat) {
        // 返回起始态起步更快，进入图片页保持 easeInOut
        let animation: Animation = target == 0
            ? .timingCurve(0.16, 0.9, 0.3, 1, duration: morphDuration * 0.85)
            : .easeInOut(duration: morphDuration)
        withAnimation(animation) {
            progress = target
        }
        if target == 0 {
            homeToken += 1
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

    /// 二次贝塞尔：还原按钮先向右上、再落进顶栏的弧线路径。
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

    /// 落位前的阻尼回弹：start 帧之后做一个 −amount 的负向脉冲。
    private func bounce(_ t: CGFloat, start: CGFloat, amount: CGFloat) -> CGFloat {
        guard t > start else { return 0 }
        let local = Double((t - start) / max(0.0001, 1 - start))
        return amount * CGFloat(sin(Double.pi * min(1, local)))
    }
}

/// 逐项错位淡入：对应 Android 端 LayoutTransition.CHANGE_APPEARING（12dp 位移 / 320ms 时长，逐项错开）。
struct StaggeredAppear: ViewModifier {
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 12)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.32).delay(Double(index) * 0.045)) {
                    shown = true
                }
            }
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
