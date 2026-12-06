import SwiftUI

@main
struct Trainer2App: App {
    @StateObject private var store = TrainerStore()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
                .preferredColorScheme(store.isDark ? .dark : .light)
        }
    }
}
