import SwiftUI
import TriagePresentation

/// Logging in, with the code of the two-factor authentication once the server asks for it.
struct LoginScreen: View {
    @State private var model: LoginViewModel
    let sessionModel: SessionModel

    @FocusState private var focus: Field?

    private enum Field {
        case email
        case password
        case code
    }

    init(model: LoginViewModel, sessionModel: SessionModel) {
        _model = State(initialValue: model)
        self.sessionModel = sessionModel
    }

    var body: some View {
        NavigationStack {
            Form {
                if sessionModel.didExpire {
                    Section {
                        Label("Votre session a expiré. Reconnectez-vous.", systemImage: "clock.badge.exclamationmark")
                    }
                }

                Section {
                    TextField("Adresse e-mail", text: $model.email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .email)
                        .onSubmit { focus = .password }
                        .accessibilityIdentifier("login.email")

                    SecureField("Mot de passe", text: $model.password)
                        .textContentType(.password)
                        .submitLabel(model.needsCode ? .next : .go)
                        .focused($focus, equals: .password)
                        .onSubmit {
                            if model.needsCode {
                                focus = .code
                            } else {
                                submit()
                            }
                        }
                        .accessibilityIdentifier("login.password")

                    if model.needsCode {
                        TextField("Code de double authentification", text: $model.code)
                            .textContentType(.oneTimeCode)
                            .keyboardType(.numberPad)
                            .focused($focus, equals: .code)
                            .accessibilityIdentifier("login.code")
                    }
                } footer: {
                    Text("Application du technicien")
                }

                if let error = model.error {
                    Section {
                        ErrorBanner(error: error)
                    }
                }

                Section {
                    Button(action: submit) {
                        HStack {
                            Text("Se connecter")
                            if model.isSubmitting {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(model.isSubmitting)
                    .accessibilityIdentifier("login.submit")
                }
            }
            .navigationTitle("Triage")
            .onChange(of: model.needsCode) { _, needsCode in
                if needsCode {
                    focus = .code
                }
            }
        }
    }

    private func submit() {
        Task {
            if let session = await model.submit() {
                sessionModel.didLogIn(session)
            }
        }
    }
}
