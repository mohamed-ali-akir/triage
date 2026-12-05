import SwiftUI
import TriageDomain
import TriagePresentation

/// One ticket: what it is about, its thread, the statuses the server allows, and the answer.
struct TicketDetailScreen: View {
    @State private var model: TicketDetailViewModel

    init(model: TicketDetailViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        content
            .navigationTitle("Ticket")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let detail = model.detail, !detail.allowedStatuses.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        statusMenu(detail.allowedStatuses)
                    }
                }
            }
            .refreshable { await model.load() }
            .task { await model.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView("Chargement…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let error):
            ContentUnavailableView {
                Label("Ticket indisponible", systemImage: "exclamationmark.triangle")
            } description: {
                error.text
            } actions: {
                Button("Réessayer") {
                    Task { await model.load() }
                }
            }
        case .loaded(let detail):
            loaded(detail)
        }
    }

    private func loaded(_ detail: TicketDetail) -> some View {
        List {
            if let error = model.actionError {
                ErrorBanner(error: error)
            }

            Section {
                TicketHeader(summary: detail.summary)
                Text(detail.description)
                    .accessibilityIdentifier("ticket.description")
            }

            Section("Discussion") {
                if detail.earlierMessagesCount > 0 {
                    Label(
                        "Messages plus anciens, à lire sur le site : \(detail.earlierMessagesCount.formatted())",
                        systemImage: "clock.arrow.circlepath"
                    )
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("ticket.earlierMessages")
                }
                if detail.messages.isEmpty {
                    Text("Aucun message pour le moment.")
                        .foregroundStyle(.secondary)
                }
                ForEach(detail.messages) { message in
                    MessageRow(message: message)
                }
            }

            Section {
                if model.canReply {
                    composer
                } else {
                    Label("Ce ticket est clos : la discussion est fermée.", systemImage: "lock")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var composer: some View {
        Group {
            TextField("Votre message", text: $model.draft, axis: .vertical)
                .lineLimit(3...8)
                .accessibilityIdentifier("ticket.draft")

            if model.canWriteInternalNote {
                Toggle("Note interne (invisible du demandeur)", isOn: $model.isInternal)
                    .accessibilityIdentifier("ticket.internal")
            }

            Button {
                Task { await model.send() }
            } label: {
                HStack {
                    model.isSending ? Text("Envoi…") : Text("Envoyer")
                    if model.isSending {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(!model.canSend)
            .accessibilityIdentifier("ticket.send")
        }
    }

    private func statusMenu(_ statuses: [TicketStatus]) -> some View {
        Menu {
            ForEach(statuses, id: \.value) { status in
                Button(status.label) {
                    Task { await model.changeStatus(to: status) }
                }
                .accessibilityIdentifier("status.\(status.value)")
            }
        } label: {
            if model.isChangingStatus {
                ProgressView()
            } else {
                Label("Changer le statut", systemImage: "arrow.triangle.swap")
            }
        }
        .disabled(model.isWorking)
        .accessibilityIdentifier("ticket.status")
    }
}

private struct TicketHeader: View {
    let summary: TicketSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(summary.title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                Text(summary.status.label)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("ticket.status.label")
                if let priority = summary.priority {
                    PriorityBadge(priority: priority)
                }
                if summary.isLate {
                    LateBadge()
                }
            }
            LabeledContent("Demandeur", value: summary.requester.name)
            if let category = summary.category {
                LabeledContent("Catégorie", value: category.name)
            }
            LabeledContent("Créé le") {
                Text(summary.createdAt, format: .dateTime.day().month().year().hour().minute())
            }
            if let deadline = summary.resolveDeadline {
                LabeledContent("Échéance") {
                    Text(deadline, format: .dateTime.day().month().hour().minute())
                }
            }
        }
        .font(.subheadline)
    }
}

private struct MessageRow: View {
    let message: Message

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(message.author.name)
                    .font(.subheadline.weight(.semibold))
                if message.isInternal {
                    Label("Note interne", systemImage: "eye.slash")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Spacer()
                Text(message.createdAt, format: .dateTime.day().month().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(message.body)
        }
        .padding(.vertical, 2)
        .listRowBackground(message.isInternal ? Color.orange.opacity(0.08) : nil)
        .accessibilityElement(children: .combine)
    }
}
