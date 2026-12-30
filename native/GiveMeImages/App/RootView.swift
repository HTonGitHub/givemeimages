import SwiftUI

struct RootView: View {
    @EnvironmentObject private var prefs: Prefs
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = HomeViewModel()

    var body: some View {
        MainSceneView(model: model)
            .environment(\.theme, prefs.theme)
            .tint(prefs.theme.accent)
            .onAppear {
                model.detectClipboardOnForeground()
            }
            .onOpenURL { url in
                router.handle(url)
            }
            .onChange(of: router.pendingSharedLink) { link in
                guard let link else { return }
                router.pendingSharedLink = nil
                model.collect(sharedLink: link)
            }
            .onChange(of: scenePhase) { phase in
                // 从微信复制链接切回来时重新识别一次
                if phase == .active {
                    model.detectClipboardOnForeground()
                }
            }
    }
}
