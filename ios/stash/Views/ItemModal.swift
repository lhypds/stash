import AVKit
import SwiftUI
import WebKit

/// Everything about one stashed thing, in a box over the list — what the web
/// shows in its detail window: its picture and where it is from, its preview,
/// install command, video and screenshot, the note, which can be changed and
/// saved, the AI's word on a note, the category it is filed under — which
/// can be changed too, for anything but a note — and the flag. Up at its top,
/// the AI for a note and reading its link again for anything with one.
struct ItemModal: View {
    @Environment(StashModel.self) private var model
    @Environment(\.openURL) private var openURL

    let item: StashItem
    let onClose: () -> Void
    let onDelete: () -> Void

    @State private var note: String
    @State private var nsfw: Bool
    /// The shelf it is filed on: its own, until another is chosen from the
    /// category menu; saved, the item moves there.
    @State private var store: String
    @State private var busy: Busy?
    @State private var error: String?
    /// Said in a toast at the foot of the screen for a moment ("Copied").
    @State private var toast: String?

    private enum Busy { case saving, refreshing, thinking }

    init(item: StashItem, onClose: @escaping () -> Void, onDelete: @escaping () -> Void) {
        self.item = item
        self.onClose = onClose
        self.onDelete = onDelete
        _note = State(initialValue: item.note)
        _nsfw = State(initialValue: item.nsfw)
        _store = State(initialValue: item.store)
    }

    private var dirty: Bool { note != item.note || nsfw != item.nsfw || store != item.store }
    /// A note stays a note, and nothing else becomes one: only what is on
    /// one of the shelves a link is filed on can be moved to another.
    private var canMove: Bool { storeKind(item.store) != nil }
    private var source: String? { sourceName(item.url) }
    private var link: URL? { item.url.isEmpty ? nil : URL(string: item.url) }
    private var embed: URL? { videoEmbedURL(item.url) }
    /// A post's own video file, played through the server (as the web does),
    /// since the place it is kept turns away a player that comes straight.
    private var directVideo: URL? {
        guard embed == nil, let video = item.video,
              let query = video.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return model.resolve("/api/video-proxy?url=\(query)")
    }
    private var hasPlayer: Bool { embed != nil || directVideo != nil }
    private var isVideo: Bool { item.store == "videos" && item.kind == "video" }
    /// yt can fetch from any video site it knows but WeChat's.
    private var showsVideoActions: Bool { (hasPlayer || isVideo) && source != "WeChat" }
    private var takesShot: Bool { item.screenshotUrl == nil && ["pages", "chats"].contains(item.store) }
    private var waitsForShot: Bool { takesShot && !item.screenshotFailed }

