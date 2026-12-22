import Foundation

/// What stash's server said when it refused: its sentence — in the phone's
/// language where the code is one worth saying properly — and its code.
struct APIError: LocalizedError {
    let status: Int
    let code: String?
    let message: String
    var errorDescription: String? { message }

    /// The sentence for a code the server gives, in the phone's language; the
    /// server's own English for anything else.
    static func saying(status: Int, code: String?, error: String?) -> APIError {
        let message: String
        switch code {
        case "INVALID_PASSWORD": message = String(localized: "Incorrect password.")
        case "PASSWORD_INVALID": message = String(localized: "A password is 4 to 64 characters.")
        case "USERNAME_NO_LETTER": message = String(localized: "A username needs a letter in it.")
        case "USER_EXISTS": message = String(localized: "That name is taken.")
        case "USER_NOT_FOUND": message = String(localized: "No account has that name.")
        case "LOGIN_REQUIRED": message = String(localized: "Signed out — sign in again in the stash app.")
        case "TOO_MANY_IMAGES": message = String(localized: "Too many pictures.")
        case "IMAGE_TOO_LARGE": message = String(localized: "The picture is too large.")
        case "INVALID_SAFE_IPS": message = String(localized: "Safe IP must be IP addresses or CIDR ranges")
        default:
            if error == "invalid username" {
                message = String(localized: "A username is letters, digits, - and _.")
            } else {
                message = error ?? String(localized: "Request failed (\(status))")
            }
        }
        return APIError(status: status, code: code, message: message)
    }
}

/// Whether a name is an account, and whether it has a password yet (one
/// opened before there were passwords has its chosen by the next sign-in).
struct LoginCheck {
    let exists: Bool
    let hasPassword: Bool
}

/// What the server made of a link (GET /api/analyze): the item it would be,
/// ready to be stashed as it is.
struct Analyzed: Decodable {
    var store: String
    var itemId: String
    var kind: String?
    var name: String?
    var byline: String?
    var icon: String?
    var url: String?
    var preview: String?
    var installCommand: String?
    var video: String?

    enum CodingKeys: String, CodingKey {
        case store, itemId, kind, name, byline, icon, url, preview, installCommand, video
    }

    /// Read leniently: only the store and the id are needed to stash it.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        store = try values.decode(String.self, forKey: .store)
        itemId = try values.decode(String.self, forKey: .itemId)
        kind = try? values.decodeIfPresent(String.self, forKey: .kind)
        name = try? values.decodeIfPresent(String.self, forKey: .name)
        byline = try? values.decodeIfPresent(String.self, forKey: .byline)
        icon = try? values.decodeIfPresent(String.self, forKey: .icon)
        url = try? values.decodeIfPresent(String.self, forKey: .url)
        preview = try? values.decodeIfPresent(String.self, forKey: .preview)
        installCommand = try? values.decodeIfPresent(String.self, forKey: .installCommand)
        video = try? values.decodeIfPresent(String.self, forKey: .video)
    }
}

/// One item of the user's stash as the server lists it (GET .../stash).
struct StashItem: Decodable, Identifiable, Hashable {
    var store: String
    var itemId: String
    var kind: String
    var name: String
    var byline: String
    var url: String
    var iconUrl: String?
    /// Every picture a note carries, in the order they were put in; the first
    /// is its iconUrl. Empty for anything that is not a note.
    var imageUrls: [String]
    var note: String
    var stashedAt: String?
    /// A page's opening text, read off it when it was stashed.
    var preview: String?
    /// A skill's install command.
    var installCommand: String?
    /// A post's own video file, where it carries one instead of a player page.
    var video: String?
    /// The whole page, captured after stashing (pages and chats).
    var screenshotUrl: String?
    /// The capture was tried and did not work (a refresh tries again).
    var screenshotFailed: Bool
    var nsfw: Bool
    /// A note's AI title and comment, where it has been asked for one.
    var ai: AI?

    struct AI: Decodable, Hashable {
        var title: String?
        var comment: String?
    }

    var id: String { "\(store)/\(itemId)" }

