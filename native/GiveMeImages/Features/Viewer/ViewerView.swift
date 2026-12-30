import SwiftUI

/// 大图页：左右翻页 + 双指缩放 + 拖动。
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
                    ZoomableImage(url: item.url)
                        .tag(item.id)
                        .onTapGesture { chromeVisible.toggle() }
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

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            RemoteImageView(
                url: url,
                maxPixel: max(proxy.size.width, proxy.size.height) * 2,
                fit: true
            )
            .scaleEffect(scale)
            .offset(offset)
            .gesture(magnification.simultaneously(with: pan))
        }
    }

    private var magnification: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(max(lastScale * value, 1), 5)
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
                offset = CGSize(
                    width: lastOffset.width + value.translation.width,
                    height: lastOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                guard scale > 1.01 else { return }
                lastOffset = offset
            }
    }
}
