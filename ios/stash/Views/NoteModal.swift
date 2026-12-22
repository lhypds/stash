import PhotosUI
import SwiftUI

/// A new note, written in a box over the list — what the website's note form
/// is: the words, whose first line is the note's name; pictures from the
/// photo library to go with them, or on their own; the nsfw flag and the AI
/// box; and Stash. Stashed, it is in the list and the box is gone.
struct NoteModal: View {
    @Environment(StashModel.self) private var model

    let onClose: () -> Void

    @State private var text = ""
    /// The pictures in the note, in the order they were chosen.
    @State private var images: [Attached] = []
    /// What was chosen in the photo library, while it is being read in.
    @State private var picks: [PhotosPickerItem] = []
    @State private var loadingPicture = false
    @State private var nsfw = false
    @State private var ai = false
    @State private var saving = false
    @State private var error: String?
    @FocusState private var writing: Bool

    /// A picture in the note. Its own id, so that taking one out of the
    /// middle leaves the others where they are.
    private struct Attached: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    /// A picture on its own is enough; only a blank note with none is nothing.
    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && images.isEmpty }

    /// How many more pictures the note has room for.
    private var room: Int { StashAPI.maxNoteImages - images.count }

    var body: some View {
        GeometryReader { screen in
            ZStack {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)
                VStack(alignment: .leading, spacing: Compact.gap) {
                    header
                    ScrollView {
                        form
                            .padding(.horizontal, 4)
                            .padding(.bottom, 4)
                    }
                    .frame(maxHeight: screen.size.height * 0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    footer
                }
                .padding(8)
                .frame(maxWidth: min(screen.size.width - 2 * Compact.margin, 440))
                .background(Stash.background, in: RoundedRectangle(cornerRadius: Compact.corner + 4))
                .compositingGroup()
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .transaction { $0.animation = nil }
        // The keyboard is up as the box is: writing is what it is for.
        .onAppear { writing = true }
        .onChange(of: picks) { readPictures() }
    }

    // MARK: - parts

    private var header: some View {
        HStack(spacing: 14) {
            Text("New note")
                .fontWeight(.semibold)
            Spacer(minLength: 8)
            Button(action: onClose) { BarIcon(name: "xmark", scale: 0.7) }
                .accessibilityLabel("Close")
        }
        .buttonStyle(StillButtonStyle())
        .disabled(saving)
        .padding(.horizontal, 4)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            TextEditor(text: $text)
                .font(Compact.font)
                .scrollContentBackground(.hidden)
                .focused($writing)
                .frame(minHeight: 160)
                .padding(4)
                // The word the field is waiting for, where nothing is
                // written yet: a TextEditor has no placeholder of its own.
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Note")
                            .foregroundStyle(Color(white: 0.7))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }
                }
                .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
                .accessibilityLabel("Note")

            // The pictures: chosen from the photo library, as many at once as
            // there is room for, and shown under the button once they are in,
            // each with the cross that takes it out again.
            HStack(spacing: 8) {
                PhotosPicker(selection: $picks, maxSelectionCount: max(room, 1), selectionBehavior: .ordered, matching: .images) {
                    Text("+ Image")
                        .font(Compact.small)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.6)))
                }
                .disabled(saving || loadingPicture || room <= 0)
                .opacity(room <= 0 ? 0.35 : 1)
                if loadingPicture { RowSpinner() }
                if images.count > 1 {
                    Text(verbatim: "\(images.count) / \(StashAPI.maxNoteImages)")
                        .font(Compact.small)
                        .foregroundStyle(.secondary)
                }
            }

            // One picture is shown whole; several are squares, three across.
            if images.count == 1, let only = images.first {
                Image(uiImage: only.image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: Compact.corner))
                    .overlay(alignment: .topTrailing) { cross(for: only) }
            } else if images.count > 1 {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(images) { attached in
                        Color.clear
                            .aspectRatio(1, contentMode: .fit)
                            .overlay { Image(uiImage: attached.image).resizable().scaledToFill() }
                            .clipShape(RoundedRectangle(cornerRadius: Compact.corner))
                            .overlay(alignment: .topTrailing) { cross(for: attached) }
                    }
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
            HStack(spacing: 10) {
                Toggle("NSFW", isOn: $nsfw)
                    .toggleStyle(CheckToggleStyle())
                Toggle(isOn: $ai) { Text(verbatim: "AI") }
                    .toggleStyle(CheckToggleStyle())
                Spacer()
                Button(action: save) {
                    HStack(spacing: 6) {
                        Text("Stash")
                        if saving { RowSpinner().tint(.white) }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: Compact.row)
                    .background(empty ? Color(white: 0.78) : Color.black, in: RoundedRectangle(cornerRadius: Compact.corner))
                }
                .allowsHitTesting(!empty && !saving)
            }
            .font(Compact.small)
            .buttonStyle(StillButtonStyle())
        }
        .padding(.horizontal, 4)
    }

    // MARK: - doing

    /// The cross on a picture, which takes it out of the note.
    private func cross(for attached: Attached) -> some View {
        Button { images.removeAll { $0.id == attached.id } } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.black.opacity(0.6), in: Circle())
        }
        .padding(6)
        .disabled(saving)
        .accessibilityLabel("Remove image")
    }

    /// Reads what was chosen in the photo library into the box, in the order
    /// it was chosen. Then the choice is let go of, so that the library opens
    /// with nothing ticked, and a picture taken out can be chosen again.
    private func readPictures() {
        guard !picks.isEmpty, !loadingPicture else { return }
        let chosen = Array(picks.prefix(max(room, 0)))
        loadingPicture = true
        error = nil
        Task {
            var missed = false
            for pick in chosen {
                if let data = try? await pick.loadTransferable(type: Data.self), let picture = UIImage(data: data) {
                    images.append(Attached(image: picture))
                } else {
                    missed = true
                }
            }
            if missed { error = String(localized: "Couldn't load the picture.") }
            loadingPicture = false
            picks = []
        }
    }

    private func save() {
        guard !empty, !saving else { return }
        writing = false
        saving = true
        error = nil
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pictures = images.map(\.image)
        Task {
            do {
                let jpegs = await Task.detached(priority: .userInitiated) { pictures.compactMap { StashDraft.jpeg(of: $0) } }.value
                try await model.note(words, images: jpegs, nsfw: nsfw, ai: ai)
                saving = false
                onClose()
            } catch {
                saving = false
                self.error = error.localizedDescription
            }
        }
    }
}
