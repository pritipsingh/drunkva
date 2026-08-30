import SwiftUI

@main
@MainActor
struct DrunkvaApp: App {
    /// Store is main-actor isolated, so the app entry point has to be too.
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                #if os(macOS)
                // The layout is designed for a phone. On the Mac build, pin the
                // window to roughly iPhone 15 Pro Max proportions rather than
                // letting the cards stretch across a desktop display.
                .frame(width: 430, height: 932)
                #endif
        }
        #if os(macOS)
        .windowResizability(.contentSize)
        #endif
    }
}
