import SwiftUI
import Combine

/// 图片页：瀑布流、多选、复选框拖动连选、到底自动滚动、保存到相册。
struct GalleryView: View {
    let items: [ImageItem]
    /// 嵌入主场景时不再自带头部，底部条需要额外避开小白条
    var embedded: Bool = false
    var bottomInset: CGFloat = 0

    @EnvironmentObject private var prefs: Prefs
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var aspects: [CGFloat] = []
    @State private var selected: Set<Int> = []
    @State private var scrollOffset: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    @State private var contentWidth: CGFloat = 0
    @State private var isSaving = false
    @State private var alertPayload: AlertPayload?
    @State private var viewerTarget: ViewerTarget?

    // 拖动连选状态
    @State private var dragAnchor: Int?
    @State private var dragLastPosition: Int?
    @State private var dragTargetValue = false
    @State private var dragInitialSelection: Set<Int> = []
    @State private var dragDownPoint: CGPoint = .zero
    @State private var dragLastPoint: CGPoint = .zero
    @State private var dragMovementStart: TimeInterval = 0
    @State private var isDragSelecting = false
    @State private var autoScrolling = false
    @State private var longPressTask: Task<Void, Never>?
    @State private var suppressTapUntil: TimeInterval = 0

    private let autoScrollTimer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()
    private let horizontalInset: CGFloat = 16
    private let spacing: CGFloat = 8
    private let columns = 2

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                if !embedded {
                    header
                }

