import SwiftUI

/// Shown instead of the form when the server refuses the sign-in with 403 "banned":
/// the ban reason, and a form to appeal (POST /api/complaints/appeal).
struct BannedNotice: View {
    var reason: String
    /// What was typed into the login form; pre-fills the appeal.
    var login: String
    var onDismiss: () -> Void

    @State private var showAppeal = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "hand.raised.fill")
                    .font(.title2)
                    .foregroundStyle(.red)
                Text(String(localized: "moderation.banned", defaultValue: "This account is banned"))
                    .font(.title3.weight(.semibold))
            }

            Text(reason)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                showAppeal = true
            } label: {
                Label(String(localized: "moderation.appeal", defaultValue: "Appeal"), systemImage: "envelope")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button(String(localized: "login.back", defaultValue: "Back"), action: onDismiss)
                .frame(maxWidth: .infinity)
        }
        .padding(20)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .sheet(isPresented: $showAppeal) {
            AppealSheet(initialLogin: login)
        }
    }
}

/// The appeal form: a reason (2..2000 chars) sent without a token. The server
/// always answers 202, so success means "the moderator will see it".
struct AppealSheet: View {
    var initialLogin: String = ""

    @Environment(\.dismiss) private var dismiss
    @State private var login = ""
    @State private var reason = ""
    @State private var sending = false
    @State private var error: String?
    @State private var sent = false

    private var input: BanAppeal.Input { .init(login: login, reason: reason) }

    var body: some View {
        NavigationStack {
            Form {
                if sent {
                    Section {
                        Label(
                            String(localized: "moderation.appealSent", defaultValue: "Your appeal was sent. A moderator will look at it and answer by e-mail."),
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(.green)
                    }
                } else {
                    Section(header: Text(String(localized: "moderation.appealLogin", defaultValue: "Your user name or e-mail"))) {
                        TextField("user@example.com", text: $login)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    Section(header: Text(String(localized: "moderation.appealReason", defaultValue: "Why should the ban be lifted?"))) {
                        TextEditor(text: $reason)
                            .frame(minHeight: 120)
                            .overlay(alignment: .topLeading) {
                                if reason.isEmpty {
                                    Text(String(localized: "moderation.appealPlaceholder", defaultValue: "Tell us what happened."))
                                        .foregroundStyle(.secondary)
                                        .padding(.top, 8)
                                        .padding(.leading, 5)
                                        .allowsHitTesting(false)
                                }
                            }
                    }
                    if let error {
                        Section { Text(error).foregroundStyle(.red).font(.callout) }
                    }
                    Section {
                        Button {
                            Task { await send() }
                        } label: {
                            if sending {
                                ProgressView().frame(maxWidth: .infinity)
                            } else {
                                Text(String(localized: "moderation.appealSend", defaultValue: "Send appeal"))
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .disabled(sending || BanAppeal.validate(input) != nil)
                    }
                }
            }
            .navigationTitle(String(localized: "moderation.appeal", defaultValue: "Appeal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(sent ? String(localized: "common.done", defaultValue: "Done") : String(localized: "common.cancel", defaultValue: "Cancel")) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                if login.isEmpty { login = initialLogin.trimmingCharacters(in: .whitespaces) }
            }
        }
    }

    private func send() async {
        if let problem = BanAppeal.validate(input) {
            error = problem
            return
        }
        sending = true
        error = nil
        defer { sending = false }
        do {
            _ = try await BanAppeal.send(input)
            withAnimation { sent = true }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
