import AppKit
import Attodo
import SwiftUI

/// How syncing is going, in full: the popover over the sidebar's footer.
/// What went wrong, where, and enough about the account to report it.
struct SyncStatus: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    /// Closes the popover and opens the sign-in sheet.
    let signIn: () -> Void
    @State private var server: String?
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            let problems = store.labelledProblems
            if !problems.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    Label("Couldn't sync everything", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.orange)
                    ForEach(problems, id: \.place) { problem in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(problem.place).font(.system(size: 12, weight: .medium))
                            Text(problem.message)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if let session = model.session, !store.backend.isDemo {
                DisclosureGroup("Details") {
                    VStack(alignment: .leading, spacing: 6) {
                        detail("Account", session.did)
                        if let server { detail("Server", server) }
                        detail("Permissions", session.scope.split(separator: " ").joined(separator: "\n"))
                    }
                    .padding(.top, 6)
                }
                .font(.system(size: 12))
            }
            Divider()
            buttons
        }
        .padding(16)
        .frame(width: 380)
        .task {
            if let session = model.session { server = await session.pds.host() }
        }
    }

    @ViewBuilder
    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(headline).font(.system(size: 13, weight: .semibold))
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var headline: String {
        if store.backend.isDemo { return "Demo network" }
        if model.sessionEnded { return "Signed out" }
        return model.handle ?? "On this Mac"
    }

    private var lines: [String] {
        if store.backend.isDemo {
            return ["attodo's in-memory network, with a simulated friend in two shared lists. Nothing is saved."]
        }
        if model.sessionEnded {
            return ["Your server signed Ortodos out. Your changes are kept here: sign in again to send them."]
        }
        if model.session == nil {
            return ["Your to-dos are kept on this Mac. Sign in with an atproto account, such as your Bluesky account, to sync them."]
        }
        return [syncedLine, pendingLine]
    }

    private var syncedLine: String {
        if store.isSyncing { return "Syncing…" }
        guard let last = store.lastSynced else { return "Not synced yet" }
        return "Last synced " + last.formatted(.relative(presentation: .named))
    }

    private var pendingLine: String {
        switch store.pending {
        case 0: "Every change is sent"
        case 1: "1 change to send"
        case let n: "\(n) changes to send"
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack {
            if model.session != nil || store.backend.isDemo {
                Button(copied ? "Copied" : "Copy Details", action: copy)
                    .help("Copy all of this, to report a problem")
            }
            Spacer()
            if !store.backend.isDemo, model.session == nil || model.sessionEnded {
                Button(model.sessionEnded ? "Sign In Again…" : "Sign In…", action: signIn)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Sync Now") { store.syncNow() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!store.canSync || store.isSyncing)
            }
        }
        .controlSize(.regular)
    }

    private func detail(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Everything shown here, as text.
    private func copy() {
        var text = [headline] + lines
        for problem in store.labelledProblems {
            text.append("\(problem.place): \(problem.message)")
        }
        if let session = model.session {
            text.append("Account: \(session.did)")
            if let server { text.append("Server: \(server)") }
            text.append("Permissions: \(session.scope)")
        }
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        text.append("Ortodos \(version) (\(bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"))")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text.joined(separator: "\n"), forType: .string)
        copied = true
    }
}
