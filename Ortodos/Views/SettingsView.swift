import Attodo
import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @State private var signingIn = false
    #if DEBUG
    @AppStorage("loopbackSignIn") private var loopback = false
    #endif

    var body: some View {
        Form {
            Section("Account") {
                LabeledContent("Signed in as") {
                    if store.backend.isDemo {
                        Text("Demo (\(store.device.me))")
                    } else if let handle = model.handle {
                        Text(handle).textSelection(.enabled)
                    } else {
                        Text("No account")
                    }
                }
                if store.backend.isDemo {
                    explain("The demo runs on attodo's in-memory network, with a simulated friend in two shared lists. Nothing is saved.")
                } else if model.sessionEnded {
                    explain("Your server signed Ortodos out. Your changes are kept here: sign in again to send them.")
                    Button("Sign In Again…") { signingIn = true }
                } else if model.session != nil {
                    explain("Your to-dos sync with your account, and your shared lists with your groups.")
                    Button("Sign Out") { Task { await model.signOut() } }
                } else {
                    explain("Your to-dos are kept on this Mac. Sign in with an atproto account, such as your Bluesky account, to sync them and share lists with your groups.")
                    Button("Sign In…") { signingIn = true }
                }
                #if DEBUG
                Toggle("Sign in as a loopback client (debug, from the next launch)", isOn: $loopback)
                #endif
            }
            Section("This Mac") {
                LabeledContent("Device", value: store.device.me)
                LabeledContent("Clock", value: "\(store.device.clockId)")
                LabeledContent("Changes to send", value: "\(store.pending)")
                if let file = store.backend.file {
                    LabeledContent("Saved in") {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $signingIn) { SignInView().environment(model) }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func explain(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
