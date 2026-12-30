import SwiftUI

/// 标题上的 7 颗星星：向外抛散、中间抛得更高，全程持续渐隐，可见约 120ms。
struct StarBurstView: View {
    var trigger: Int

    @State private var startDate: Date?

    private let duration: Double = 0.12
    private let starCount = 7

    var body: some View {
        TimelineView(.animation(paused: startDate == nil)) { context in
            Canvas { canvas, size in
                guard let startDate else { return }
                let progress = min(max(context.date.timeIntervalSince(startDate) / duration, 0), 1)
                guard progress < 1 else { return }
                draw(canvas: &canvas, size: size, progress: progress)
            }
        }
        .allowsHitTesting(false)
        .onAppear { startDate = Date() }
        .onChange(of: trigger) { _ in startDate = Date() }
    }

    private func draw(canvas: inout GraphicsContext, size: CGSize, progress: Double) {
        let fade = 1 - progress
        let fill = Color(red: 242 / 255, green: 190 / 255, blue: 32 / 255).opacity(0.96 * fade)
        let stroke = Color(red: 112 / 255, green: 82 / 255, blue: 12 / 255).opacity(0.88 * fade)

        for index in 0..<starCount {
            let lane = Double(index) - Double(starCount - 1) / 2
            let offset = lane / (Double(starCount - 1) / 2)
            let distanceFromCenter = abs(offset)

            let startX = size.width * (0.2 + Double(index) * 0.1)
            let startY = size.height * (0.66 + 0.04 * distanceFromCenter)
            let x = startX + offset * 20 * progress
            let lift = 28 + 36 * (1 - distanceFromCenter)
            let y = startY - lift * progress + 24 * progress * progress
            let radius = (4.2 + 0.8 * (1 - distanceFromCenter)) * (1 - 0.22 * progress)
            let rotation = Double(index) * 17 + progress * 45

            var path = Path()
            for point in 0..<8 {
                let angle = (rotation + Double(point) * 45 - 90) * .pi / 180
                let r = point % 2 == 0 ? radius : radius * 0.27
                let px = x + cos(angle) * r
                let py = y + sin(angle) * r
                if point == 0 {
                    path.move(to: CGPoint(x: px, y: py))
                } else {
                    path.addLine(to: CGPoint(x: px, y: py))
                }
            }
            path.closeSubpath()
            canvas.fill(path, with: .color(fill))
            canvas.stroke(path, with: .color(stroke), lineWidth: 0.65)
        }
    }
}
