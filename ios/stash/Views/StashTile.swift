import SwiftUI

/// The grid the stash is shown in as cards, as rab's items are: three across
/// on a phone held upright — a stashed thing's name is longer than an item's.
enum StashGrid {
    /// How round a card's corners are.
    static let corner: CGFloat = 14
    /// Between two cards, across and down alike.
    static let gap: CGFloat = 8
    /// Three across, always: however wide the phone, not as many as will fit.
    static let columns = Array(repeating: GridItem(.flexible(), spacing: gap, alignment: .top), count: 3)

    /// A card's side — it is square — on a screen this wide: what is left
    /// after the margins and the two gaps, in three.
    static func side(in width: CGFloat) -> CGFloat {
        (width - 2 * Compact.margin - 2 * gap) / 3
    }
}

/// One stashed thing as a card: its picture filling a square, and its name
/// on it, as a label at its foot. One with no picture has the symbol of its
/// kind on grey — and a note its words, where it has nothing else to show.
struct StashTile: View {
    let item: StashItem
    let picture: URL?

    var body: some View {
        Color.white
            .aspectRatio(1, contentMode: .fit)
            .overlay { photo }
            // The name is a label on the picture, at its foot: white on a
            // dark band, as many lines as it needs up to three.
            .overlay(alignment: .bottom) {
                if showsLabel {
                    Text(verbatim: item.title)
                        .font(.system(size: 11))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.55))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: StashGrid.corner))
            // A faint shadow under the card, to lift it off the page a little.
            .background {
                RoundedRectangle(cornerRadius: StashGrid.corner)
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.16), radius: 4, y: 2)
            }
            .contentShape(RoundedRectangle(cornerRadius: StashGrid.corner))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: item.title))
    }

    /// A note with no picture shows its words on the card itself: a label
    /// under them would only say them again.
    private var isBareNote: Bool { item.kind == "note" && picture == nil && !item.note.isEmpty }
    private var showsLabel: Bool { !isBareNote && !item.title.isEmpty }

    @ViewBuilder private var photo: some View {
        if isBareNote {
            Text(verbatim: item.note)
                .font(.system(size: 12))
                .foregroundStyle(.black)
                .multilineTextAlignment(.leading)
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            AsyncImage(url: picture) { phase in
                if let image = phase.image {
                    Color.clear
                        .overlay { image.resizable().scaledToFill() }
                        .clipped()
                } else {
                    ZStack {
                        Color(white: 0.93)
                        if picture != nil, phase.error == nil {
                            RowSpinner()
                        } else {
                            Image(systemName: kindSymbol(item.kind))
                                .font(.system(size: 26))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}
