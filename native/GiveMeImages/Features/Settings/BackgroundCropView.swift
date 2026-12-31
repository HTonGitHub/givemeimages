import SwiftUI

/// 壁纸裁剪页：整屏铺满后按手机比例裁剪，支持双指缩放与拖动。
struct BackgroundCropView: View {
    let image: UIImage
    var onCancel: () -> Void
    var onDone: (UIImage) -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var viewSize: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black

                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .scaleEffect(scale)
                    .offset(offset)

                VStack {
                    Spacer()
                    Text("双指缩放、拖动调整，铺满屏幕即可")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.bottom, 10)
                    HStack(spacing: 14) {
                        Button {
                            onCancel()
                        } label: {
                            Text("取消")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(Capsule().fill(Color.white.opacity(0.16)))
                        }
                        Button {
                            if let cropped = render() { onDone(cropped) }
                        } label: {
                            Text("完成")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(Capsule().fill(Color(rgb: 0x4E9F6F)))
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .gesture(pan)
            .simultaneousGesture(magnify)
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { size in
                viewSize = size
                offset = clamped(offset, scale: scale)
                lastOffset = offset
            }
        }
        .background(Color.black.ignoresSafeArea())
    }

    // MARK: - 手势

    private var magnify: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(max(lastScale * value, 1), 6)
                offset = clamped(offset, scale: scale)
            }
            .onEnded { _ in
                lastScale = scale
                lastOffset = offset
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                offset = clamped(
                    CGSize(
                        width: lastOffset.width + value.translation.width,
                        height: lastOffset.height + value.translation.height
                    ),
                    scale: scale
                )
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }

    private func clamped(_ value: CGSize, scale: CGFloat) -> CGSize {
        guard viewSize.width > 0, image.size.width > 0 else { return value }
        let base = max(viewSize.width / image.size.width, viewSize.height / image.size.height)
        let dispW = image.size.width * base * scale
        let dispH = image.size.height * base * scale
        let maxX = max(0, (dispW - viewSize.width) / 2)
        let maxY = max(0, (dispH - viewSize.height) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, value.width)),
            height: min(maxY, max(-maxY, value.height))
        )
    }

    // MARK: - 输出

    /// 把当前可视区域映射回图片像素坐标并裁出来。
    private func render() -> UIImage? {
        guard let cg = image.cgImage, viewSize.width > 0, viewSize.height > 0 else { return nil }
        let pointW = image.size.width
        let pointH = image.size.height
        let pixelPerPoint = CGFloat(cg.width) / max(pointW, 1)
        let base = max(viewSize.width / pointW, viewSize.height / pointH)
        let total = base * scale
        let dispW = pointW * total
        let dispH = pointH * total
        let originX = (viewSize.width - dispW) / 2 + offset.width
        let originY = (viewSize.height - dispH) / 2 + offset.height

        var x0 = (0 - originX) / total
        var y0 = (0 - originY) / total
        var w0 = viewSize.width / total
        var h0 = viewSize.height / total
        x0 = max(0, min(x0, pointW - 1))
        y0 = max(0, min(y0, pointH - 1))
        w0 = min(w0, pointW - x0)
        h0 = min(h0, pointH - y0)

        let rect = CGRect(
            x: x0 * pixelPerPoint,
            y: y0 * pixelPerPoint,
            width: w0 * pixelPerPoint,
            height: h0 * pixelPerPoint
        ).integral
        guard rect.width > 0, rect.height > 0, let cropped = cg.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: .up)
    }
}
