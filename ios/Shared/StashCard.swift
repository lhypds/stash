import SwiftUI
import UIKit

/// What was handed to stash — shared from another app, or pasted in the app:
/// a link, which the server reads into an item; or words or a picture, which
/// become a note.
enum Shared {
    case link(URL)
    case text(String)
    case image(UIImage)

    /// Words as what they hold: the first web link in them, where there is
    /// one — an app that shares a post as its text and its address, say —
    /// and the words themselves, as a note, where there is none.
    static func from(text: String) -> Shared? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue),
           let url = detector.matches(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed))
               .compactMap(\.url).first(where: { ["http", "https"].contains($0.scheme?.lowercased()) }) {
            return .link(url)
        }
        return .text(trimmed)
    }

    /// What is on the clipboard: a link, words or a picture, in that order.
    static func fromPasteboard() -> Shared? {
        let board = UIPasteboard.general
        if let url = board.url, ["http", "https"].contains(url.scheme?.lowercased()) { return .link(url) }
        if let text = board.string, let shared = from(text: text) { return shared }
        if let image = board.image { return .image(image) }
        return nil
    }
}

/// Stashing one thing: reading the link, then the note to go with it, then
/// stashing it — what the card shows and does.
@MainActor
@Observable
final class StashDraft {
    enum Phase: Equatable {
        /// The server is reading the link.
        case reading
        /// Ready to be stashed.
        case ready
        case stashing
        /// Stashed — or found in the stash already (`already`).
        case done
    }

    let shared: Shared
    let api: StashAPI
    private(set) var phase: Phase = .ready
    private(set) var analyzed: Analyzed?
    private(set) var error: String?
    /// It was in the stash before: nothing was added.
    private(set) var already = false
    var note = ""
    /// The shelf a link is filed on: the one the server read it onto, until
    /// another is chosen from the card's category menu (as the website's
    /// "stash as"). Means nothing for words or a picture, which are notes.
    var store = "pages"

    init(shared: Shared, api: StashAPI) {
        self.shared = shared
        self.api = api
        if case .text(let text) = shared { note = text }
        if case .link = shared { phase = .reading }
    }

    /// What the item is called as it will be filed: the chosen shelf's kind
    /// — the server names it by the shelf, whatever it was read as.
    var kind: String {
        storeKind(store) ?? analyzed?.kind ?? "page"
    }

    /// Has the link read, where it is one.
    func read() async {
        guard case .link(let url) = shared, analyzed == nil else { return }
        phase = .reading
        error = nil
        do {
            let read = try await api.analyze(url)
            analyzed = read
            store = read.store
            phase = .ready
        } catch {
            self.error = error.localizedDescription
            phase = .ready
        }
    }

    var canStash: Bool {
        guard phase == .ready else { return false }
        switch shared {
        case .link: return analyzed != nil
        case .text: return !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .image: return true
        }
    }

    func stash() async {
        guard canStash else { return }
        phase = .stashing
        error = nil
        do {
            switch shared {
            case .link:
                guard let analyzed else { return }
                try await api.stash(analyzed, as: store, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
            case .text:
                try await api.note(note)
            case .image(let image):
                let jpeg = await Task.detached(priority: .userInitiated) { Self.jpeg(of: image) }.value
                try await api.note(note.trimmingCharacters(in: .whitespacesAndNewlines), images: [jpeg].compactMap { $0 })
            }
            phase = .done
        } catch let error as APIError where error.code == "ALREADY_STASHED" {
            already = true
            phase = .done
        } catch {
            self.error = error.localizedDescription
            phase = .ready
        }
    }

    /// A picture as the JPEG a note takes: no longer than 2048 pixels a side,
    /// which keeps it well under the server's 8 MB.
    nonisolated static func jpeg(of image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height) * image.scale
        let limit: CGFloat = 2048
        var picture = image
        if longest > limit {
            let scale = limit / longest
            let size = CGSize(width: image.size.width * image.scale * scale, height: image.size.height * image.scale * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            picture = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
        }
        return picture.jpegData(compressionQuality: 0.85)
    }
}

/// The card one thing is stashed with: what it is — the link as the server
/// read it, the picture, or the words — a note to go with it, and the button.
struct StashCard: View {
    @Bindable var draft: StashDraft
    /// Done with it: `stashed` where something is in the stash now.
    let close: (_ stashed: Bool) -> Void