    enum CodingKeys: String, CodingKey {
        case store, itemId, kind, name, byline, url, iconUrl, imageUrls, note, stashedAt
        case preview, installCommand, video, screenshotUrl, screenshotFailed, nsfw, ai
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        store = try values.decode(String.self, forKey: .store)
        itemId = try values.decode(String.self, forKey: .itemId)
        kind = (try? values.decodeIfPresent(String.self, forKey: .kind)) ?? "page"
        name = (try? values.decodeIfPresent(String.self, forKey: .name)) ?? ""
        byline = (try? values.decodeIfPresent(String.self, forKey: .byline)) ?? ""
        url = (try? values.decodeIfPresent(String.self, forKey: .url)) ?? ""
        iconUrl = try? values.decodeIfPresent(String.self, forKey: .iconUrl)
        imageUrls = (try? values.decodeIfPresent([String].self, forKey: .imageUrls)) ?? []
        note = (try? values.decodeIfPresent(String.self, forKey: .note)) ?? ""
        stashedAt = try? values.decodeIfPresent(String.self, forKey: .stashedAt)
        preview = (try? values.decodeIfPresent(String.self, forKey: .preview)).flatMap { $0?.isEmpty == false ? $0 : nil }
        installCommand = (try? values.decodeIfPresent(String.self, forKey: .installCommand)).flatMap { $0?.isEmpty == false ? $0 : nil }
        video = (try? values.decodeIfPresent(String.self, forKey: .video)).flatMap { $0?.isEmpty == false ? $0 : nil }
        screenshotUrl = try? values.decodeIfPresent(String.self, forKey: .screenshotUrl)
        screenshotFailed = (try? values.decodeIfPresent(Bool.self, forKey: .screenshotFailed)) ?? false
        nsfw = (try? values.decodeIfPresent(Bool.self, forKey: .nsfw)) ?? false
        ai = try? values.decodeIfPresent(AI.self, forKey: .ai)
    }

    /// What the list calls it: its name; a note's first words, or its kind,
    /// where it has none (a picture on its own, a clip with no caption).
    var title: String {
        if !name.isEmpty { return name }
        if !note.isEmpty { return note }
        return kindName(kind)
    }
}

private struct Fault: Decodable {
    let error: String?
    let code: String?
}

/// stash's HTTP API, the same one the website uses. The session is the
/// `stash_session` cookie, sent by hand: no cookie jar is shared with
/// anything.
final class StashAPI {
    static let cookie = "stash_session"

    let baseURL: URL
    private(set) var session: Session?

    init(baseURL: URL, session: Session? = nil) {
        self.baseURL = baseURL
        self.session = session
    }

    /// The API of a kept session, on the server it was kept for.
    convenience init?(session: Session?) {
        guard let session, let url = Self.url(from: session.server) else { return nil }
        self.init(baseURL: url, session: session)
    }

    /// The address typed on the sign-in screen as a URL — "stash.gcc3.com" is
    /// taken as https — or nil where it is not one.
    static func url(from server: String) -> URL? {
        var text = server.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              url.host != nil
        else { return nil }
        return url
    }

    /// A name as the website has it before asking about it: no spaces round
    /// it, full-width letters as ordinary ones, and in lower case.
    static func normalize(_ username: String) -> String {
        username.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCompatibilityMapping
            .lowercased()
    }

