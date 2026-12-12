import SwiftUI

@main
struct GlassChatApp: App {
    @StateObject private var store = ChatStore()
    @StateObject private var settings = SettingsStore()
    @Environment(\.scenePhase) private var scenePhase

    private var preferred: ColorScheme? {
        switch settings.settings.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
                .environmentObject(settings)
                .preferredColorScheme(preferred)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active {
                        store.flush()
                        settings.flush()
                    }
                }
        }
    }
}
