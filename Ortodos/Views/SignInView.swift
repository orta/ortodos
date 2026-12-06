import AttodoAtproto
import SwiftUI

/// Signing in with an atproto account: in a sheet over the window, or in the
/// person's own browser, which comes back to Ortodos when they're done.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.dismiss) private var dismiss
    @State private var handle = ""
    @State private var attempt: Task<Void, Never>?
    /// The browser being waited on, while signing in through one.
    @State private var waitingOn: String?
    private let browsers = AtprotoAuth.browsers

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sign in to sync").font(.title2.bold())
            Text("Use your Bluesky account, or any account on the Atmosphere. Ortodos keeps your to-dos in it, so they sync between your Macs and other attodo apps, and you can share lists with your groups.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextField("Handle", text: $handle, prompt: Text("you.bsky.social"))
                .textFieldStyle(.roundedBorder)
                .disabled(model.signingIn)
                .onSubmit { start(browser: nil, inSheet: true) }

            if let error = model.signInError {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            if model.signingIn {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(waitingOn.map { "Finish signing in in \($0)…" } ?? "Signing in…").foregroundStyle(.secondary)
                }
            }

            HStack {
                Menu("Use a Browser") {
                    ForEach(browsers) { browser in
                        Button(browser.name) { start(browser: browser, inSheet: false) }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(handle.isEmpty || model.signingIn)
                .help("Sign in in your own browser, where you may already be signed in to your server")
                Spacer()
                Button("Cancel") {
                    attempt?.cancel()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Sign In") { start(browser: nil, inSheet: true) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(handle.isEmpty || model.signingIn)
            }
            #if DEBUG
            if AppModel.usesLoopback {
                Text("Debug: signing in as a loopback client (-loopbackSignIn), which needs nothing hosted.")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            #endif
        }
        .padding(22)
        .frame(width: 440)
        .onAppear { model.signInError = nil }
        .onDisappear { attempt?.cancel() }
    }

    private func start(browser: AtprotoAuth.Browser?, inSheet: Bool) {
        guard !handle.isEmpty, !model.signingIn else { return }
        waitingOn = inSheet ? nil : browser?.name
        attempt = Task {
            let signedIn = await model.signIn(handle, in: inSheet ? webAuthenticationSession : nil, browser: browser?.url)
            waitingOn = nil
            if signedIn { dismiss() }
        }
    }
}
