import SwiftUI
import TriageDomain
import TriagePresentation

/// The tickets assigned to the technician, filtered on a status, with the next pages on demand.
struct TicketListScreen: View {
    let container: AppContainer
    let session: Session

    @State private var model: TicketListViewModel

    init(container: AppContainer, session: Session) {
        self.container = container
        self.session = session
        _model = State(initialValue: container.makeTicketList(for: session))
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Mes tickets")
                .navigationDestination(for: Int.self) { id in
                    TicketDetailScreen(model: container.makeTicketDetail(id: id, for: session))
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        filterMenu
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        accountMenu
                    }
                }
                .refreshable { await model.refresh() }
                // Each return to the list reloads it: a status changed in the detail shows here.
                .task { await model.refresh() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView("Chargement…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            ContentUnavailableView("Aucun ticket ne vous est assigné.", systemImage: "tray")
        case .failed(let error):
            ContentUnavailableView {
                Label("Liste indisponible", systemImage: "wifi.exclamationmark")
            } description: {
                error.text
            } actions: {
                Button("Réessayer") {
                    Task { await model.load() }
                }
            }
        case .loaded:
            list
        }
    }

    private var list: some View {
        List {
            if let error = model.actionError {
                ErrorBanner(error: error)
            }

            ForEach(model.tickets) { ticket in
                NavigationLink(value: ticket.id) {
                    TicketRow(ticket: ticket)
                }
                .task { await model.loadMoreIfNeeded(after: ticket) }
            }

            if model.isLoadingNextPage {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityIdentifier("tickets.list")
    }

    private var accountMenu: some View {
        Menu {
            Toggle(
                "Verrouiller avec Face ID",
                isOn: Binding(
                    get: { container.lock.isEnabled },
                    set: { container.lock.setEnabled($0) }
                )
            )
            // Without a passcode on the iPhone, nothing could unlock the application.
            .disabled(!container.lock.isAvailable)
            Button("Déconnexion", role: .destructive) {
                Task { await container.session.logOut() }
            }
            .accessibilityIdentifier("tickets.logout")
        } label: {
            Label("Compte", systemImage: "person.crop.circle")
        }
        .accessibilityIdentifier("tickets.account")
    }

    private var filterMenu: some View {
        Menu {
            Picker(
                "Statut",
                selection: Binding(
                    get: { model.filter },
                    set: { filter in Task { await model.select(filter: filter) } }
                )
            ) {
                Text("Tous les statuts").tag(TicketStatusFilter?.none)
                ForEach(TicketStatusFilter.allCases, id: \.self) { filter in
                    filter.text.tag(TicketStatusFilter?.some(filter))
                }
            }
        } label: {
            Label("Filtrer", systemImage: "line.3.horizontal.decrease.circle")
        }
        .accessibilityIdentifier("tickets.filter")
    }
}

/// One ticket of the list. VoiceOver reads it as a single element.
private struct TicketRow: View {
    let ticket: TicketSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ticket.title)
                .font(.headline)
            HStack(spacing: 8) {
                Text(ticket.status.label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let priority = ticket.priority {
                    PriorityBadge(priority: priority)
                }
                if ticket.isLate {
                    LateBadge()
                }
            }
            Text(ticket.requester.name)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ticket.\(ticket.id)")
    }
}

extension TicketStatusFilter {
    /// The filters are the statuses the server knows; their labels are those of the web site.
    var text: Text {
        switch self {
        case .assigned:
            Text("Assigné")
        case .inProgress:
            Text("En cours")
        case .waitingUser:
            Text("En attente utilisateur")
        case .resolved:
            Text("Résolu")
        case .closed:
            Text("Clos")
        }
    }
}
