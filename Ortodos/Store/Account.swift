import Attodo
import AttodoAtproto
import AuthenticationServices
import SwiftUI

/// Who Ortodos is signed in as, and the store for that account or for this
/// Mac alone. Signing in and out swaps the store.
@MainActor @Observable
final class AppModel {
    /// Ortodos as an atproto OAuth client. `oauth-client-metadata.json` in
    /// this repository is the file to host at the metadata URL.
    static let client = OAuthClient.hosted(
        metadataURL: "https://orta.io/ortodos/oauth-client-metadata.json",
        redirectURI: "io.orta:/ortodos/oauth")

    /// Debug builds can sign in as a loopback client, which needs nothing
    /// hosted: `-loopbackSignIn YES`, or the switch in Settings.
    static var usesLoopback: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "loopbackSignIn")
        #else
        false
        #endif
    }

    let auth = AtprotoAuth(
        client: AppModel.usesLoopback ? .loopback() : AppModel.client,
        store: KeychainSessionStore(service: "io.orta.ortodos"))

    /// `--demo` (or `-demo YES`) runs on the engine's in-memory network with
    /// a simulated friend, and saves nothing.
    static var demo: Bool {
        ProcessInfo.processInfo.arguments.contains("--demo") || UserDefaults.standard.bool(forKey: "demo")
    }

    private(set) var store: Store?
    private(set) var failure: String?
    /// The signed-in account.
    private(set) var session: AtprotoSession?
    /// The account's server ended the session: sign in again to sync.
    private(set) var sessionEnded = false
    private(set) var signingIn = false
    var signInError: String?
    /// To-dos kept on this Mac before signing in, offered to the account.
    var offer: MoveOffer?

    struct MoveOffer {
        let local: Backend
        let count: Int
    }

    var handle: String? { session.map { $0.handle.map { "@" + $0 } ?? $0.did } }

    func load() async {
        guard store == nil, failure == nil else { return }
        watchSessions()
        do {
            if Self.demo {
                show(try await Backend.demo())
            } else if let session = auth.restore() {
                self.session = session
                show(try Backend.account(session))
            } else {
                show(try Backend.local())
            }
        } catch {
            failure = Store.describe(error)
        }
    }

    /// Signs in, in a sheet over the window (`web`), or in a browser.
    /// Returns whether it worked.
    func signIn(_ handle: String, in web: WebAuthenticationSession?, browser: URL? = nil) async -> Bool {
        signingIn = true
        signInError = nil
        defer { signingIn = false }
        do {
            let session = if let web {
                try await auth.signIn(handle, using: web)
            } else {
                try await auth.signInWithBrowser(handle, browser: browser)
            }
            let previous = store?.backend
            let backend = try Backend.account(session)
            self.session = session
            sessionEnded = false
            show(backend)
            if let previous, case .local = previous.kind {
                let count = Self.movable(previous.device).count
                if count > 0 { offer = MoveOffer(local: previous, count: count) }
            }
            return true
        } catch AtprotoError.cancelled {
            return false
        } catch is CancellationError {
            return false
        } catch {
            signInError = Self.describe(error)
            return false
        }
    }

    /// Signs out, and goes back to the to-dos on this Mac. The account's
    /// device stays on disk, unsent changes and all, for next time.
    func signOut() async {
        guard let session else { return }
        store?.backend.save()
        self.session = nil
        sessionEnded = false
        await session.signOut()
        do {
            show(try Backend.local())
        } catch {
            failure = Store.describe(error)
        }
    }

    /// Copies the open to-dos kept on this Mac into the account, and puts
    /// the Mac's file aside so they aren't offered twice.
    func moveLocalTodos() {
        guard let offer, let store else { return }
        self.offer = nil
        store.copyIn(Self.movable(offer.local.device))
        offer.local.retire()
    }

    /// The open to-dos of a device's personal space, and the When each is in.
    static func movable(_ device: Device) -> [(row: Row, when: When)] {
        let today = localDate()
        guard let lists = try? device.lists(today: today) else { return [] }
        var seen = Set<ObjectRef>()
        var out: [(Row, When)] = []
        let buckets: [(KeyPath<Lists, [Listed]>, When)] = [
            (\.inbox, .inbox), (\.today, .today), (\.upcoming, .anytime), (\.anytime, .anytime), (\.someday, .someday),
        ]
        for (list, when) in buckets {
            for row in (try? device.rows(lists[keyPath: list], today: today)) ?? [] where row.isOpen && !seen.contains(row.object) {
                seen.insert(row.object)
                out.append((row, when == .today && row.evening ? .evening : when))
            }
        }
        return out
    }

    private func show(_ backend: Backend) {
        store?.stop()
        let store = Store(backend: backend)
        self.store = store
        #if DEBUG
        DebugLaunch.apply(to: store)
        #endif
    }

    private func watchSessions() {
        let ended = auth.sessionEnded
        Task { [weak self] in
            for await did in ended {
                guard let self, did == self.session?.did else { continue }
                self.sessionEnded = true
                self.store?.pauseSync()
            }
        }
    }

    static func describe(_ error: Error) -> String {
        switch error {
        case AtprotoError.network: "Couldn't reach the server. Check your connection and try again."
        // invalid_client, or invalid_client_metadata while the file isn't hosted.
        case AtprotoError.xrpc(let e) where e.error.hasPrefix("invalid_client"):
            "The server couldn't read Ortodos's sign-in details (\(e.message)). Is the client metadata hosted at \(client.clientID)?"
        case AtprotoError.xrpc(let e): "The server refused: \(e.description)"
        default: String(describing: error)
        }
    }
}
