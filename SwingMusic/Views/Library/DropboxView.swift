import SwiftUI

// Страница «Загрузки по ссылке»: кидаешь ссылку на SoundCloud или Яндекс Музыку,
// сервер сам качает треки, ставит теги, обложки и лирику, дубликаты пропускает.
struct DropboxView: View {
    @Environment(AppState.self) var state
    @State private var link = ""
    @State private var jobs: [DropJob] = []
    @State private var sending = false
    @State private var errorText: String?
    @FocusState private var fieldFocused: Bool

    private var canSend: Bool {
        !sending && link.trimmingCharacters(in: .whitespacesAndNewlines).count > 8
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                inputCard
                if let errorText {
                    Text(errorText)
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
        .navigationTitle("Download by link")
        .navigationBarTitleDisplayMode(.large)
        .task { await refresh(initial: true) }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paste a SoundCloud or Yandex Music link: a track, an album or a playlist.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                TextField("https://…", text: $link)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .focused($fieldFocused)
                    .onSubmit { Task { await send() } }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    Task { await send() }
                } label: {
                    if sending {
                        ProgressView().controlSize(.small).frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "arrow.down.circle.fill").font(.system(size: 26))
                    }
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .tint(.accentColor)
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
                        jobRow(job)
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

    private func jobRow(_ job: DropJob) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: icon(for: job))
                    .foregroundStyle(color(for: job))
                Text(title(for: job))
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer()
                Text(summary(for: job))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let first = job.tracks?.first {
                Text([first.artist, first.title].compactMap { $0 }.joined(separator: " — "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let err = job.error, !err.isEmpty {
                Text(err).font(.caption2).foregroundStyle(.red).lineLimit(2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func icon(for job: DropJob) -> String {
        if job.isFailed { return "exclamationmark.triangle.fill" }
        if job.isBusy { return "arrow.down.circle" }
        return "checkmark.circle.fill"
    }

    private func color(for job: DropJob) -> Color {
        if job.isFailed { return .red }
        if job.isBusy { return .accentColor }
        return .green
    }

    private func title(for job: DropJob) -> String {
        guard let url = job.url, let host = URL(string: url)?.host else { return job.id }
        return host.replacingOccurrences(of: "www.", with: "")
    }

    private func summary(for job: DropJob) -> String {
        if job.isFailed { return "failed" }
        if job.isBusy { return "working…" }
        let done = job.doneCount
        let skipped = job.skippedCount
        if skipped > 0 { return "\(done) done · \(skipped) skipped" }
        return "\(done) done"
    }

    private func send() async {
        let url = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }
        sending = true
        errorText = nil
        do {
            _ = try await API.shared.startDrop(url: url)
            link = ""
            fieldFocused = false
            await refresh(initial: true)
        } catch {
            errorText = "Could not send the link: \(error.localizedDescription)"
        }
        sending = false
    }

    private func refresh(initial: Bool = false) async {
        do {
            jobs = try await API.shared.dropJobs()
        } catch {
            if initial { errorText = "Could not load jobs: \(error.localizedDescription)" }
            return
        }
        // Пока задача идёт — подтягиваем прогресс.
        while jobs.contains(where: \.isBusy) {
            try? await Task.sleep(for: .seconds(3))
            if let fresh = try? await API.shared.dropJobs() { jobs = fresh }
        }
    }
}
