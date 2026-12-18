import SwiftUI

/// The stash: what is in it, the newest first, under the bar — the find
/// box; the plus, which writes a note; the clipboard, which stashes what was
/// copied; the account; and the arrow.
/// Things mostly arrive from other apps' share sheets; the list is asked for
/// again whenever the app comes back to the front, so they are there.
struct StashView: View {
    @Environment(StashModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    /// What was pasted, being stashed in the box over the list.
    @State private var draft: StashDraft?
    @State private var account = false
    /// Whether settings.json is up, being edited.
    @State private var editingSettings = false
    /// Whether a new note is being written, in its box over the list.
    @State private var writingNote = false
    @State private var nothingToPaste = false
    /// The item a long press asked to delete.
    @State private var deleting: StashItem?
    /// The item whose detail box is up (held, or pressed with no page to open).
    /// Kept by id and looked up in the list, so what is saved, refreshed or
    /// thought about shows at once — and a deleted one closes it.
    @State private var detailID: String?
    private var detail: StashItem? { detailID.flatMap { id in model.items.first { $0.id == id } } }
    /// Shown as cards, in a grid, rather than as a list: remembered.
    @AppStorage("showsCards") private var showsCards = false
    /// Whether the find box is up at the top, and what is typed in it.
    @State private var finding = false
    @State private var query = ""
    @FocusState private var findFocused: Bool
    /// How far the list has scrolled under the bar: what its top edge fades by.
    @State private var scrollFade = ScrollFadeState()
    /// Rows fade out over this strip under the bar once they scroll up to it.
    private static let topFadeHeight: CGFloat = 16

    /// What the list shows: everything, or only what matches the find box —
    /// by name, note, byline or kind, case and accents ignored.
    private var shown: [StashItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard finding, !q.isEmpty else { return model.items }
        return model.items.filter { item in
            [item.title, item.note, item.byline, kindName(item.kind)].contains {
                $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
    }

    var body: some View {
        list
            .modifier(ScrollOffsetReader(fade: scrollFade, limit: Self.topFadeHeight))
            // The other list starts from its top, whatever this one was scrolled to.
            .onChange(of: showsCards) { scrollFade.offset = 0 }
            .safeAreaInset(edge: .top, spacing: 0) {
              VStack(spacing: 0) {
                StashHeader {
                    Button(action: toggleFind) {
                        BarIcon(name: "magnifyingglass", scale: 0.9)
                    }
                    .accessibilityLabel(finding ? "Close find" : "Find")
                    // Beside the magnifier, as the website's + is beside its
                    // search box: a note written here, not read from a link.
                    Button { writingNote = true } label: {
                        BarIcon(name: "plus", scale: 0.75)
                    }
                    .accessibilityLabel("Add note")
                    Button(action: paste) {
                        BarIcon(name: "doc.on.clipboard")
                    }
                    .accessibilityLabel("Stash what was copied")
                    // Cards or a list: the icon is what pressing it turns to.
                    Button { showsCards.toggle() } label: {
                        BarIcon(name: showsCards ? "list.bullet" : "square.grid.2x2", scale: 0.9)
                    }
                    .accessibilityLabel(showsCards ? "Show as a list" : "Show as cards")
                    Button { account = true } label: {
                        BarIcon(name: "person", scale: 0.9)
                    }
                    .accessibilityLabel("Account")
                    RefreshButton(scale: BarIcon.side * 0.8 / RefreshIcon.side) { await model.load() }
                        .frame(width: BarIcon.side, height: BarIcon.side)
                        // A little lower than the middle: the arrowhead
                        // stands up over the ring, and the whole looks high
                        // beside the bar's other icons without.
                        .offset(y: 1.5)
                }
                .buttonStyle(StillButtonStyle())
                if finding { findBox }
              }
              // Hung under the bar, over the list: its top edge fades into the
              // ground instead of being cut off by the bar.
              .overlay(alignment: .bottom) {
                  TopFade(fade: scrollFade)
                      .alignmentGuide(.bottom) { $0[.top] }
              }
            }
            .background(Stash.background.ignoresSafeArea())
            .overlay { pasted }
            .overlay {
                if let item = detail {
                    ItemModal(item: item, onClose: { detailID = nil }, onDelete: { deleting = item })
                        .id(item.id)
                }
            }
            .overlay {
                if editingSettings {
                    SettingsModal(onClose: { editingSettings = false })
                }
            }
            .overlay {
                if writingNote {
                    NoteModal(onClose: { writingNote = false })
                }
            }
            .compactDialog(
                isPresented: $account,
                title: Text(verbatim: model.username ?? ""),
                message: Text("Signed in to \(model.server)"),
                other: ("Edit settings.json", { editingSettings = true }),
                confirm: "Sign out"
            ) {
                Task { await model.signOut() }
            }
            .compactDialog(
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                title: Text("Delete this from your stash?"),
                message: deleting.map { Text(verbatim: $0.title) },
                confirm: "Delete"
            ) {
                guard let item = deleting else { return }
                Task {
                    do {
                        try await model.delete(item)
                    } catch {
                        model.loadError = error.localizedDescription
                    }
                }
            }
            .compactDialog(
                isPresented: $nothingToPaste,
                title: Text("Nothing to stash"),
                message: Text("Copy a link, some words or a picture first."),
                confirm: "OK",
                destructive: false
            ) {}
            .task { await model.load() }
            .onChange(of: scenePhase) {
                if scenePhase == .active { Task { await model.load() } }
            }
            .onChange(of: model.isSignedIn) {
                if !model.isSignedIn {
                    draft = nil
                    editingSettings = false
                    writingNote = false
                }
            }
    }

    /// The find box under the bar: what is typed narrows the list at once.
    private var findBox: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Find", text: $query)
                .focused($findFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { findFocused = false }
            // Always there: closes the find box, and with it the search.
            Button(action: toggleFind) {
                Image(systemName: "xmark").foregroundStyle(.secondary)
            }
            .buttonStyle(StillButtonStyle())
            .accessibilityLabel("Close find")
        }
        .compactRow()
        .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
        .padding(.horizontal, Compact.margin)
        .padding(.bottom, 6)
        .background(Stash.background)
    }

    /// The magnifier opens the find box with the keyboard up; pressed again,
    /// it closes it and the whole list comes back.
    private func toggleFind() {
        finding.toggle()
        if finding {
            findFocused = true
        } else {
            query = ""
            findFocused = false
        }
    }

    @ViewBuilder private var list: some View {
        if model.items.isEmpty && model.loading && model.loadError == nil {
            // The first time the list is asked for: the wheel in the middle
            // of the screen — of all of it, the bar and the edges too.
            RowSpinner()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
        } else if model.items.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: Compact.gap) {
                    if let error = model.loadError {
                        Text(error).foregroundStyle(.red)
                    }
                    if model.loading {
                        HStack { RowSpinner(); Spacer() }
                    } else if model.isSignedIn {
                        Text("Nothing stashed yet.")
                        Text("In any app — Safari, YouTube, X, the App Store — press Share and choose stash. Not in the row? Press More at its end and turn stash on. Or copy a link and press the clipboard above, or press + to write a note.")
                            .font(Compact.small)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, Compact.margin + Compact.inset)
                .padding(.top, Compact.gap)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if showsCards {
            // Pulled down two thirds of a card, the grid is asked for again.
            PullToRefresh(distance: { StashGrid.side(in: $0) * 2 / 3 }, action: { await model.load() }) {
                VStack(alignment: .leading, spacing: Compact.gap) {
                    if let error = model.loadError {
                        Text(error).foregroundStyle(.red).font(Compact.small)
                    }
                    if shown.isEmpty { noMatch }
                    LazyVGrid(columns: StashGrid.columns, spacing: StashGrid.gap) {
                        ForEach(shown) { item in
                            card(item)
                        }
                    }
                }
                .padding(.horizontal, Compact.margin)
                .padding(.vertical, Compact.gap)
            }
        } else {
            // The rows in the same scroll view the cards are in, and not a
            // List, so that pulled down — as far as the cards are — they are
            // asked for again in just the same way: one white box, a line
            // between each two rows.
            PullToRefresh(distance: { StashGrid.side(in: $0) * 2 / 3 }, action: { await model.load() }) {
                VStack(alignment: .leading, spacing: Compact.gap) {
                    if let error = model.loadError {
                        Text(error).foregroundStyle(.red).font(Compact.small)
                    }
                    if shown.isEmpty { noMatch }
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { item in
                            row(item)
                            if item.id != shown.last?.id {
                                // From under the name, as a list's lines are.
                                Divider().padding(.leading, Compact.inset + 32 + 10)
                            }
                        }
                    }
                    .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
                }
                .padding(.horizontal, Compact.margin)
                .padding(.vertical, Compact.gap)
            }
        }
    }

    private var noMatch: some View {
        Text("Nothing matches “\(query)”.")
            .font(Compact.small)
            .foregroundStyle(.secondary)
    }

    /// One item: its picture, its name, and under it its kind and whose — a
    /// note's words instead, for a note. Pressed, its page opens (a note, here);
    /// held, its detail box, where it can be deleted.
    private func row(_ item: StashItem) -> some View {
        HStack(spacing: 10) {
            Thumb(url: model.resolve(item.iconUrl), kind: item.kind, side: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: item.title)
                    .lineLimit(1)
                Text(verbatim: subtitle(item))
                    .font(Compact.small)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, Compact.inset)
        .foregroundStyle(.black)
        .pressable(onTap: { open(item) }, onHold: { detailID = item.id })
    }

    /// One item as a card of the grid. Pressed, its page opens; held, its
    /// detail box, as a row's.
    private func card(_ item: StashItem) -> some View {
        StashTile(item: item, picture: model.resolve(item.iconUrl))
            .pressable(onTap: { open(item) }, onHold: { detailID = item.id })
    }

    /// Its page, where it has one; a written note has none, so it opens here.
    private func open(_ item: StashItem) {
        if !item.url.isEmpty, let url = URL(string: item.url) {
            openURL(url)
        } else {
            detailID = item.id
        }
    }

    private func subtitle(_ item: StashItem) -> String {
        if item.kind == "note" { return item.note.isEmpty ? kindName(item.kind) : item.note }
        let words = [kindName(item.kind), item.byline].filter { !$0.isEmpty }.joined(separator: " · ")
        return item.note.isEmpty ? words : "\(words) — \(item.note)"
    }

    private func paste() {
        guard let shared = Shared.fromPasteboard() else {
            nothingToPaste = true
            return
        }
        draft = model.draft(for: shared)
    }

    /// The card what was pasted is stashed with, in a box over the list.
    @ViewBuilder private var pasted: some View {
        if let draft {
            ZStack {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture { self.draft = nil }
                VStack(alignment: .leading, spacing: Compact.gap) {
                    StashCard(draft: draft) { stashed in
                        self.draft = nil
                        if stashed { Task { await model.load() } }
                    }
                    // Above Cancel: the card's category menu drops over it.
                    .zIndex(1)
                    Button {
                        self.draft = nil
                    } label: {
                        Text("Cancel")
                            .font(Compact.small)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Compact.inset)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(StillButtonStyle())
                }
                .compactBox(width: 300)
            }
            .transaction { $0.animation = nil }
        }
    }
}

/// How far the list has scrolled down from its top, as far as the top fade
/// cares. Observable, so only the fade redraws as it changes.
@Observable
private final class ScrollFadeState {
    var offset: CGFloat = 0
}

/// The soft edge under the bar: there only once rows have scrolled under it,
/// and growing with the scroll, so the first rows are not dimmed at rest.
private struct TopFade: View {
    let fade: ScrollFadeState

