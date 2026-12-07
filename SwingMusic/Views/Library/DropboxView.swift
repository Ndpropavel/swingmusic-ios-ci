import SwiftUI

// "Download by link": paste a SoundCloud or Yandex Music link and the server downloads the tracks,
// tags them, adds covers and lyrics, and skips duplicates. Progress comes from /api/drop.
struct DropboxView: View {
    @Environment(AppState.self) var state
    @State private var link = ""
    @State private var jobs: [DropJob] = []
    @State private var sending = false
    @State private var errorText: String?
    @State private var openedJob: String?
    @FocusState private var fieldFocused: Bool

    private var canSend: Bool { !sending && API.isDropLink(link) }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                inputCard
                if let errorText {
                    Label(errorText, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .padding(.horizontal, 16)
                }
                jobsSection
            }
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .background { AmbientBackground() }
        .navigationTitle(Text("Download by link"))
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $openedJob) { id in
            DropJobDetailView(jobID: id)
        }
        .refreshable { await reload(reportErrors: true) }
        .task { await pollWhileBusy() }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paste a SoundCloud or Yandex Music link: a track, an album or a playlist.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                TextField(text: $link, prompt: Text(verbatim: "https://…")) { Text("Link") }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .focused($fieldFocused)
                    .submitLabel(.go)
                    .onSubmit { Task { await send() } }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                if link.isEmpty {
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { link = first.trimmingCharacters(in: .whitespacesAndNewlines) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                } else {
                    Button {
                        Task { await send() }
                    } label: {
                        if sending {
                            ProgressView().controlSize(.small).frame(width: 26, height: 26)
                        } else {
                            Image(systemName: "arrow.down.circle.fill").font(.system(size: 26))
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(canSend ? Color.appAccent : Color.secondary)
                    .disabled(!canSend)
                    .accessibilityLabel(Text("Download"))
                }
            }

            Text("Duplicates are skipped, tags, covers and lyrics are filled in.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(.primary.opacity(0.06), lineWidth: 0.5))
        .padding(.horizontal, 16)
    }

    private var jobsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Recent jobs")
                    .font(.system(size: 20, weight: .bold))
                Spacer()
                if jobs.contains(where: \.isBusy) {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            if jobs.isEmpty {
                Text("No downloads yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 0) {
                    ForEach(jobs) { job in
                        Button { openedJob = job.id } label: { DropJobRow(job: job) }
                            .buttonStyle(.plain)
                        if job.id != jobs.last?.id {
                            Divider().padding(.leading, 16)
                        }
                    }
                }
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.primary.opacity(0.06), lineWidth: 0.5))
                .padding(.horizontal, 16)
            }
        }
    }

    private func send() async {
        let url = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }
        sending = true
        errorText = nil
        defer { sending = false }
        do {
            let id = try await API.shared.startDrop(url: url)
            link = ""
            fieldFocused = false
            await reload(reportErrors: false)
            openedJob = id
        } catch {
            errorText = String(localized: "drop.sendFailed", defaultValue: "Could not send the link: \(error.localizedDescription)")
        }
    }

    private func reload(reportErrors: Bool) async {
        do {
            jobs = try await API.shared.dropJobs()
            if reportErrors { errorText = nil }
        } catch {
            if reportErrors || jobs.isEmpty {
                errorText = String(localized: "drop.loadFailed", defaultValue: "Could not load jobs: \(error.localizedDescription)")
            }
        }
    }

    /// Lists the jobs, then keeps the list fresh while any of them is still running.
    private func pollWhileBusy() async {
        await reload(reportErrors: true)
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(jobs.contains(where: \.isBusy) ? 2 : 10))
            if Task.isCancelled { return }
            await reload(reportErrors: false)
        }
    }
}

