import PhotosUI
import SwiftUI

/// A new note, written in a box over the list — what the website's note form
/// is: the words, whose first line is the note's name; a picture from the
/// photo library to go with them, or on its own; the nsfw flag and the AI
/// box; and Stash. Stashed, it is in the list and the box is gone.
struct NoteModal: View {
    @Environment(StashModel.self) private var model

    let onClose: () -> Void

    @State private var text = ""
    @State private var image: UIImage?
    /// What was chosen in the photo library, while it is being read in.
    @State private var pick: PhotosPickerItem?
    @State private var loadingPicture = false
    @State private var nsfw = false
    @State private var ai = false
    @State private var saving = false
    @State private var error: String?
    @FocusState private var writing: Bool

    /// A picture on its own is enough; only a blank note with none is nothing.
    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && image == nil }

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
                            .padding(.horizontal, Compact.inset)
                            .padding(.bottom, 4)
                    }
                    .frame(maxHeight: screen.size.height * 0.6)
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
        // The keyboard is up as the box is: writing is what it is for.
        .onAppear { writing = true }
        .onChange(of: pick) { readPicture() }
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
        .padding(.horizontal, Compact.inset)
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

            // The picture: chosen from the photo library, shown under the
            // button once it is in, with the cross that takes it out again.
            HStack(spacing: 8) {
                PhotosPicker(selection: $pick, matching: .images) {
                    Text("+ Image")
                        .font(Compact.small)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.6)))
                }
                .disabled(saving || loadingPicture)
                if loadingPicture { RowSpinner() }
            }

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: Compact.corner))
                    .overlay(alignment: .topTrailing) {
                        Button { self.image = nil } label: {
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
        .padding(.horizontal, Compact.inset)
    }

    // MARK: - doing

    /// Reads what was chosen in the photo library into the box. Then the
    /// choice is let go of, so that the same picture can be chosen again
    /// after being taken out.
    private func readPicture() {
        guard let pick else { return }
        loadingPicture = true
        error = nil
        Task {
            if let data = try? await pick.loadTransferable(type: Data.self), let picture = UIImage(data: data) {
                image = picture
            } else {
                error = String(localized: "Couldn't load the picture.")
            }
            loadingPicture = false
            self.pick = nil
        }
    }

    private func save() {
        guard !empty, !saving else { return }
        writing = false
        saving = true
        error = nil
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let picture = image
        Task {
            do {
                var jpeg: Data?
                if let picture {
                    jpeg = await Task.detached(priority: .userInitiated) { StashDraft.jpeg(of: picture) }.value
                }
                try await model.note(words, image: jpeg, nsfw: nsfw, ai: ai)
                saving = false
                onClose()
            } catch {
                saving = false
                self.error = error.localizedDescription
            }
        }
    }
}
