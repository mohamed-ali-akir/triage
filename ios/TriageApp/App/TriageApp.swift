import SwiftUI

/// Entry point of the iOS application of the technician.
@main
struct TriageApp: App {
    @State private var container = AppContainer.live()

    var body: some Scene {
        WindowGroup {
            RootView(container: container)
        }
    }
}