    var body: some View {
        GeometryReader { screen in
            ZStack {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)
                VStack(alignment: .leading, spacing: Compact.gap) {
                    header
                    ScrollView {
                        content
                            .padding(.horizontal, Compact.inset)
                            .padding(.bottom, 4)
                    }
                    .frame(maxHeight: screen.size.height * 0.72)
                    .fixedSize(horizontal: false, vertical: true)
                    footer
                }
                .padding(Compact.margin)
                .frame(maxWidth: min(screen.size.width - 2 * Compact.margin, 440))
                .background(Stash.background, in: RoundedRectangle(cornerRadius: Compact.corner + 4))
                .compositingGroup()
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .transaction { $0.animation = nil }
        .toast($toast)
        // A page's screenshot is taken after it is stashed: until it is
        // there, ask again every few seconds, a minute at most (as the web).
        .task(id: waitsForShot) {
            guard waitsForShot else { return }
            for _ in 0..<20 {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { return }
                await model.reloadQuietly()
            }
        }
    }

    // MARK: - parts

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Text(verbatim: item.title)
                .fontWeight(.semibold)
                .lineLimit(2)
            Spacer(minLength: 8)
            if item.kind == "note" {
                Button { run(.thinking) { try await model.generateAI(item) } } label: {
                    if busy == .thinking { IconSpinner() } else { BrainIcon() }
                }
                .accessibilityLabel("Generate with AI")
            }
            if link != nil {
                Button { run(.refreshing) { try await model.refresh(item) } } label: {
                    if busy == .refreshing { IconSpinner() } else { BarIcon(name: "arrow.clockwise", scale: 0.8) }
                }
                .accessibilityLabel("Refresh")
            }
            Button(action: onClose) { BarIcon(name: "xmark", scale: 0.7) }
                .accessibilityLabel("Close")
        }
        .buttonStyle(StillButtonStyle())
        .disabled(busy != nil)
        .padding(.horizontal, Compact.inset)
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                // A note's picture is what it is, not an icon: it has its own
                // block below instead.
                if item.kind != "note" {
                    Thumb(url: model.resolve(item.iconUrl), kind: item.kind, side: 64)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if !item.byline.isEmpty { Text(verbatim: "By: \(item.byline)") }
                    if let source { Text(verbatim: "Source: \(source)") }
                    Text(verbatim: "Type: \(meta)")
                    if let stashed = stashedDate { Text("Stashed: \(stashed)") }
                    if let link {
                        // Each its word, with its icon after it (as the web's).
                        HStack(spacing: 14) {
                            Button { openURL(link) } label: { LinkLabel("View", icon: "arrow.up.right") }
                            ShareLink(item: link) { LinkLabel("Share", icon: "square.and.arrow.up") }
                            Button {
                                UIPasteboard.general.url = link
                                show(String(localized: "Link copied"))
                            } label: { LinkLabel("Copy link", icon: "link") }
                        }
                        .foregroundStyle(.black)
                        .padding(.top, 2)
                    }
                }
                .font(Compact.small)
                .foregroundStyle(.secondary)
            }

            // Every picture the note carries, one under another, each with
            // its own way out to the whole of it.
            if item.kind == "note" {
                ForEach(pictures, id: \.self) { picture in
                    section("Image", open: picture) {
                        Picture(url: picture, kind: item.kind)
                    }
                }
            }

            if let preview = item.preview {
                section("Preview") {
                    Text(verbatim: preview)
                        .font(Compact.small)
                        .textSelection(.enabled)
                    if let link {
                        CommandRow(tool: "ft", url: link, actions: [("d", "Text download"), ("s", "Summaries")], repo: "https://github.com/lhypds/ft", copied: { show(String(localized: "Command copied")) })
                    }
                }
            }

            if let command = item.installCommand {
                section("Install") {
                    HStack(alignment: .top) {
                        Text(verbatim: command)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                        Spacer(minLength: 8)
                        Button {
                            UIPasteboard.general.string = command
                            show(String(localized: "Command copied"))
                        } label: {
                            Image(systemName: "doc.on.doc").font(.footnote)
                        }
                        .accessibilityLabel("Copy")
                    }
                    .padding(8)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
                }
            }

            if hasPlayer || showsVideoActions {
                section("Video", open: link) {
                    if let embed {
                        VideoEmbed(url: embed, origin: model.resolve("/"))
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: Compact.corner))
                    } else if let directVideo {
                        VideoPlayer(player: AVPlayer(url: directVideo))
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: Compact.corner))
                    }
                    if showsVideoActions, let link {
                        CommandRow(tool: "yt", url: link, actions: [("d", "Video download"), ("s", "Summaries"), ("t", "Transcript")], repo: "https://github.com/lhypds/yt", copied: { show(String(localized: "Command copied")) })
                    }
                }
            }

            if let shot = model.resolve(item.screenshotUrl) {
                section("Screenshot", open: shot) {
                    Picture(url: shot, kind: item.kind)
                }
            } else if takesShot {
                section("Screenshot") {
                    if item.screenshotFailed {
                        Text("Couldn't capture the page.").font(Compact.small).foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 6) {
                            RowSpinner()
                            Text("Capturing the page…").font(Compact.small).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            section("Note") {
                TextEditor(text: $note)
                    .font(Compact.font)
                    .scrollContentBackground(.hidden)
                    // Twice as tall where there is a note already, so more of
                    // it reads at once; by the saved note, so typing into an
                    // empty one doesn't make the box jump.
                    .frame(minHeight: item.note.isEmpty ? 110 : 220)
                    .padding(4)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
            }

            if let comment = item.ai?.comment, !comment.isEmpty {
                section("AI") {
                    Text(verbatim: comment)
                        .font(Compact.small)
                        .textSelection(.enabled)
                }
            }
        }
        .buttonStyle(StillButtonStyle())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let error {
                Text(verbatim: error).font(Compact.small).foregroundStyle(.red)
            }
            if canMove {
                // Its menu goes up, over what scrolls: under it there is
                // only the row of buttons, and then the foot of the box.
                CompactDropdown(
                    label: "Category",
                    options: stashStores.map(\.store),
                    selection: $store,
                    name: { kindName(storeKind($0) ?? $0) },
                    opensUp: true
                )
                .font(Compact.font)
                .disabled(busy != nil)
                .padding(.bottom, 2)
            }
            HStack(spacing: 10) {
                Toggle("NSFW", isOn: $nsfw)
                    .toggleStyle(CheckToggleStyle())
                    .font(Compact.small)
                Spacer()
                Button("Delete", role: .destructive, action: onDelete)
                    .font(Compact.small)
                    .foregroundStyle(.red)
                Button {
                    run(.saving, closing: true) { try await model.update(item, note: note, nsfw: nsfw, store: store) }
                } label: {
                    HStack(spacing: 6) {
                        Text("Save")
                        if busy == .saving { RowSpinner().tint(.white) }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: Compact.row)
                    .background(dirty ? Color.black : Color(white: 0.78), in: RoundedRectangle(cornerRadius: Compact.corner))
                }
                .allowsHitTesting(dirty && busy == nil)
            }
            .buttonStyle(StillButtonStyle())
        }
        .padding(.horizontal, Compact.inset)
    }

    @ViewBuilder private func section<Content: View>(_ label: LocalizedStringKey, open: URL? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(Compact.small.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let open {
                    Button("Open ↗") { openURL(open) }
                        .font(Compact.small)
                }
            }
            content()
        }
    }

    // MARK: - doing

    /// A note's pictures, in order. One written before notes took several
    /// lists only the one it has.
    private var pictures: [URL] {
        let paths = item.imageUrls.isEmpty ? [item.iconUrl].compactMap { $0 } : item.imageUrls
        return paths.compactMap { model.resolve($0) }
    }

    /// The type line, as the web's: "[Source] Kind", without the source for a
    /// page or a note.
    private var meta: String {
        let kind = kindName(item.kind)
        guard item.kind != "page", item.kind != "note", let source else { return kind }
        return "[\(source)] \(kind)"
    }

    private var stashedDate: String? {
        guard let stashedAt = item.stashedAt else { return nil }
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = parser.date(from: stashedAt) ?? ISO8601DateFormatter().date(from: stashedAt)
        return date?.formatted(date: .abbreviated, time: .shortened)
    }

    private func run(_ what: Busy, closing: Bool = false, _ work: @escaping () async throws -> Void) {
        busy = what
        error = nil
        Task {
            do {
                try await work()
                busy = nil
                if closing { onClose() }
            } catch {
                busy = nil
                self.error = error.localizedDescription
            }
        }
    }

    private func show(_ word: String) {
        toast = word
    }
}

