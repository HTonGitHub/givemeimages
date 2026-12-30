import SwiftUI

/// 大图页：左右翻页 + 双指缩放 + 放大后拖动（带惯性）+ 双击放大 + 单击收起控件。
struct ViewerView: View {
    let items: [ImageItem]
    @Environment(\.dismiss) private var dismiss

    @State private var index: Int
    @State private var chromeVisible = true

    init(items: [ImageItem], startIndex: Int) {
        self.items = items
        _index = State(initialValue: max(0, min(startIndex, max(items.count - 1, 0))))
    }

    var body: some View {
        ZStack {
            TabView(selection: $index) {
                ForEach(items) { item in
                    ZoomableImage(url: item.url) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            chromeVisible.toggle()
                        }
                    }
                    .tag(item.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            if chromeVisible {
                VStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color.black.opacity(0.35)))
                        }
                        Spacer()
                        Text("\(index + 1) / \(items.count)")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.black.opacity(0.35)))
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    Spacer()
                }
                .transition(.opacity)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden(!chromeVisible)
    }
}

private struct ZoomableImage: View {
    let url: String
    var onSingleTap: () -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var viewSize: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            RemoteImageView(
                url: url,
                maxPixel: max(proxy.size.width, proxy.size.height) * 2,
                fit: true
            )
            .scaleEffect(scale)
            .offset(offset)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            // 未放大时不接管拖动，否则会把 TabView 的横向翻页手势吃掉
            .gesture(pan, including: scale > 1.01 ? .all : .subviews)
            .simultaneousGesture(magnification)
            .onTapGesture(count: 2) { toggleZoom() }
            .onTapGesture { onSingleTap() }
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { viewSize = $0 }
        }
    }

    private var magnification: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(max(lastScale * value, 1), 5)
                if scale <= 1 {
                    offset = .zero
                    lastOffset = .zero
                } else {
                    offset = clamp(offset)
                    lastOffset = clamp(offset)
                }
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= 1.01 {
                    withAnimation(.easeOut(duration: 0.2)) {
                        scale = 1
                        lastScale = 1
                        offset = .zero
                        lastOffset = .zero
                    }
                }
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1.01 else { return }
                offset = clamp(
                    CGSize(
                        width: lastOffset.width + value.translation.width,
                        height: lastOffset.height + value.translation.height
                    )
                )
            }
            .onEnded { value in
                guard scale > 1.01 else { return }
                // 松手后按预测位移做惯性滑动，并回弹到边界内
                let predicted = clamp(
                    CGSize(
                        width: lastOffset.width + value.predictedEndTranslation.width,
                        height: lastOffset.height + value.predictedEndTranslation.height
                    )
                )
                withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) {
                    offset = predicted
                }
                lastOffset = predicted
            }
    }

    private func toggleZoom() {
        if scale > 1.01 {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                scale = 1
                lastScale = 1
                offset = .zero
                lastOffset = .zero
            }
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                scale = 2.4
                lastScale = 2.4
            }
        }
    }

    /// 把位移限制在放大后可移动的范围内，避免拖出黑边。
    private func clamp(_ value: CGSize) -> CGSize {
        guard viewSize.width > 0, viewSize.height > 0 else { return value }
        let maxX = max(0, (viewSize.width * scale - viewSize.width) / 2)
        let maxY = max(0, (viewSize.height * scale - viewSize.height) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, value.width)),
            height: min(maxY, max(-maxY, value.height))
        )
    }
}
