import Attodo
import AttodoAtproto
import Foundation

/// Where the device lives and what it syncs with.
///
/// - `local`: no account. The device is kept in Application Support and
///   nothing is sent anywhere: edits wait in it, as they would offline.
/// - `account`: an atproto account's device, kept in Application Support and
///   synced over its session's transport.
/// - `demo`: a fresh device on the engine's in-memory network, with a
///   simulated friend in two shared lists. Nothing is saved.
@MainActor
final class Backend {
    enum Kind: Equatable {
        case local(file: URL)
        case account(did: String, file: URL)
        case demo
    }

    let kind: Kind
    let device: Device
    /// What each sync goes over; `nil` while there's no network.
    let transport: (any Transport)?
    /// The account's session.
    let session: AtprotoSession?
    /// The simulated friend, in demo mode.
    private(set) var friend: DemoFriend?

    private init(kind: Kind, device: Device, transport: (any Transport)?, session: AtprotoSession? = nil, friend: DemoFriend? = nil) {
        self.kind = kind
        self.device = device
        self.transport = transport
        self.session = session
        self.friend = friend
    }

    var isDemo: Bool { kind == .demo }

    /// Seconds between syncs while the app is in front.
    var pollInterval: Duration { isDemo ? .seconds(8) : .seconds(30) }

    var file: URL? {
        switch kind {
        case .local(let file), .account(_, let file): file
        case .demo: nil
        }
    }

    func save() {
        guard let file else { return }
        do {
            try device.toJSON().write(to: file, options: .atomic)
        } catch {
            NSLog("Ortodos: couldn't save the device: \(error)")
        }
    }

    private static func folder() throws -> URL {
        let folder = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Ortodos", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    // MARK: - An account

    static func account(_ session: AtprotoSession) throws -> Backend {
        let did = session.did
        let file = try folder().appendingPathComponent("account-\(did.replacingOccurrences(of: ":", with: "-")).json")
        let device: Device
        if let saved = try? Data(contentsOf: file) {
            device = try Device(saved: saved)
        } else {
            device = try Device(me: did)
            // Its ref is known before the space is: syncing makes it if it's missing.
            try device.addSpace(Atproto.personalSpace(of: did), kind: .personal)
        }
        let backend = Backend(kind: .account(did: did, file: file), device: device, transport: session.transport, session: session)
        backend.save()
        return backend
    }

    /// Finds the account's spaces: its personal space, made if it has none,
    /// and the shared lists it has joined.
    var discover: (@Sendable () async throws -> [(space: String, kind: SpaceKind)])? {
        guard let session else { return nil }
        return {
            let personal = try await session.personalSpace()
            let shared = try await session.joinedSharedSpaces()
            return [(personal, .personal)] + shared.map { ($0, .shared) }
        }
    }

    // MARK: - Local

    /// Puts this Mac's device aside, once its to-dos have gone to an account:
    /// the next time there's no account, there's a fresh one.
    func retire() {
        guard case .local(let file) = kind else { return }
        let aside = file.deletingLastPathComponent().appendingPathComponent("device (moved to an account).json")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: file, to: aside)
    }

    static func local() throws -> Backend {
        let file = try folder().appendingPathComponent("device.json")

        if let saved = try? Data(contentsOf: file) {
            // A file that doesn't read is an error, not a reason to start
            // again: it holds edits that haven't been sent.
            let device = try Device(saved: saved)
            return Backend(kind: .local(file: file), device: device, transport: nil)
        }

        // No account yet: a local identity, until sign-in exists.
        let me = "did:local:" + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
        let device = try Device(me: me)
        let personal = "at:space/\(me)/at.todos.personalSpace/self"
        try device.addSpace(personal, kind: .personal)
        try Welcome.seed(device, in: personal)
        let backend = Backend(kind: .local(file: file), device: device, transport: nil)
        backend.save()
        return backend
    }

    // MARK: - Demo

    static func demo() async throws -> Backend {
        let me = "did:plc:you"
        let net = SimNetwork()
        let friend = try await DemoFriend.start(on: net, me: me)

        let device = try Device(me: me)
        let personal = DemoFriend.personal(me)
        try net.createSpace(personal)
        try device.addSpace(personal, kind: .personal)
        for space in DemoFriend.shared { try device.addSpace(space, kind: .shared) }
        for space in DemoFriend.shared { _ = try await device.sync(space, over: net.client(me)) }
        try Welcome.seedDemo(device, in: personal, shared: DemoFriend.shared)
        return Backend(kind: .demo, device: device, transport: net.client(me), friend: friend)
    }
}

/// A second account on the demo network that shares two lists with you and
/// now and then adds or finishes something in them.
@MainActor
final class DemoFriend {
    static let did = "did:plc:sam"
    static let groceries = "at:space/did:plc:household/at.todos.sharedSpace/Groceries"
    static let flat = "at:space/did:plc:household/at.todos.sharedSpace/Flat"
    static let shared = [groceries, flat]

    static func personal(_ did: String) -> String { "at:space/\(did)/at.todos.personalSpace/self" }

    private let device: Device
    private let transport: SimTransport
    private var ideas = ["Coffee beans", "Lemons", "Dish soap", "Basil", "Parmesan", "Rice", "Kitchen roll", "Yoghurt"]

    private init(device: Device, transport: SimTransport) {
        self.device = device
        self.transport = transport
    }

    static func start(on net: SimNetwork, me: String) async throws -> DemoFriend {
        let members = [me, did]
        try net.createSpace(personal(did))
        for space in shared { try net.createSpace(space, writers: members, readers: members) }

        let device = try Device(me: did)
        try device.addSpace(personal(did), kind: .personal)
        for space in shared { try device.addSpace(space, kind: .shared) }
        let today = localDate()
        for title in ["Oat milk", "Bread", "Tomatoes", "Eggs"] {
            try device.addTodo(title, in: groceries, when: .anytime, today: today)
        }
        let recycling = try device.addTodo("Take out the recycling", in: flat, when: .anytime, today: today)
        try device.setNotes(recycling, to: "Blue bin goes out on Thursday night.")
        try device.addTodo("Fix the shower drain", in: flat, when: .anytime, today: today)
        try device.addTodo("Pay the electricity bill", in: flat, when: .anytime, today: today)

        let friend = DemoFriend(device: device, transport: net.client(did))
        await friend.sync()
        return friend
    }

    /// Does one thing, as a person would between your syncs.
    func act() async {
        await sync()
        let today = localDate()
        let open = ((try? device.rows(device.spaceList(Self.groceries), today: today)) ?? []).filter(\.isOpen)
        if open.count > 3, Bool.random() {
            if let row = open.randomElement() { try? device.toggleDone(row.object) }
        } else if !ideas.isEmpty {
            let title = ideas.removeFirst()
            _ = try? device.addTodo(title, in: Self.groceries, when: .anytime, today: today)
        }
        await sync()
    }

    private func sync() async {
        for space in Self.shared {
            _ = try? await device.sync(space, over: transport)
        }
    }
}
