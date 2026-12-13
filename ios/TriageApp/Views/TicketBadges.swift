import SwiftUI
import TriageDomain

/// The priority of a ticket: its label from the server, coloured by level. The colour is never
/// the only sign: the label is always written.
struct PriorityBadge: View {
    let priority: TicketPriority

    var body: some View {
        Text(priority.label)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: Capsule())
    }

    private var color: Color {
        switch priority.level {
        case .critical:
            .red
        case .high:
            .orange
        case .normal:
            .blue
        case .low, .unknown:
            .gray
        }
    }
}

struct LateBadge: View {
    var body: some View {
        Label("En retard", systemImage: "exclamationmark.circle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.red)
    }
}
