import Foundation
import CoreGraphics

struct ImageItem: Identifiable, Hashable {
    let id: Int
    let url: String
    /// 宽 / 高，解析不到时为 nil，布局里用默认值。
    var aspect: CGFloat?
}