/// The wheel in an icon's place while what it does is being done: in the
/// same square, so nothing beside it moves (as rab's brain does).
private struct IconSpinner: View {
    var body: some View {
        ProgressView()
            .controlSize(.small)
            .frame(width: BarIcon.side, height: BarIcon.side)
    }
}

/// A word with its icon after it, for the link's actions.
private struct LinkLabel: View {
    let title: LocalizedStringKey
    let icon: String

    init(_ title: LocalizedStringKey, icon: String) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        HStack(spacing: 3) {
            Text(title)
            Image(systemName: icon).imageScale(.small)
        }
    }
}

/// A picture as wide as the box, at its own shape.
private struct Picture: View {
    let url: URL
    let kind: String

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
            } else if phase.error == nil {
                HStack { RowSpinner(); Spacer() }
            } else {
                Image(systemName: kindSymbol(kind))
                    .font(.system(size: 26))
                    .foregroundStyle(.secondary)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Compact.corner))
    }
}

/// The commands a CLI (ft, yt) is run with for this link: pressed, one is
/// copied. The ? says what they are and where the tool is.
private struct CommandRow: View {
    let tool: String
    let url: URL
    let actions: [(flag: String, label: LocalizedStringKey)]
    let repo: String
    let copied: () -> Void

    @State private var help = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(actions, id: \.flag) { action in
                    Button {
                        UIPasteboard.general.string = "\(tool) -\(action.flag)u \"\(url.absoluteString)\""
                        copied()
                    } label: {
                        Text(action.label)
                            .font(Compact.small)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.6)))
                    }
                }
                Button { help.toggle() } label: {
                    Text(verbatim: "?")
                        .font(Compact.small)
                        .frame(width: 22, height: 22)
                        .overlay(Circle().stroke(Color.black.opacity(0.6)))
                }
                .accessibilityLabel("About these commands")
            }
            if help, let link = URL(string: repo) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("These commands use the \(tool) CLI. See its README for setup and usage:")
                    Link(destination: link) { Text(verbatim: "\(repo.replacingOccurrences(of: "https://", with: "")) ↗") }
                }
                .font(Compact.small)
                .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(StillButtonStyle())
    }
}

