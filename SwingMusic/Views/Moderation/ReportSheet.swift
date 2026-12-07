import SwiftUI

/// Sheet to report a user or a track: reason + free text (POST /api/complaints).
struct ReportSheet: View {
    enum Target {
        case track(hash: String, title: String, artist: String)
        case user(username: String)

        var type: String {
            switch self {
            case .track: return "track"
            case .user: return "user"
            }
        }

        var id: String {
            switch self {
            case .track(let hash, _, _): return hash
            case .user(let username): return username
            }
        }

        var title: String {
            switch self {
            case .track(_, let title, let artist):
                return artist.isEmpty ? title : "\(artist) — \(title)"
            case .user(let username): return username
            }
        }
    }

    let target: Target

    @Environment(\.dismiss) private var dismiss
    @State private var reason = Moderation.reasons[0]
    @State private var details = ""
    @State private var sending = false
    @State private var error: String?
    @State private var sent = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(target.title).font(.headline)
                }

                if sent {
                    Section {
                        Label(
                            String(localized: "moderation.reportSent", defaultValue: "Thank you. The moderators will look at this report."),
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(.green)
                    }
                } else {
                    Section(header: Text(String(localized: "moderation.reportReason", defaultValue: "Reason"))) {
                        Picker(String(localized: "moderation.reportReason", defaultValue: "Reason"), selection: $reason) {
                            ForEach(Moderation.reasons, id: \.self) { r in
                                Text(reasonLabel(r)).tag(r)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                    Section(header: Text(String(localized: "moderation.reportDetails", defaultValue: "Details (optional)"))) {
                        TextEditor(text: $details)
                            .frame(minHeight: 100)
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
                                Text(String(localized: "moderation.reportSend", defaultValue: "Send report"))
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .disabled(sending)
                    }
                }
            }
            .navigationTitle(String(localized: "moderation.report", defaultValue: "Report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(sent ? String(localized: "common.done", defaultValue: "Done") : String(localized: "common.cancel", defaultValue: "Cancel")) { dismiss() }
                }
            }
        }
    }

    private func reasonLabel(_ raw: String) -> String {
        switch raw {
        case "spam": return String(localized: "moderation.reason.spam", defaultValue: "Spam")
        case "abuse": return String(localized: "moderation.reason.abuse", defaultValue: "Abuse or harassment")
        case "copyright": return String(localized: "moderation.reason.copyright", defaultValue: "Copyright")
        default: return String(localized: "moderation.reason.other", defaultValue: "Other")
        }
    }

    private func send() async {
        sending = true
        error = nil
        defer { sending = false }
        do {
            _ = try await Moderation.sendComplaint(
                targetType: target.type,
                targetID: target.id,
                reason: reason,
                details: details.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            withAnimation { sent = true }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