    /// An address the server gave (an item's icon, "/data/…") as a whole one.
    func resolve(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: path, relativeTo: baseURL)?.absoluteURL
    }

    // MARK: - plumbing

    /// Its own session: nothing kept, no cookies taken in or sent but by hand.
    private static let urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        return URLSession(configuration: configuration)
    }()

    private func send(_ method: String, _ path: String, query: [URLQueryItem] = [], json: [String: Any]? = nil, timeout: TimeInterval = 60) async throws -> (Data, HTTPURLResponse) {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        if let token = session?.token { request.setValue("\(Self.cookie)=\(token)", forHTTPHeaderField: "Cookie") }
        if let json {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        let (data, response) = try await Self.urlSession.data(for: request)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        guard let http, (200..<300).contains(status) else {
            let fault = try? JSONDecoder().decode(Fault.self, from: data)
            throw APIError.saying(status: status, code: fault?.code, error: fault?.error)
        }
        return (data, http)
    }

    /// One that needs the session: where the server has forgotten it — it
    /// keeps them in memory, so a restart forgets them all — it is signed
    /// into again with the kept password, kept again, and asked once more.
    private func authed(_ method: String, _ path: String, query: [URLQueryItem] = [], json: [String: Any]? = nil, timeout: TimeInterval = 60) async throws -> Data {
        do {
            return try await send(method, path, query: query, json: json, timeout: timeout).0
        } catch let error as APIError where error.code == "LOGIN_REQUIRED" && session != nil {
            try await renew()
            return try await send(method, path, query: query, json: json, timeout: timeout).0
        }
    }

    private func renew() async throws {
        guard let session else { return }
        let renewed = try await signIn(session.username, session.password, creating: false)
        self.session = renewed
        Keychain.save(renewed)
    }

    private func userPath(_ rest: String = "") throws -> String {
        guard let session else { throw APIError.saying(status: 401, code: "LOGIN_REQUIRED", error: nil) }
        return "api/users/\(session.username)\(rest)"
    }

    // MARK: - account

    func check(_ username: String) async throws -> LoginCheck {
        struct Reply: Decodable { let hasPassword: Bool }
        do {
            let (data, _) = try await send("GET", "api/users/\(username)/login")
            return LoginCheck(exists: true, hasPassword: (try? JSONDecoder().decode(Reply.self, from: data))?.hasPassword ?? true)
        } catch let error as APIError where error.code == "USER_NOT_FOUND" {
            return LoginCheck(exists: false, hasPassword: false)
        }
    }

    /// Signs in — or, `creating`, opens the account and so signs into it —
    /// and gives back the session the server handed out.
    func signIn(_ username: String, _ password: String, creating: Bool) async throws -> Session {
        let path = creating ? "api/users/\(username)" : "api/users/\(username)/login"
        let (_, response) = try await send("POST", path, json: ["password": password])
        let fields = response.allHeaderFields.reduce(into: [String: String]()) { fields, field in
            if let name = field.key as? String, let value = field.value as? String { fields[name] = value }
        }
        let url = response.url ?? baseURL
        guard let token = HTTPCookie.cookies(withResponseHeaderFields: fields, for: url).first(where: { $0.name == Self.cookie })?.value else {
            throw APIError(status: 0, code: nil, message: String(localized: "The server gave no session."))
        }
        return Session(server: baseURL.absoluteString, username: username, password: password, token: token)
    }

    func signOut() async {
        _ = try? await send("DELETE", "api/session", timeout: 10)
    }

    // MARK: - settings

    /// The account's settings.json as the server has it, laid out to be
    /// edited as text (as the website's settings box shows it).
    func settings() async throws -> String {
        let data = try await authed("GET", try userPath("/settings"))
        guard let reply = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let settings = reply["settings"] as? [String: Any] else {
            throw APIError(status: 0, code: nil, message: String(localized: "Invalid JSON"))
        }
        let pretty = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return String(decoding: pretty, as: UTF8.self)
    }

    /// Saves settings.json from its text: it has to be a JSON object. Where
    /// the password in it is a new one, the kept session takes it too, so
    /// that signing in again quietly (see renew) still works.
    func saveSettings(_ text: String) async throws {
        guard let parsed = try? JSONSerialization.jsonObject(with: Data(text.utf8)),
              let settings = parsed as? [String: Any] else {
            throw APIError(status: 0, code: "INVALID_JSON", message: String(localized: "Invalid JSON"))
        }
        _ = try await authed("PUT", try userPath("/settings"), json: ["settings": settings])
        if var kept = session, let password = settings["password"] as? String, !password.isEmpty, password != kept.password {
            kept.password = password
            session = kept
            Keychain.save(kept)
        }
    }

    // MARK: - items

    /// The country app stores are asked about in: the phone's own.
    private var country: String {
        Locale.current.region?.identifier.lowercased() ?? "us"
    }

    func analyze(_ url: URL) async throws -> Analyzed {
        struct Reply: Decodable { let result: Analyzed }
        let (data, _) = try await send("GET", "api/analyze", query: [
            URLQueryItem(name: "store", value: "auto"),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "url", value: url.absoluteString),
        ], timeout: 90)
        return try JSONDecoder().decode(Reply.self, from: data).result
    }

    /// Stashes what a link was made into, on the shelf `store` — the one the
    /// server read it onto, or another chosen in the card (as the website's
    /// "stash as") — with a note. One already on that shelf throws
    /// ALREADY_STASHED.
    func stash(_ item: Analyzed, as store: String, note: String) async throws {
        var body: [String: Any] = ["store": store, "itemId": item.itemId, "note": note, "nsfw": false]
        body["name"] = item.name ?? ""
        body["byline"] = item.byline ?? ""
        body["url"] = item.url ?? ""
        if let icon = item.icon { body["icon"] = icon }
        if let preview = item.preview { body["preview"] = preview }
        if let installCommand = item.installCommand { body["installCommand"] = installCommand }
        if let video = item.video { body["video"] = video }
        do {
            _ = try await authed("POST", try userPath("/items"), json: body)
        } catch let error as APIError where error.status == 409 {
            throw APIError(status: 409, code: "ALREADY_STASHED", message: String(localized: "Already in your stash."))
        }
    }

    /// The most pictures one note takes (as the server's MAX_NOTE_IMAGES).
    static let maxNoteImages = 9

    /// Writes a note: its text, and its pictures where there are any (JPEG),
    /// in the order given. `nsfw` flags it; `ai` has the server think about
    /// it as it is saved (as the website's note form's boxes).
    func note(_ text: String, images: [Data] = [], nsfw: Bool = false, ai: Bool = false) async throws {
        var body: [String: Any] = ["text": text, "nsfw": nsfw, "ai": ai]
        if !images.isEmpty {
            body["images"] = images.map { ["data": "data:image/jpeg;base64," + $0.base64EncodedString(), "name": "photo.jpg"] }
        }
        // Several pictures are a lot to send up: longer than the one was given.
        _ = try await authed("POST", try userPath("/notes"), json: body, timeout: images.count > 1 ? 300 : 120)
    }

    func items() async throws -> [StashItem] {
        struct Reply: Decodable { let items: [StashItem] }
        let data = try await authed("GET", try userPath("/stash"))
        return try JSONDecoder().decode(Reply.self, from: data).items
    }

    func delete(_ item: StashItem) async throws {
        _ = try await authed("DELETE", try userPath("/items/\(item.store)/\(item.itemId)"))
    }

    private struct ItemReply: Decodable { let item: StashItem }

    /// Saves what can be changed of an item: its note, whether it is nsfw,
    /// and the shelf it is filed on — where `store` is another than its own,
    /// the server moves it there, and it comes back as that shelf's item.
    /// One already on that shelf throws ALREADY_STASHED.
    func update(_ item: StashItem, note: String, nsfw: Bool, store: String) async throws -> StashItem {
        var body: [String: Any] = ["note": note, "nsfw": nsfw]
        if store != item.store { body["store"] = store }
        do {
            let data = try await authed("PATCH", try userPath("/items/\(item.store)/\(item.itemId)"), json: body)
            return try JSONDecoder().decode(ItemReply.self, from: data).item
        } catch let error as APIError where error.status == 409 {
            throw APIError(status: 409, code: "ALREADY_STASHED", message: String(localized: "Already in your stash."))
        }
    }

    /// Reads the item's link again, for whatever has changed there since.
    func refresh(_ item: StashItem) async throws -> StashItem {
        let data = try await authed("POST", try userPath("/items/\(item.store)/\(item.itemId)/refresh"), query: [
            URLQueryItem(name: "country", value: country),
        ], timeout: 90)
        return try JSONDecoder().decode(ItemReply.self, from: data).item
    }

    /// Has the AI title a note and say something about it (again).
    func generateAI(_ item: StashItem) async throws -> StashItem {
        let data = try await authed("POST", try userPath("/items/\(item.store)/\(item.itemId)/ai"), timeout: 120)
        return try JSONDecoder().decode(ItemReply.self, from: data).item
    }
}