/// A YouTube player, in a page of its own sent as from the stash server: the
/// player refuses a page that says it is from nowhere.
private struct VideoEmbed: UIViewRepresentable {
    let url: URL
    let origin: URL?

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.scrollView.isScrollEnabled = false
        view.isOpaque = false
        view.backgroundColor = .black
        let html = """
        <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style>
        <iframe src="\(url.absoluteString)?playsinline=1" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe>
        """
        view.loadHTMLString(html, baseURL: origin)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}

// MARK: - links

/// How a link's site is called (as the web's sourceName): a known platform
/// by its name, any other by its bare domain; nil without a usable link.
func sourceName(_ link: String) -> String? {
    guard let host = URL(string: link)?.host()?.lowercased() else { return nil }
    let bare = host.replacing(/^(www\.|m\.)/, with: "")
    for (domain, name) in sourceNames where bare == domain || bare.hasSuffix("." + domain) {
        return name
    }
    return bare
}

private let sourceNames: [(String, String)] = [
    ("apps.apple.com", "App Store"), ("itunes.apple.com", "App Store"), ("play.google.com", "Google Play"),
    ("x.com", "X"), ("twitter.com", "X"), ("threads.net", "Threads"), ("threads.com", "Threads"),
    ("instagram.com", "Instagram"), ("instagr.am", "Instagram"),
    ("xiaohongshu.com", "RedNote"), ("xhslink.com", "RedNote"), ("rednote.com", "RedNote"),
    ("facebook.com", "Facebook"), ("fb.com", "Facebook"), ("fb.watch", "Facebook"),
    ("bsky.app", "Bluesky"), ("mastodon.social", "Mastodon"), ("zhihu.com", "Zhihu"),
    ("youtube.com", "YouTube"), ("youtu.be", "YouTube"),
    ("bilibili.com", "Bilibili"), ("b23.tv", "Bilibili"), ("bilibili.tv", "Bilibili"),
    ("tiktok.com", "TikTok"), ("vimeo.com", "Vimeo"), ("twitch.tv", "Twitch"),
    ("nicovideo.jp", "niconico"), ("nico.ms", "niconico"), ("pornhub.com", "Pornhub"),
    ("channels.weixin.qq.com", "WeChat"), ("weixin.qq.com", "WeChat"),
    ("chatgpt.com", "ChatGPT"), ("chat.openai.com", "ChatGPT"),
    ("gemini.google.com", "Gemini"), ("g.co", "Gemini"), ("grok.com", "Grok"), ("x.ai", "Grok"),
    ("claude.ai", "Claude"), ("doubao.com", "Doubao"),
    ("github.com", "GitHub"), ("gitlab.com", "GitLab"), ("bitbucket.org", "Bitbucket"),
    ("codeberg.org", "Codeberg"), ("gitee.com", "Gitee"),
]

/// A YouTube watch, share, shorts or live link as its no-cookie player's
/// address (as the web's videoEmbedUrl); nil for anything else.
func videoEmbedURL(_ link: String) -> URL? {
    guard let components = URLComponents(string: link), let rawHost = components.host?.lowercased() else { return nil }
    let host = rawHost.replacing(/^(www\.|m\.)/, with: "")
    guard host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }
    let parts = components.path.split(separator: "/").map(String.init)
    let id: String?
    if host == "youtu.be" {
        id = parts.first
    } else if components.path == "/watch" {
        id = components.queryItems?.first { $0.name == "v" }?.value
    } else if parts.count >= 2, ["embed", "shorts", "live"].contains(parts[0]) {
        id = parts[1]
    } else {
        id = nil
    }
    guard let id, id.wholeMatch(of: /[\w-]{6,20}/) != nil else { return nil }
    return URL(string: "https://www.youtube-nocookie.com/embed/\(id)")
}