private struct DropJobRow: View {
    let job: DropJob

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                DropStateIcon(job: job)
                Text(job.host)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer()
                Text(DropText.summary(job))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            if job.isBusy {
                if let p = job.progress {
                    ProgressView(value: p).tint(Color.appAccent)
                } else {
                    ProgressView().progressViewStyle(.linear).tint(Color.appAccent)
                }
            }
            if let err = job.error {
                Text(err).font(.caption2).foregroundStyle(.red).lineLimit(2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct DropStateIcon: View {
    let job: DropJob

    var body: some View {
        Image(systemName: job.isFailed ? "exclamationmark.triangle.fill"
              : job.isBusy ? "arrow.down.circle" : "checkmark.circle.fill")
            .foregroundStyle(job.isFailed ? Color.red : job.isBusy ? Color.appAccent : Color.green)
            .accessibilityLabel(Text(DropText.state(job)))
    }
}

enum DropText {
    static func state(_ job: DropJob) -> String {
        switch job.state {
        case .queued: String(localized: "drop.state.queued", defaultValue: "Queued")
        case .resolving: String(localized: "drop.state.resolving", defaultValue: "Reading the link…")
        case .downloading: String(localized: "drop.state.downloading", defaultValue: "Downloading")
        case .finished: String(localized: "drop.state.finished", defaultValue: "Finished")
        case .error: String(localized: "drop.state.error", defaultValue: "Failed")
        case nil: job.stateRaw
        }
    }

    static func summary(_ job: DropJob) -> String {
        if job.isFailed { return state(job) }
        if job.isBusy {
            guard job.total > 0 else { return state(job) }
            return String(localized: "drop.progress", defaultValue: "\(job.done) of \(job.total)")
        }
        var parts = [String(localized: "drop.count.done", defaultValue: "\(job.doneCount) added")]
        if job.skippedCount > 0 {
            parts.append(String(localized: "drop.count.skipped", defaultValue: "\(job.skippedCount) skipped"))
        }
        if job.failedCount > 0 {
            parts.append(String(localized: "drop.count.failed", defaultValue: "\(job.failedCount) failed"))
        }
        return parts.joined(separator: " · ")
    }

    static func trackStatus(_ track: DropTrack) -> String {
        switch track.status {
        case .wait: String(localized: "drop.track.wait", defaultValue: "Waiting")
        case .done: String(localized: "drop.track.done", defaultValue: "Added")
        case .skip: String(localized: "drop.track.skip", defaultValue: "Skipped")
        case .error: String(localized: "drop.track.error", defaultValue: "Failed")
        }
    }
}

/// One job, track by track (GET /api/drop/<id>), refreshed while it runs.
struct DropJobDetailView: View {
    @Environment(AppState.self) private var state
    let jobID: String
    @State private var job: DropJob?
    @State private var errorText: String?

    var body: some View {
        List {
            if let job {
                Section {
                    LabeledContent { Text(DropText.state(job)) } label: { Text("Status") }
                    if job.total > 0 {
                        LabeledContent { Text(DropText.summary(job)) } label: { Text("Tracks") }
                    }
                    if job.isBusy {
                        if let p = job.progress {
                            ProgressView(value: p).tint(Color.appAccent)
                        } else {
                            ProgressView().progressViewStyle(.linear).tint(Color.appAccent)
                        }
                    }
                    if let err = job.error {
                        Text(err).foregroundStyle(.red)
                    }
                    if let url = URL(string: job.url) {
                        Link(destination: url) {
                            Text(job.url).lineLimit(2).font(.footnote)
                        }
                    }
                }
                if let tracks = job.tracks, !tracks.isEmpty {
                    Section {
                        ForEach(tracks) { track in
                            trackRow(track)
                        }
                    } header: {
                        Text("Tracks")
                    }
                }
            } else if let errorText {
                Text(errorText).foregroundStyle(.secondary)
            } else {
                HStack { Spacer(); ProgressView(); Spacer() }
            }
        }
        .navigationTitle(Text(job?.host ?? String(localized: "drop.job", defaultValue: "Download")))
        .navigationBarTitleDisplayMode(.inline)
        .task { await poll() }
    }

    private func trackRow(_ track: DropTrack) -> some View {
        HStack(alignment: .top, spacing: 10) {
            trackIcon(track)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title.isEmpty ? "—" : track.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                if !track.artist.isEmpty {
                    Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if !track.reason.isEmpty {
                    Text(track.reason).font(.caption2).foregroundStyle(track.status == .error ? Color.red : Color.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(DropText.trackStatus(track)))
    }

    @ViewBuilder
    private func trackIcon(_ track: DropTrack) -> some View {
        switch track.status {
        case .wait:
            if job?.state == .downloading {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "clock").foregroundStyle(.secondary)
            }
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .skip:
            Image(systemName: "arrow.uturn.right.circle").foregroundStyle(.secondary)
        case .error:
            Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
        }
    }

    private func poll() async {
        var finishedHandled = false
        while !Task.isCancelled {
            do {
                let fresh = try await API.shared.dropJob(jobID)
                job = fresh
                errorText = nil
                if !fresh.isBusy {
                    // New tracks are in the library now (the server rescans after a job).
                    if !finishedHandled, fresh.doneCount > 0 {
                        finishedHandled = true
                        await state.loadAlbums(force: true)
                        await state.loadArtists(force: true)
                    }
                    return
                }
            } catch {
                if job == nil { errorText = error.localizedDescription }
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }
}