/// The shelves a link can be filed on — the server's STORES, less notes,
/// which are written rather than read from a link — each with what one item
/// on it is called, in the order the website lists them. The category menus
/// — the card's, and an item's own — offer these.
let stashStores: [(store: String, kind: String)] = [
    ("pages", "page"), ("posts", "post"), ("publishers", "publisher"), ("videos", "video"),
    ("channels", "channel"), ("chats", "chat"), ("repositories", "repository"),
    ("apps", "app"), ("skills", "skill"),
]

/// What one item on a shelf is called ("posts" → "post"); nil for a shelf
/// not known here.
func storeKind(_ store: String) -> String? {
    stashStores.first { $0.store == store }?.kind
}

/// What one item of a kind is called, in the phone's language.
func kindName(_ kind: String) -> String {
    switch kind {
    case "note": String(localized: "Note")
    case "page": String(localized: "Page")
    case "post": String(localized: "Post")
    case "publisher": String(localized: "Publisher")
    case "video": String(localized: "Video")
    case "channel": String(localized: "Channel")
    case "chat": String(localized: "Chat")
    case "repository": String(localized: "Repository")
    case "app": String(localized: "App")
    case "skill": String(localized: "Skill")
    default: kind.capitalized
    }
}

/// The symbol a kind is drawn with where it has no picture of its own.
func kindSymbol(_ kind: String) -> String {
    switch kind {
    case "note": "note.text"
    case "post": "text.bubble"
    case "publisher": "person"
    case "video": "play.rectangle"
    case "channel": "person.crop.square"
    case "chat": "bubble.left.and.bubble.right"
    case "repository": "chevron.left.forwardslash.chevron.right"
    case "app": "app"
    case "skill": "sparkles"
    default: "doc.text"
    }
}
