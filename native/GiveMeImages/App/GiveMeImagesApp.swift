import SwiftUI

@main
struct GiveMeImagesApp: App {
    @StateObject private var prefs = Prefs.shared
    @StateObject private var router = AppRouter()
    @StateObject private var backgrounds = BackgroundStore.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(prefs)
                .environmentObject(router)
                .environmentObject(backgrounds)
                .preferredColorScheme(prefs.nightMode ? .dark : .light)
        }
    }
}
