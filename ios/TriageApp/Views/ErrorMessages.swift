import SwiftUI
import TriageDomain
import TriagePresentation

/// The sentence shown for each error. A message written by the server is shown as it is.
extension ScreenError {
    var text: Text {
        switch self {
        case .offline:
            Text("Serveur injoignable. Vérifiez votre connexion, puis réessayez.")
        case .rateLimited(let retryAfterSeconds?) where retryAfterSeconds > 0:
            Text("Trop de tentatives. Patientez \(Self.delay(retryAfterSeconds)) avant de réessayer.")
        case .rateLimited:
            Text("Trop de tentatives. Patientez un moment avant de réessayer.")
        case .forbidden(let message):
            message.isEmpty ? Text("Action non autorisée.") : Text(verbatim: message)
        case .notFound:
            Text("Ce ticket est introuvable.")
        case .invalid(let message, let fieldErrors):
            // The first error of a field is the most precise sentence of the server.
            Text(verbatim: fieldErrors.values.first?.first ?? message)
        case .rejected(let issue):
            issue.text
        case .server:
            Text("Le serveur a rencontré une erreur. Réessayez plus tard.")
        case .storageUnavailable:
            Text("Le trousseau de l'iPhone est inaccessible. Déverrouillez-le, puis réessayez.")
        case .unexpected:
            Text("Réponse inattendue du serveur.")
        }
    }

    /// The delay asked by the server, in words: "45 secondes", "1 minute, 30 secondes".
    private static func delay(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}

extension ValidationIssue {
    var text: Text {
        switch self {
        case .emailRequired:
            Text("Saisissez votre adresse e-mail.")
        case .passwordRequired:
            Text("Saisissez votre mot de passe.")
        case .messageTooShort:
            Text("Le message doit contenir au moins 2 caractères.")
        case .messageTooLong:
            Text("Le message ne doit pas dépasser 5 000 caractères.")
        }
    }
}

/// An error under a form or above a list, read by VoiceOver as soon as it appears.
struct ErrorBanner: View {
    let error: ScreenError

    var body: some View {
        Label {
            error.text
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
        }
        .font(.callout)
        .foregroundStyle(.red)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier("error")
    }
}