                GeometryReader { proxy in
                    let layout = makeLayout(width: proxy.size.width)
                    ScrollViewReader { scrollProxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            content(layout: layout, width: proxy.size.width)
                        }
                        .coordinateSpace(name: "galleryScroll")
                        .background(
                            GeometryReader { geometry in
                                Color.clear
                                    .onAppear {
                                        viewportHeight = geometry.size.height
                                        contentWidth = proxy.size.width
                                    }
                                    .onChange(of: geometry.size.height) { newValue in
                                        viewportHeight = newValue
                                    }
                            }
                        )
                        .onPreferenceChange(GalleryOffsetKey.self) { value in
                            scrollOffset = max(value, 0)
                        }
                        .onReceive(autoScrollTimer) { _ in
                            if autoScrolling {
                                advanceAutoScroll(proxy: scrollProxy, layout: layout)
                            }
                        }
                    }
                }

                bottomBar
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            if aspects.count != items.count {
                aspects = items.map { $0.aspect ?? 0.75 }
            }
        }
        .fullScreenCover(item: $viewerTarget) { target in
            ViewerView(items: items, startIndex: target.id)
        }
        .alert(item: $alertPayload) { payload in
            Alert(
                title: Text(payload.title),
                message: payload.message.map { Text($0) },
                dismissButton: .default(Text("好"))
            )
        }
    }

    // MARK: - 头部与底部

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
            .accessibilityLabel("返回")

            VStack(alignment: .leading, spacing: 2) {
                Text("已选 \(selected.count) / \(items.count)")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("在复选框上横向滑动可连续选择")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer()

            Button {
                toggleSelectAll()
            } label: {
                Text(selected.isEmpty ? "全选" : "取消")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(theme.accentSoft))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Text("已选 \(selected.count) 张")
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)

            Spacer()

            Button {
                saveSelected()
            } label: {
                HStack(spacing: 8) {
                    if isSaving {
                        ProgressView().tint(.white).scaleEffect(0.85)
                    }
                    Text(isSaving ? "保存中" : "保存选中")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 22)
                .frame(height: 44)
                .background(
                    Capsule().fill(selected.isEmpty ? theme.accent.opacity(0.4) : theme.accent)
                )
            }
            .disabled(selected.isEmpty || isSaving)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 10 + bottomInset)
    }

    // MARK: - 内容

    private func content(layout: WaterfallLayout, width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(visibleIndices(layout: layout), id: \.self) { index in
                cell(index: index, layout: layout)
            }
        }
        .frame(width: width, height: max(layout.totalHeight, 1), alignment: .topLeading)
        .background(
            GeometryReader { geometry in
                Color.clear.preference(
                    key: GalleryOffsetKey.self,
                    value: -geometry.frame(in: .named("galleryScroll")).minY
                )
            }
        )
    }

    private func cell(index: Int, layout: WaterfallLayout) -> some View {
        let frame = layout.frames[index] ?? .zero
        return ZStack(alignment: .topTrailing) {
            RemoteImageView(
                url: items[index].url,
                maxPixel: max(frame.width * 2.5, 700)
            ) { aspect in
                updateAspect(index: index, aspect: aspect)
            }
            .frame(width: frame.width, height: frame.height)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture {
                guard !isDragSelecting else { return }
                viewerTarget = ViewerTarget(id: index)
            }

            checkbox(index: index)
                .padding(6)
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
    }

    private func checkbox(index: Int) -> some View {
        let isOn = selected.contains(index)
        return ZStack {
            Circle()
                .fill(isOn ? theme.accent : Color.black.opacity(0.28))
            Circle()
                .stroke(Color.white.opacity(0.92), lineWidth: 1.5)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 24, height: 24)
        .padding(8)
        .contentShape(Rectangle())
        .onTapGesture { toggle(index) }
        .simultaneousGesture(dragGesture(index: index))
    }

    // MARK: - 布局与可见范围

    private func makeLayout(width: CGFloat) -> WaterfallLayout {
        let normalized = aspects.count == items.count ? aspects : items.map { $0.aspect ?? 0.75 }
        return WaterfallLayout(
            aspects: normalized,
            columns: columns,
            width: width,
            spacing: spacing,
            inset: horizontalInset
        )
    }

    private func visibleIndices(layout: WaterfallLayout) -> [Int] {
        guard viewportHeight > 0 else {
            return layout.cells.prefix(12).map { $0.index }
        }
        let minY = scrollOffset - viewportHeight
        let maxY = scrollOffset + viewportHeight * 2
        return layout.cells
            .filter { $0.frame.maxY >= minY && $0.frame.minY <= maxY }
            .map { $0.index }
    }

    private func updateAspect(index: Int, aspect: CGFloat) {
        guard aspects.indices.contains(index), aspect > 0.05 else { return }
        if abs(aspects[index] - aspect) > 0.02 {
            aspects[index] = aspect
        }
    }

    private func index(atContentPoint point: CGPoint, layout: WaterfallLayout) -> Int? {
        layout.cells.first { $0.frame.contains(point) }?.index
    }

    // MARK: - 选择

    private func toggle(_ index: Int) {
        guard Date().timeIntervalSinceReferenceDate >= suppressTapUntil else { return }
        if selected.contains(index) {
            selected.remove(index)
        } else {
            selected.insert(index)
        }
    }

    private func toggleSelectAll() {
        if selected.isEmpty {
            selected = Set(items.indices)
        } else {
            selected.removeAll()
        }
    }

    private func applyDragSelection(anchor: Int, previous: Int, current: Int) {
        let oldLower = min(anchor, previous)
        let oldUpper = max(anchor, previous)
        let newLower = min(anchor, current)
        let newUpper = max(anchor, current)

        var updated = selected
        for index in oldLower...oldUpper where !(newLower...newUpper).contains(index) {
            let wasSelected = dragInitialSelection.contains(index)
            if updated.contains(index) != wasSelected {
                if wasSelected {
                    updated.insert(index)
                } else {
                    updated.remove(index)
                }
            }
        }
        for index in newLower...newUpper {
            if dragTargetValue {
                updated.insert(index)
            } else {
                updated.remove(index)
            }
        }
        if updated != selected {
            selected = updated
        }
    }

    // MARK: - 拖动连选

    private func dragGesture(index: Int) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("galleryScroll"))
            .onChanged { value in
                handleDragChanged(value: value, index: index)
            }
            .onEnded { _ in
                endDragSelection()
            }
    }

    private func handleDragChanged(value: DragGesture.Value, index: Int) {
        let now = Date().timeIntervalSinceReferenceDate
        dragLastPoint = value.location
        let layout = makeLayout(width: contentWidth)

        if dragAnchor == nil {
            dragAnchor = index
            dragDownPoint = value.startLocation
            dragInitialSelection = selected
            dragMovementStart = 0
            longPressTask?.cancel()
            longPressTask = Task {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
                await MainActor.run {
                    startDragSelection(at: index)
                }
            }
        }

        if isDragSelecting {
            updateDragSelection(at: value.location, layout: layout)
            return
        }

        let dx = value.location.x - dragDownPoint.x
        let dy = value.location.y - dragDownPoint.y
        let distance = (dx * dx + dy * dy).squareRoot()

        if dragMovementStart == 0, distance >= 4 {
            dragMovementStart = now
        }
        guard dragMovementStart > 0 else { return }

        let elapsed = now - dragMovementStart
        if elapsed <= 0.05, abs(dy) <= abs(dx) * 0.57735 {
            startDragSelection(at: index)
            updateDragSelection(at: value.location, layout: layout)
        } else if elapsed > 0.05 {
            longPressTask?.cancel()
            longPressTask = nil
            dragAnchor = nil
        }
    }

    private func startDragSelection(at index: Int) {
        guard !isDragSelecting, dragAnchor == index else { return }
        longPressTask?.cancel()
        longPressTask = nil
        isDragSelecting = true
        dragLastPosition = index
        dragTargetValue = !dragInitialSelection.contains(index)
        suppressTapUntil = Date().timeIntervalSinceReferenceDate + 0.35
        applyDragSelection(anchor: index, previous: index, current: index)
        autoScrolling = false
        updateAutoScroll(current: index, layout: makeLayout(width: contentWidth))
    }

    private func updateDragSelection(at point: CGPoint, layout: WaterfallLayout) {
        guard isDragSelecting, let anchor = dragAnchor else { return }
        let contentPoint = CGPoint(x: point.x, y: scrollOffset + point.y)
        guard let current = index(atContentPoint: contentPoint, layout: layout) else {
            stopAutoScroll()
            return
        }
        if current != dragLastPosition {
            applyDragSelection(anchor: anchor, previous: dragLastPosition ?? anchor, current: current)
            dragLastPosition = current
        }
        updateAutoScroll(current: current, layout: layout)
    }

    private func endDragSelection() {
        longPressTask?.cancel()
        longPressTask = nil
        if isDragSelecting {
            suppressTapUntil = Date().timeIntervalSinceReferenceDate + 0.35
        }
        stopAutoScroll()
        isDragSelecting = false
        dragAnchor = nil
        dragLastPosition = nil
        dragMovementStart = 0
    }

    // MARK: - 自动滚动

    private func updateAutoScroll(current: Int, layout: WaterfallLayout) {
        guard isDragSelecting else {
            stopAutoScroll()
            return
        }
        guard let lastVisible = lastFullyVisibleIndex(layout: layout) else {
            stopAutoScroll()
            return
        }
        let shouldScroll = current >= lastVisible
            && lastVisible < items.count - 1
            && scrollOffset + viewportHeight < layout.totalHeight - 4
        if shouldScroll {
            autoScrolling = true
        } else {
            stopAutoScroll()
        }
    }

    private func lastFullyVisibleIndex(layout: WaterfallLayout) -> Int? {
        guard viewportHeight > 0 else { return nil }
        let bottom = scrollOffset + viewportHeight
        return layout.cells
            .filter { $0.frame.maxY <= bottom + 1 && $0.frame.minY >= scrollOffset - 1 }
            .map { $0.index }
            .max()
    }

    private func stopAutoScroll() {
        autoScrolling = false
    }

    private func advanceAutoScroll(proxy: ScrollViewProxy, layout: WaterfallLayout) {
        guard isDragSelecting else {
            stopAutoScroll()
            return
        }
        guard scrollOffset + viewportHeight < layout.totalHeight - 4 else {
            stopAutoScroll()
            return
        }
        let targetY = scrollOffset + layout.rowHeight
        let candidates = layout.cells.filter { $0.frame.minY > scrollOffset + 1 }
        guard let next = candidates.min(by: {
            abs($0.frame.minY - targetY) < abs($1.frame.minY - targetY)
        }) else {
            stopAutoScroll()
            return
        }
        withAnimation(.linear(duration: 0.95)) {
            proxy.scrollTo(next.index, anchor: .top)
        }
        if let anchor = dragAnchor {
            let contentPoint = CGPoint(x: dragLastPoint.x, y: targetY + dragLastPoint.y)
            if let current = index(atContentPoint: contentPoint, layout: layout) {
                applyDragSelection(anchor: anchor, previous: dragLastPosition ?? anchor, current: current)
                dragLastPosition = current
            }
        }
    }

    // MARK: - 保存

    private func saveSelected() {
        let urls = selected.sorted().compactMap { items.indices.contains($0) ? items[$0].url : nil }
        guard !urls.isEmpty else {
            alertPayload = AlertPayload(title: "请先选择图片", message: nil)
            return
        }
        isSaving = true
        Task {
            let result = await PhotoSaver.saveAll(urls)
            isSaving = false
            alertPayload = AlertPayload(
                title: "保存完成",
                message: "成功 \(result.success) 张，失败 \(result.failed) 张"
            )
        }
    }
}

struct AlertPayload: Identifiable {
    let id = UUID()
    let title: String
    let message: String?
}

struct ViewerTarget: Identifiable {
    let id: Int
}

private struct GalleryOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
