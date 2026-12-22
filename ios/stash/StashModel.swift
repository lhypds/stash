import Foundation
import Observation

/// The app's state: which stash server, who is signed in, and their stash.
@MainActor
@Observable
final class StashModel {
    static let defaultServer = "https://stash.gcc3.com"
    private static let serverKey = "stash:server"

    /// The server the sign-in box talks to, as typed.
    var server: String {
        didSet { UserDefaults.standard.set(server, forKey: Self.serverKey) }
    }

    /// The API of whoever is signed in; nil while nobody is.
    private var api: StashAPI?
    private(set) var items: [StashItem] = []
    private(set) var loading = false
    /// What went wrong asking for the stash, the last time it was asked for.
    var loadError: String?

    var isSignedIn: Bool { api != nil }
    var username: String? { api?.session?.username }

    init() {
        let session = Keychain.load()
        server = session?.server ?? UserDefaults.standard.string(forKey: Self.serverKey) ?? Self.defaultServer
        api = StashAPI(session: session)
    }

    private func serverURL() throws -> URL {
        guard let url = StashAPI.url(from: server) else {
            throw APIError(status: 0, code: "BAD_SERVER", message: String(localized: "That is not a server's address."))
        }
        return url
    }

    /// Whether the name is an account on the server, and has a password.
    func check(username: String) async throws -> LoginCheck {
        try await StashAPI(baseURL: try serverURL()).check(StashAPI.normalize(username))
    }

    func signIn(username: String, password: String, creating: Bool) async throws {
        let base = StashAPI(baseURL: try serverURL())
        let session = try await base.signIn(StashAPI.normalize(username), password, creating: creating)
        Keychain.save(session)
        api = StashAPI(session: session)
        items = []
        await load()
    }

    func signOut() async {
        await api?.signOut()
        Keychain.clear()
        api = nil
        items = []
        loadError = nil
    }

    /// Asks the server for the stash; what it says replaces the list.
    func load() async {
        guard let api, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            items = try await api.items()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// settings.json, as text to be edited.
    func settings() async throws -> String {
        guard let api else { throw APIError.saying(status: 401, code: "LOGIN_REQUIRED", error: nil) }
        return try await api.settings()
    }

    /// Saves settings.json, then asks for the stash again: what is listed
    /// (stores, hideNsfw) can turn on them.
    func saveSettings(_ text: String) async throws {
        guard let api else { return }
        try await api.saveSettings(text)
        await load()
    }

    func delete(_ item: StashItem) async throws {
        guard let api else { return }
        try await api.delete(item)
        items.removeAll { $0.id == item.id }
    }

    /// Saves an item's note, flag and category. Moved to another category it
    /// is another item to the list (its id is its shelf and its name there),
    /// so it takes the place of the one it was.
    func update(_ item: StashItem, note: String, nsfw: Bool, store: String) async throws {
        guard let api else { return }
        let updated = try await api.update(item, note: note, nsfw: nsfw, store: store)
        if let index = items.firstIndex(where: { $0.id == item.id }) { items[index] = updated }
    }

    func refresh(_ item: StashItem) async throws {
        guard let api else { return }
        replace(try await api.refresh(item))
    }

    func generateAI(_ item: StashItem) async throws {
        guard let api else { return }
        replace(try await api.generateAI(item))
    }

    /// Asks for the stash again, quietly, while one item waits on something
    /// the server does after the fact (a page's screenshot): an error leaves
    /// the list as it was.
    func reloadQuietly() async {
        guard let api, let fresh = try? await api.items() else { return }
        items = fresh
    }

    private func replace(_ updated: StashItem) {
        if let index = items.firstIndex(where: { $0.id == updated.id }) { items[index] = updated }
    }

    /// Writes a note — its words, its pictures where there are any (JPEG),
    /// the flag and whether the AI thinks about it — then asks for the stash
    /// again, so that it is in the list.
    func note(_ text: String, images: [Data], nsfw: Bool, ai: Bool) async throws {
        guard let api else { return }
        try await api.note(text, images: images, nsfw: nsfw, ai: ai)
        await load()
    }

    /// A draft for something to stash, in the account signed into.
    func draft(for shared: Shared) -> StashDraft? {
        api.map { StashDraft(shared: shared, api: $0) }
    }

    func resolve(_ path: String?) -> URL? {
        api?.resolve(path)
    }
}
