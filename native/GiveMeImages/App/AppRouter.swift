import SwiftUI

/// 页面路由与来自分享扩展的外部链接。
final class AppRouter: ObservableObject {
    enum Route: Hashable {
        case gallery
        case settings
    }

    @Published var path = NavigationPath()
    @Published var pendingSharedLink: String?

    func push(_ route: Route) {
        path.append(route)
    }

    func popToRoot() {
        path = NavigationPath()
    }

    /// 分享扩展通过 givemeimages://crawl?url=... 把链接送进来。
    func handle(_ url: URL) {
        guard url.scheme == "givemeimages" else { return }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let link = components.queryItems?.first(where: { $0.name == "url" })?.value
        if let link, !link.isEmpty {
            pendingSharedLink = link
        }
    }
}
