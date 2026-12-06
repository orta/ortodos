import Attodo
import SwiftUI

struct SidebarView: View {
    @Environment(Store.self) private var store

    var body: some View {
        List(selection: Binding<ListID?>(
            get: { store.list },
            set: { if let list = $0 { store.list = list } }
        )) {
            Section {
                SidebarItem(list: .inbox, count: store.inboxCount)
            }
            Section {
                SidebarItem(list: .today, count: store.todayCount, due: store.dueCount)
                SidebarItem(list: .upcoming)
                SidebarItem(list: .anytime)
                SidebarItem(list: .someday)
            }
            Section {
                SidebarItem(list: .logbook)
                SidebarItem(list: .trash)
            }
            if !store.sharedSpaces.isEmpty {
                Section("Shared Lists") {
                    ForEach(store.sharedSpaces, id: \.space) { info in
                        SidebarItem(
                            list: .space(info.space),
                            title: info.title,
                            count: store.rows(of: .space(info.space)).filter(\.isOpen).count,
                            readOnly: info.readOnly
                        )
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SyncFooter()
        }
    }
}

private struct SidebarItem: View {
    @Environment(Store.self) private var store
    let list: ListID
    var title: String?
    var count = 0
    var due = 0
    var readOnly = false
    @State private var targeted = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: list.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(list.color)
                .frame(width: 20)
            Text(title ?? list.title)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
            if readOnly {
                Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(.tertiary)
            }
            Spacer(minLength: 4)
            if due > 0 {
                Text("\(due)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Theme.deadline))
            }
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 1)
        .tag(list)
        .listRowBackground(
            RoundedRectangle(cornerRadius: 6)
                .fill(targeted ? Theme.checked.opacity(0.25) : .clear)
                .padding(.horizontal, 10)
        )
        .dropDestination(for: String.self) { items, _ in
            store.drop(items, on: list)
        } isTargeted: { targeted = $0 }
    }
}

/// Where the to-dos live and how syncing is going, under the lists.
private struct SyncFooter: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @State private var signingIn = false

    var body: some View {
        @Bindable var store = store
        HStack(spacing: 7) {
            // The status, which opens the popover with all of it.
            Button {
                store.syncStatusShown.toggle()
            } label: {
                HStack(spacing: 7) {
                    icon
                    VStack(alignment: .leading, spacing: 0) {
                        Text(headline).font(.system(size: 11.5, weight: .medium))
                        if let detail {
                            Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(problems.map { "\($0)\n\nClick for details" } ?? "Sync status")
            .popover(isPresented: $store.syncStatusShown, arrowEdge: .top) {
                SyncStatus {
                    store.syncStatusShown = false
                    // After the popover has gone, or the sheet won't show.
                    Task { @MainActor in signingIn = true }
                }
            }
            if model.session == nil || model.sessionEnded, !store.backend.isDemo {
                Button(model.sessionEnded ? "Sign In Again" : "Sign In") { signingIn = true }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11, weight: .medium))
                    .help("Sign in with an atproto account to sync")
            } else if store.canSync {
                Button {
                    store.syncNow()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .disabled(store.isSyncing)
                .help("Sync Now (⌃⌘S)")
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .sheet(isPresented: $signingIn) { SignInView() }
    }

    private var problems: String? {
        let all = store.problems.values.sorted()
        return all.isEmpty ? nil : all.joined(separator: "\n")
    }

    @ViewBuilder
    private var icon: some View {
        if store.isSyncing {
            ProgressView().controlSize(.mini).frame(width: 16)
        } else if problems != nil {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).frame(width: 16)
        } else {
            Image(systemName: store.canSync ? "checkmark.icloud" : "internaldrive").frame(width: 16)
        }
    }

    private var headline: String {
        if model.sessionEnded { return "Signed out" }
        if !store.canSync { return "On this Mac" }
        if store.isSyncing { return "Syncing…" }
        if problems != nil { return "Couldn't sync everything" }
        return store.backend.isDemo ? "Demo network" : (model.handle ?? "Synced")
    }

    private var detail: String? {
        if model.sessionEnded { return "Sign in again to send your changes" }
        if !store.canSync { return "Not syncing: no account" }
        if store.pending > 0 { return "\(store.pending) change\(store.pending == 1 ? "" : "s") to send" }
        if let last = store.lastSynced {
            return "Synced " + last.formatted(.relative(presentation: .named))
        }
        return nil
    }
}
