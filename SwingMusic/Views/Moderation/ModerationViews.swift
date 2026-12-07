import SwiftUI

/// My reports and, for admins, the moderation queue (complaints + appeals + bans).
/// Server: src/swingmusic/api/moderation.py
struct MyComplaintsView: View {
    @State private var page = Moderation.Page()
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        List {
            if loading && page.complaints.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            } else if page.complaints.isEmpty {
                Text(String(localized: "moderation.none", defaultValue: "You haven't reported anything yet."))
                    .foregroundStyle(.secondary)
            }
            ForEach(page.complaints) { c in
                VStack(alignment: .leading, spacing: 6) {
                    Text(c.isAppeal
                         ? String(localized: "moderation.targetAppeal", defaultValue: "Ban appeal")
                         : c.targetID)
                        .font(.headline)
                    Text(ModerationText.status(c.status))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if !c.resolution.isEmpty {
                        Text(c.resolution).font(.callout)
                    }
                }
                .padding(.vertical, 4)
            }
            if let error {
                Text(error).foregroundStyle(.red).font(.callout)
            }
        }
        .navigationTitle(String(localized: "moderation.myReports", defaultValue: "My reports"))
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do { page = try await Moderation.myComplaints() }
        catch { self.error = error.localizedDescription }
    }
}

/// Admin queue: open complaints, pending appeals, and current bans.
struct ModerationQueueView: View {
    @State private var tab = 0
    @State private var complaints = Moderation.Page()
    @State private var bans: [Moderation.BanEntry] = []
    @State private var loading = false
    @State private var error: String?
    @State private var note = ""

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text(String(localized: "moderation.tabOpen", defaultValue: "Open")).tag(0)
                Text(String(localized: "moderation.tabAppeals", defaultValue: "Appeals")).tag(1)
                Text(String(localized: "moderation.tabBans", defaultValue: "Bans")).tag(2)
            }
            .pickerStyle(.segmented)
            .padding()

            if loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error {
                Text(error).foregroundStyle(.red).padding()
                Spacer()
            } else if tab == 2 {
                bansList
            } else {
                complaintsList
            }
        }
        .navigationTitle(String(localized: "moderation.title", defaultValue: "Moderation"))
        .task { await load() }
        .onChange(of: tab) { _, _ in Task { await load() } }
    }

    private var complaintsList: some View {
        List {
            ForEach(complaints.complaints) { c in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(c.isAppeal
                             ? String(localized: "moderation.appealFrom", defaultValue: "Appeal from %@").replacingOccurrences(of: "%@", with: c.reporter.isEmpty ? c.targetID : c.reporter)
                             : c.targetID)
                            .font(.headline)
                        Spacer()
                        Text(ModerationText.status(c.status)).font(.caption).foregroundStyle(.secondary)
                    }
                    if !c.reason.isEmpty { Text(c.reason).font(.subheadline) }
                    if !c.details.isEmpty {
                        Text(c.details).font(.callout).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 8) {
                        if c.isAppeal {
                            Button(String(localized: "moderation.unban", defaultValue: "Lift ban")) {
                                Task { await act(c, .unban) }
                            }.buttonStyle(.borderedProminent)
                            Button(String(localized: "moderation.reject", defaultValue: "Reject")) {
                                Task { await act(c, .reject) }
                            }
                        } else {
                            Button(String(localized: "moderation.ban", defaultValue: "Ban")) {
                                Task { await act(c, .ban) }
                            }.buttonStyle(.borderedProminent).tint(.red)
                            Button(String(localized: "moderation.reject", defaultValue: "Reject")) {
                                Task { await act(c, .reject) }
                            }
                            Button(String(localized: "moderation.dismiss", defaultValue: "Close")) {
                                Task { await act(c, .dismiss) }
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var bansList: some View {
        List {
            ForEach(bans) { b in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(b.username).font(.headline)
                        if !b.reason.isEmpty { Text(b.reason).font(.callout) }
                        Text(ModerationText.banTerm(b)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(String(localized: "moderation.unban", defaultValue: "Lift ban")) {
                        Task { await unban(b) }
                    }.buttonStyle(.bordered)
                }
            }
        }
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            switch tab {
            case 0: complaints = try await Moderation.allComplaints(status: "open")
            case 1: complaints = try await Moderation.allComplaints(status: "appeal")
            default: bans = try await Moderation.bans()
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func act(_ c: Complaint, _ action: Moderation.ResolveAction) async {
        do {
            try await Moderation.resolve(c.id, action: action, note: note)
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func unban(_ b: Moderation.BanEntry) async {
        do {
            try await Moderation.unban(username: b.username)
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

enum ModerationText {
    static func status(_ s: Complaint.Status) -> String {
        switch s {
        case .open: return String(localized: "moderation.status.open", defaultValue: "open")
        case .appeal: return String(localized: "moderation.status.appeal", defaultValue: "appeal")
        case .resolved: return String(localized: "moderation.status.resolved", defaultValue: "resolved")
        case .rejected: return String(localized: "moderation.status.rejected", defaultValue: "rejected")
        case .unknown: return ""
        }
    }

    static func banTerm(_ b: Moderation.BanEntry) -> String {
        guard let until = b.until else {
            return String(localized: "moderation.banPermanent", defaultValue: "permanent")
        }
        let date = Date(timeIntervalSince1970: TimeInterval(until))
        return String(localized: "moderation.banUntil", defaultValue: "until \(date.formatted(date: .abbreviated, time: .shortened))")
    }
}