    var body: some View {
        LinearGradient(colors: [Stash.background, Stash.background.opacity(0)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: fade.offset)
            .allowsHitTesting(false)
    }
}

/// Reports how far a scroll view has scrolled down from its top, in whole
/// points and clamped to `0...limit`. Needs iOS 18; on iOS 17 the offset stays
/// at zero, which only leaves the fade out.
private struct ScrollOffsetReader: ViewModifier {
    let fade: ScrollFadeState
    let limit: CGFloat

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { geometry in
                min(max(geometry.contentOffset.y + geometry.contentInsets.top, 0), limit).rounded()
            } action: { _, new in
                fade.offset = new
            }
        } else {
            content
        }
    }
}

private extension View {
    /// A press opens, a hold (half a second) brings up the detail box.
    func pressable(onTap: @escaping () -> Void, onHold: @escaping () -> Void) -> some View {
        modifier(Pressable(onTap: onTap, onHold: onHold))
    }
}

/// While held, the item swells a little, as the system's own hold does
/// before its menu; held long enough, it springs back and its box comes up.
/// The hold is claimed first, so letting go after it is not also a press.
private struct Pressable: ViewModifier {
    let onTap: () -> Void
    let onHold: () -> Void

    @State private var pressing = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .scaleEffect(pressing ? 1.06 : 1)
            .animation(pressing ? .easeOut(duration: 0.5) : .spring(duration: 0.25), value: pressing)
            .zIndex(pressing ? 1 : 0)
            .onTapGesture(perform: onTap)
            .onLongPressGesture(minimumDuration: 0.5) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                pressing = false
                onHold()
            } onPressingChanged: { isPressing in
                pressing = isPressing
            }
    }
}
