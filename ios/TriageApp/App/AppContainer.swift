import Foundation
import TriageApplication
import TriageDomain
import TriageHTTP
import TriagePresentation
import UIKit

/// The composition root: the only place that knows which adapter implements which port.
@MainActor
final class AppContainer {
    let session: SessionModel
    let lock: AppLock

    private let api: TriageAPIClient
    private let store: any CredentialStore
    private let keeper: SessionKeeper

    init(
        baseURL: URL,
        http: any HTTPClient = URLSessionHTTPClient(),
        store: any CredentialStore,
        lock: AppLock = AppLock()
    ) {
        let api = TriageAPIClient(baseURL: baseURL, http: http)
        let keeper = SessionKeeper(store: store)
        self.api = api
        self.store = store
        self.keeper = keeper
        self.lock = lock
        self.session = SessionModel(
            restoreSession: RestoreSession(keeper: keeper),
            logOut: LogOut(gateway: api, store: store)
        )
    }

    /// The container of the running application: the address of the API comes from Info.plist
    /// (local server in Debug, HTTPS server in Release), the session from the Keychain.
    static func live() -> AppContainer {
        guard
            let value = Bundle.main.object(forInfoDictionaryKey: "TriageAPIBaseURL") as? String,
            let baseURL = URL(string: value)
        else {
            preconditionFailure("TriageAPIBaseURL is missing from Info.plist: see ios/project.yml.")
        }

        let store = KeychainCredentialStore()
        #if DEBUG
            // The journey on the simulator (TriageAppUITests) starts from the login screen.
            if ProcessInfo.processInfo.arguments.contains("-reset-session") {
                try? store.clear()
            }
        #endif
        let container = AppContainer(baseURL: baseURL, store: store)
        container.session.restore()
        return container
    }

    func makeLogin() -> LoginViewModel {
        LoginViewModel(logIn: LogIn(gateway: api, store: store), deviceName: UIDevice.current.name)
    }

    func makeTicketList(for current: Session) -> TicketListViewModel {
        TicketListViewModel(
            listMyTickets: ListMyTickets(gateway: api, keeper: keeper),
            onSessionExpired: expiry(of: current)
        )
    }

    func makeTicketDetail(id: Int, for current: Session) -> TicketDetailViewModel {
        TicketDetailViewModel(
            ticketID: id,
            showTicket: ShowTicket(gateway: api, keeper: keeper),
            changeTicketStatus: ChangeTicketStatus(gateway: api, keeper: keeper),
            postMessage: PostMessage(gateway: api, keeper: keeper),
            onSessionExpired: expiry(of: current)
        )
    }

    /// A screen built for a session ends that session only, never one opened since.
    private func expiry(of current: Session) -> @MainActor () -> Void {
        let token = current.token
        return { [weak session = self.session] in
            session?.sessionDidExpire(for: token)
        }
    }
}
