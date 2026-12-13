import SwiftUI
import TriagePresentation

/// Shows the login screen or the tickets, depending on the session, behind the Face ID lock and
/// the cover of the app switcher.
struct RootView: View {
    let container: AppContainer

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let cover = Cover.of(
            isLoggedIn: container.session.isLoggedIn,
            isLocked: container.lock.isLocked,
            isActive: scenePhase == .active
        )

        ZStack {
            screens
                // Behind a cover, VoiceOver must not read the tickets nor act on them.
                .accessibilityHidden(cover != .none)

            switch cover {
            case .lock:
                LockScreen(lock: container.lock) {
                    Task { await container.session.logOut() }
                }
            case .privacy:
                PrivacyCover()
            case .none:
                EmptyView()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                container.lock.didEnterBackground()
            }
        }
        .onChange(of: container.session.isLoggedIn) { wasLoggedIn, isLoggedIn in
            if !wasLoggedIn && isLoggedIn {
                container.lock.didLogIn()
            }
        }
        // Face ID is asked once the application is in front again: asked from the background,
        // it would fail at once.
        .task(id: scenePhase) {
            if scenePhase == .active && cover == .lock {
                await container.lock.unlock(reason: LockScreen.reason)
            }
        }
    }

    @ViewBuilder
    private var screens: some View {
        if let current = container.session.session {
            TicketListScreen(container: container, session: current)
                // A new session gets new screens: nothing of the previous one is kept.
                .id(current.token)
        } else {
            LoginScreen(model: container.makeLogin(), sessionModel: container.session)
        }
    }
}
