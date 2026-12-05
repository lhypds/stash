import SwiftUI

/// The account's settings.json, as text, in a box over the list — what the
/// website's settings box is: the whole file to change and save. It has to
/// be a JSON object; a safeIPs rule the server cannot read is refused and
/// said under the text, which stays as typed so the typo can be put right.
struct SettingsModal: View {
    @Environment(StashModel.self) private var model

    let onClose: () -> Void

    @State private var text = ""
    /// The text as the server last had it: Save waits for a change from it.
    @State private var saved: String?
    @State private var saving = false
    @State private var error: String?

    private var dirty: Bool { saved != nil && text != saved }

    var body: some View {
        GeometryReader { screen in
            ZStack {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)
                VStack(alignment: .leading, spacing: Compact.gap) {
                    header
                    editor
                        .frame(height: min(screen.size.height * 0.6, 420))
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
        .task { await load() }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Text(verbatim: "settings.json")
                .fontWeight(.semibold)
            Spacer(minLength: 8)
            Button(action: onClose) { BarIcon(name: "xmark", scale: 0.7) }
                .accessibilityLabel("Close")
        }
        .buttonStyle(StillButtonStyle())
        .padding(.horizontal, Compact.inset)
    }

    @ViewBuilder private var editor: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(.system(.footnote, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .scrollContentBackground(.hidden)
                .padding(4)
                .onChange(of: text) {
                    error = nil
                    // The keyboard's smart quotes would make the JSON
                    // unreadable: they are put back to straight ones.
                    let straight = Self.straightened(text)
                    if straight != text { text = straight }
                }
            if saved == nil && error == nil {
                RowSpinner().padding(12)
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let error {
                Text(verbatim: error).font(Compact.small).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button(action: save) {
                    HStack(spacing: 6) {
                        Text("Save")
                        if saving { RowSpinner().tint(.white) }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: Compact.row)
                    .background(dirty ? Color.black : Color(white: 0.78), in: RoundedRectangle(cornerRadius: Compact.corner))
                }
                .allowsHitTesting(dirty && !saving)
            }
            .buttonStyle(StillButtonStyle())
        }
        .padding(.horizontal, Compact.inset)
    }

    private static func straightened(_ text: String) -> String {
        text.replacing(/[“”„]/, with: "\"").replacing(/[‘’]/, with: "'")
    }

    private func load() async {
        do {
            let fetched = try await model.settings()
            text = fetched
            saved = fetched
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save() {
        saving = true
        error = nil
        let submitted = text
        Task {
            do {
                try await model.saveSettings(submitted)
                saving = false
                onClose()
            } catch {
                saving = false
                self.error = error.localizedDescription
            }
        }
    }
}
