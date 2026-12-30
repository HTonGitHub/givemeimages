import CoreGraphics

/// 双列瀑布流：按宽高比贪心放进较矮的一列，帧坐标即内容坐标。
struct WaterfallLayout {
    struct Cell {
        let index: Int
        let frame: CGRect
    }

    let cells: [Cell]
    let frames: [Int: CGRect]
    let totalHeight: CGFloat
    let rowHeight: CGFloat

    init(aspects: [CGFloat], columns: Int, width: CGFloat, spacing: CGFloat, inset: CGFloat) {
        let columnCount = max(columns, 1)
        let availableWidth = max(width - inset * 2 - spacing * CGFloat(columnCount - 1), 1)
        let columnWidth = availableWidth / CGFloat(columnCount)

        var columnHeights = [CGFloat](repeating: 0, count: columnCount)
        var cells: [Cell] = []
        var heightSum: CGFloat = 0

        for (index, rawAspect) in aspects.enumerated() {
            let aspect = min(max(rawAspect, 0.3), 3.0)
            let column = columnHeights.enumerated().min { $0.element < $1.element }?.offset ?? 0
            let height = (columnWidth / aspect).rounded()
            let frame = CGRect(
                x: inset + CGFloat(column) * (columnWidth + spacing),
                y: columnHeights[column],
                width: columnWidth,
                height: height
            )
            cells.append(Cell(index: index, frame: frame))
            columnHeights[column] += height + spacing
            heightSum += height
        }

        self.cells = cells
        self.frames = Dictionary(uniqueKeysWithValues: cells.map { ($0.index, $0.frame) })
        self.totalHeight = max((columnHeights.max() ?? 0) - spacing, 0)
        self.rowHeight = aspects.isEmpty ? 200 : (heightSum / CGFloat(aspects.count)) + spacing
    }
}