    @FocusState private var writing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            if case .text = draft.shared {
                // Words are the note itself: the box to write in is all there is.
                TextField("Note", text: $draft.note, axis: .vertical)
                    .lineLimit(3...10)
                    .focused($writing)
                    .padding(.vertical, 7)
                    .compactRow()
                    .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
            } else {
                preview
                    .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
                // A link, once read, can be filed on another shelf than the
                // one the server picked: the menu drops over the note and
                // the button, so it is above them (see CompactDropdown).
                if case .link = draft.shared, let analyzed = draft.analyzed {
                    CompactDropdown(
                        label: "Category",
                        options: stashStores.map(\.store),
                        selection: $draft.store,
                        name: { kindName(storeKind($0) ?? $0) },
                        tag: { $0 == analyzed.store ? "default" : nil }
                    )
                }
                TextField("Add a note", text: $draft.note, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($writing)
                    .padding(.vertical, 7)
                    .compactRow()
                    .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
            }

            if draft.phase == .done {
                BlackButton(title: draft.already ? "Already stashed" : "Stashed") {}
            } else {
                BlackButton(title: "Stash", ready: draft.canStash, busy: draft.phase == .stashing) {
                    writing = false
                    Task {
                        await draft.stash()
                        if draft.phase == .done {
                            // Long enough to read what the button says.
                            try? await Task.sleep(for: .milliseconds(700))
                            close(!draft.already)
                        }
                    }
                }
            }

            if let error = draft.error {
                VStack(alignment: .leading, spacing: 6) {
                    Text(error).foregroundStyle(.red)
                    if case .link = draft.shared, draft.analyzed == nil {
                        Button("Try again") { Task { await draft.read() } }
                            .buttonStyle(StillButtonStyle())
                            .foregroundStyle(.secondary)
                    }
                }
                .font(Compact.small)
                .padding(.horizontal, Compact.inset)
            }
        }
        .transaction { $0.animation = nil }
        .task { await draft.read() }
    }

    /// What is being stashed, in a row: its picture and what it is called,
    /// and under that what kind of thing it is and whose.
    @ViewBuilder private var preview: some View {
        HStack(spacing: 10) {
            switch draft.shared {
            case .image(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text("A picture")
                    Text("Stashed as a note").font(Compact.small).foregroundStyle(.secondary)
                }
            case .link(let url):
                Thumb(url: draft.analyzed?.icon.flatMap(URL.init(string:)), kind: draft.kind, side: 44)
                VStack(alignment: .leading, spacing: 2) {
                    if let analyzed = draft.analyzed {
                        Text(verbatim: analyzed.name.flatMap { $0.isEmpty ? nil : $0 } ?? url.absoluteString)
                            .lineLimit(3)
                        // Its kind as it will be filed, so choosing another
                        // category shows here at once.
                        Text(verbatim: [kindName(draft.kind), analyzed.byline ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(Compact.small)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(verbatim: url.host() ?? url.absoluteString).lineLimit(1)
                        HStack(spacing: 6) {
                            if draft.phase == .reading {
                                Text("Reading the link…")
                                RowSpinner()
                            } else {
                                Text(verbatim: url.absoluteString).lineLimit(1)
                            }
                        }
                        .font(Compact.small)
                        .foregroundStyle(.secondary)
                    }
                }
            case .text:
                EmptyView()
            }
            Spacer(minLength: 0)
        }
        .padding(Compact.inset - 2)
    }
}

/// An item's picture — its icon or thumbnail — in a rounded square; the
/// symbol of its kind where it has none, or none that can be shown.
struct Thumb: View {
    let url: URL?
    let kind: String
    var side: CGFloat = 32

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                ZStack {
                    Color(white: 0.93)
                    Image(systemName: kindSymbol(kind))
                        .font(.system(size: side * 0.42))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.2))
    }
}
