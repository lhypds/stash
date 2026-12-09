import SwiftUI

/// stash's colours.
enum Stash {
    /// The screens' ground: a warm off-white, the same as rab's. Cards and
    /// pictures stay white on it.
    static let background = Color(red: 0.96, green: 0.96, blue: 0.94)
}

/// The app's compact measure: the type, the height of a row or a button, and
/// the margins — the same on the sign-in box, the list and the share sheet,
/// so that as much as can be is on the screen.
enum Compact {
    /// The app's one size of type.
    static let font = Font.subheadline
    /// What is said under or beside that, more quietly: a hint, a reason.
    static let small = Font.footnote
    /// A field, a button, a row of a page: all this tall.
    static let row: CGFloat = 32
    /// From the edge of the screen to a box.
    static let margin: CGFloat = 12
    /// From the edge of a box to what is written in it.
    static let inset: CGFloat = 12
    static let corner: CGFloat = 10
    /// Between two boxes.
    static let gap: CGFloat = 8
}

extension View {
    /// stash's look on a whole screen: black type on white, in the system's
    /// own face at the one size, and nothing that scrolls showing a bar for it.
    func stashLook() -> some View {
        font(Compact.font)
            .tint(.black)
            .preferredColorScheme(.light)
            .scrollIndicators(.hidden, axes: .vertical)
    }

    /// A field or a button's label as one compact row: as tall as every
    /// other, and as far in from its box's edge.
    func compactRow() -> some View {
        padding(.horizontal, Compact.inset)
            .frame(maxWidth: .infinity, minHeight: Compact.row, alignment: .leading)
            .contentShape(Rectangle())
    }

    /// A list on stash's ground instead of the system's grey or white.
    func stashBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Stash.background.ignoresSafeArea())
    }

    /// A box made as the sign-in box is: on the app's ground, rounded, with
    /// one shadow round it and not one under each thing in it.
    func compactBox(width: CGFloat = 260) -> some View {
        padding(Compact.margin)
            .frame(width: width)
            .background(Stash.background, in: RoundedRectangle(cornerRadius: Compact.corner + 4))
            .compositingGroup()
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
    }

    /// A word said for a moment (as rab's web toast, but rounded): white on near-black at
    /// the foot of the screen, gone again by itself; presses go through it.
    /// Set the binding to say something; it is cleared when the toast goes.
    func toast(_ message: Binding<String?>, seconds: Double = 1.5) -> some View {
        modifier(ToastModifier(message: message, seconds: seconds))
    }

    /// Asks before something is done, in a small box in the middle of the
    /// screen: `confirm` names what is done — in red where it cannot be taken
    /// back (`destructive`).
    /// `other`, where given, is a second thing the box can do, in black
    /// above the first.
    func compactDialog(isPresented: Binding<Bool>, title: Text, message: Text? = nil, other: (title: LocalizedStringKey, action: () -> Void)? = nil, confirm: LocalizedStringKey, destructive: Bool = true, action: @escaping () -> Void) -> some View {
        modifier(CompactDialog(isPresented: isPresented, title: title, message: message, other: other, confirm: confirm, destructive: destructive, action: action))
    }
}

/// The wheel at the end of a row or a button while what it does is being
/// done: the small one, in a box lower than a line of the row's type, so
/// that the row is as tall with it as without.
struct RowSpinner: View {
    var body: some View {
        ProgressView()
            .controlSize(.small)
            .frame(width: 16, height: 12)
    }
}

extension View {
    /// The wheel pulled down for at the top of a `refreshable` scroll view, at
    /// the app's size rather than the system's: put on what the scroll view
    /// holds, this finds the control the system puts in and scales it down to
    /// `scale` of what it was. It turns, and what pulls it down, as before.
    func smallRefreshControl(scale: CGFloat = 0.6) -> some View {
        background(RefreshControlScaler(scale: scale))
    }
}

private struct RefreshControlScaler: UIViewRepresentable {
    let scale: CGFloat

    func makeUIView(context: Context) -> Scaler { Scaler() }

    func updateUIView(_ view: Scaler, context: Context) {
        view.scale = scale
        view.apply()
    }

    /// An empty view in the scroll view's content, for the scroll view it
    /// is in. The control is put in by the system around when the content
    /// is, not before: when it is not there yet, this looks again a few
    /// times, a turn of the run loop apart.
    final class Scaler: UIView {
        var scale: CGFloat = 1

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { apply(tries: 10) }
        }

        func apply(tries: Int = 1) {
            var view = superview
            while let v = view, !(v is UIScrollView) { view = v.superview }
            guard let control = (view as? UIScrollView)?.refreshControl else {
                if tries > 1 {
                    DispatchQueue.main.async { [weak self] in self?.apply(tries: tries - 1) }
                }
                return
            }
            control.transform = CGAffineTransform(scaleX: scale, y: scale)
        }
    }
}

/// A button that looks the same pressed as not: nothing fades or moves under
/// the finger.
struct StillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
    }
}

/// One of the bar's icons: whatever the symbol, drawn inside the same square,
/// so that all of them are one size.
struct BarIcon: View {
    static let side: CGFloat = 18
    let name: String
    /// How much of the square it fills: a symbol that is all outline to its
    /// edges — the person — looks larger than the others at the same size.
    var scale: CGFloat = 1

    var body: some View {
        Image(systemName: name)
            .resizable()
            .scaledToFit()
            .fontWeight(.regular)
            .frame(width: Self.side * scale, height: Self.side * scale)
            .frame(width: Self.side, height: Self.side)
    }
}

/// The black button every box ends in: white on black once it can be
/// pressed, grey until then, with the wheel at its end while it works.
struct BlackButton: View {
    let title: LocalizedStringKey
    var ready = true
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if busy { RowSpinner().tint(.white) }
            }
            .foregroundStyle(.white)
            .compactRow()
            .background(ready ? Color.black : Color(white: 0.78), in: RoundedRectangle(cornerRadius: Compact.corner))
        }
        .buttonStyle(.plain)
        // Not `disabled`, which would fade the grey and its word further:
        // it only takes no presses.
        .allowsHitTesting(ready && !busy)
    }
}

/// A choice among a few, in the app's look rather than the system's menu: a
/// white row saying what the choice is about and what is chosen, with a
/// chevron at its end. Pressed, the choices drop down under it in a white
/// box over whatever is below, the chosen one black on its row. A press on
/// one, on the row again or anywhere else puts them away. `tag`, where it
/// gives a word for a choice, is said quietly at the end of its row
/// ("default"). Nothing animates: there at once and gone at once, as the
/// app's boxes are.
struct CompactDropdown<Value: Hashable>: View {
    let label: LocalizedStringKey
    let options: [Value]
    @Binding var selection: Value
    let name: (Value) -> String
    var tag: (Value) -> LocalizedStringKey? = { _ in nil }

    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 6) {
                Text(label).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Text(verbatim: name(selection))
                Image(systemName: "chevron.down")
                    .font(Compact.small.weight(.medium))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(open ? 180 : 0))
            }
            .compactRow()
            .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
        }
        .buttonStyle(StillButtonStyle())
        .accessibilityValue(Text(verbatim: name(selection)))
        .accessibilityAddTraits(.isButton)
        // Down from the row's foot, as wide as the row, over whatever is
        // under it — so the row (and whatever holds it) has to sit above its
        // later siblings: see zIndex below, and where the card is shown.
        .overlay(alignment: .top) {
            if open { menu.offset(y: Compact.row + 4) }
        }
        // While the menu is down, a press anywhere else only puts it away:
        // a sheet behind the row, far past the screen's edges, takes it.
        .background {
            if open {
                Color.black.opacity(0.001)
                    .frame(width: 4000, height: 4000)
                    .onTapGesture { open = false }
            }
        }
        .zIndex(open ? 1 : 0)
        .transaction { $0.animation = nil }
    }

    private var menu: some View {
        VStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let chosen = option == selection
                Button {
                    selection = option
                    open = false
                } label: {
                    HStack(spacing: 8) {
                        Text(verbatim: name(option))
                        Spacer(minLength: 8)
                        if let tag = tag(option) {
                            Text(tag)
                                .font(Compact.small)
                                .foregroundStyle(chosen ? Color.white.opacity(0.7) : Color.secondary)
                        }
                    }
                    .foregroundStyle(chosen ? Color.white : Color.black)
                    .compactRow()
                    .background(chosen ? Color.black : Color.clear)
                }
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .buttonStyle(StillButtonStyle())
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: Compact.corner))
        .compositingGroup()
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
    }
}

/// The top of a screen that has no navigation bar: "stash" at the left, in
/// Gill Sans Bold, and whatever the screen can do at the right.
struct StashHeader<Actions: View>: View {
    @ViewBuilder var actions: Actions

    @ScaledMetric private var titleSize = 24

    var body: some View {
        HStack(spacing: 18) {
            Text(verbatim: "stash")
                .font(.custom("GillSans-Bold", fixedSize: titleSize))
                .fixedSize()
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            actions
                .font(.system(size: 18))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Stash.background)
    }
}

private struct ToastModifier: ViewModifier {
    @Binding var message: String?
    let seconds: Double

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let message {
                    Text(verbatim: message)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Color(white: 0.118).opacity(0.88), in: RoundedRectangle(cornerRadius: Compact.corner))
                        .padding(.bottom, 24)
                        .allowsHitTesting(false)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            // Each new word starts the clock again; the same word said again
            // while it is up simply stays up until its time is out.
            .task(id: message) {
                guard message != nil else { return }
                try? await Task.sleep(for: .seconds(seconds))
                if !Task.isCancelled { message = nil }
            }
    }
}

/// A question asked in the middle of the screen, at the app's compact measure
/// rather than the system's, in a box like the sign-in one: what is asked, a
/// line under it where there is more to say, the button that does it, and
/// the way out under that.
private struct CompactDialog: ViewModifier {
    @Binding var isPresented: Bool
    let title: Text
    let message: Text?
    let other: (title: LocalizedStringKey, action: () -> Void)?
    let confirm: LocalizedStringKey
    /// Whether what is confirmed cannot be taken back: it is then in red.
    let destructive: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        content.overlay {
            if isPresented {
                ZStack {
                    Color.black.opacity(0.25)
                        .ignoresSafeArea()
                        .onTapGesture { isPresented = false }
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            title
                                .fontWeight(.semibold)
                            if let message {
                                message
                                    .font(Compact.small)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, Compact.inset)
                        .padding(.top, 4)
                        if let other {
                            Button {
                                other.action()
                                isPresented = false
                            } label: {
                                Text(other.title)
                                    .foregroundStyle(.white)
                                    .compactRow()
                                    .background(Color.black, in: RoundedRectangle(cornerRadius: Compact.corner))
                            }
                        }
                        Button {
                            // The action first: putting the box away can clear
                            // what it acts on — the delete box is shown while
                            // an item is chosen, and closing it unchooses it.
                            action()
                            isPresented = false
                        } label: {
                            Text(confirm)
                                .foregroundStyle(.white)
                                .compactRow()
                                .background(destructive ? Color.red : Color.black, in: RoundedRectangle(cornerRadius: Compact.corner))
                        }
                        Button {
                            isPresented = false
                        } label: {
                            Text("Cancel")
                                .font(Compact.small)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, Compact.inset)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                    }
                    .buttonStyle(StillButtonStyle())
                    .font(Compact.font)
                    .compactBox()
                    .accessibilityAddTraits(.isModal)
                }
            }
        }
        // There at once and gone at once: nothing fades.
        .transaction { $0.animation = nil }
    }
}

/// The arrow that asks for what is on screen again: a ring open at the upper
/// right, with an arrowhead where it ends at the top — the look of the
/// system's arrow, drawn so that it can go round without swinging about.
struct RefreshIcon: View {
    static let side: CGFloat = 14

    var body: some View {
        RefreshArrow()
            .frame(width: Self.side, height: Self.side)
    }
}

private struct RefreshArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = side * 0.37
        let head = side * 0.2
        let to = Angle.degrees(270)

        var line = Path()
        line.addArc(center: center, radius: radius, startAngle: .degrees(0), endAngle: to, clockwise: false)

        let angle = CGFloat(to.radians)
        let out = CGPoint(x: cos(angle), y: sin(angle))
        let along = CGPoint(x: -sin(angle), y: cos(angle))
        let tip = CGPoint(
            x: center.x + out.x * radius + along.x * head * 0.5,
            y: center.y + out.y * radius + along.y * head * 0.5
        )
        line.addLine(to: tip)
        for way in [CGFloat(1), -1] {
            line.move(to: tip)
            line.addLine(to: CGPoint(
                x: tip.x - along.x * head + out.x * head * way,
                y: tip.y - along.y * head + out.y * head * way
            ))
        }
        return line.strokedPath(StrokeStyle(lineWidth: side * 0.115, lineCap: .round, lineJoin: .round))
    }
}

/// The arrow going round, while `spinning`; still, and upright, otherwise.
struct SpinningRefreshIcon: View {
    let spinning: Bool

    var body: some View {
        TimelineView(.animation(paused: !spinning)) { timeline in
            let part = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.8) / 0.8
            RefreshIcon()
                .rotationEffect(.degrees(spinning ? part * 360 : 0))
        }
    }
}

/// Asks for what is on screen again, and says so for half a second at
/// least: an answer that comes at once would otherwise show nothing.
private func askAgain(_ action: () async -> Void) async {
    async let shortest: Void? = try? Task.sleep(for: .milliseconds(500))
    await action()
    _ = await shortest
}

/// The arrow as a button: pressed, what is on screen is asked for again, and
/// the arrow goes round until the answer has come.
struct RefreshButton: View {
    var scale: CGFloat = 1
    let action: () async -> Void

    @State private var refreshing = false

    var body: some View {
        Button {
            guard !refreshing else { return }
            refreshing = true
            Task {
                await askAgain(action)
                refreshing = false
            }
        } label: {
            SpinningRefreshIcon(spinning: refreshing)
                .scaleEffect(scale)
        }
        .accessibilityLabel("Refresh")
    }
}

/// A scroll view that asks for what it shows again when pulled down — after
/// a short pull, `distance` points for how wide it is (the stash pulls two
/// thirds of a card), not the long one the system's control wants. While
/// the pull is on, the arrow is in the gap, turning and darkening with it;
/// let go past the distance, it goes round at the top of what is shown, as
/// the bar's does, until the answer has come. On iOS 17, which cannot say
/// when a pull is let go, the system's control, made small, does it.
struct PullToRefresh<Content: View>: View {
    let distance: (_ width: CGFloat) -> CGFloat
    let action: () async -> Void
    @ViewBuilder let content: Content

    /// How far down the content is pulled past its top, while it is.
    @State private var pull: CGFloat = 0
    /// How far it has to be, for this width.
    @State private var threshold: CGFloat = 80
    @State private var refreshing = false

    private struct Pulled: Equatable {
        var pull: CGFloat
        var width: CGFloat
    }

    var body: some View {
        if #available(iOS 18, *) {
            ScrollView {
                VStack(spacing: 0) {
                    if refreshing {
                        SpinningRefreshIcon(spinning: true)
                            .frame(maxWidth: .infinity)
                            .frame(height: RefreshIcon.side + Compact.gap * 2)
                    }
                    content
                }
            }
            .onScrollGeometryChange(for: Pulled.self) { geometry in
                Pulled(pull: max(-(geometry.contentOffset.y + geometry.contentInsets.top), 0),
                       width: geometry.containerSize.width)
            } action: { _, new in
                pull = new.pull
                threshold = distance(new.width)
            }
            // The finger has let go: the pull it let go at is the one that
            // counts, not how far it went.
            .onScrollPhaseChange { old, new in
                guard old == .interacting || old == .tracking,
                      new != .interacting, new != .tracking,
                      !refreshing, pull >= threshold else { return }
                refreshing = true
                Task {
                    await askAgain(action)
                    withAnimation(.easeOut(duration: 0.2)) { refreshing = false }
                }
            }
            .overlay(alignment: .top) {
                if pull > 0, !refreshing {
                    let part = min(pull / threshold, 1)
                    RefreshIcon()
                        .rotationEffect(.degrees(part * 360))
                        .opacity(part)
                        .offset(y: (pull - RefreshIcon.side) / 2)
                        .allowsHitTesting(false)
                }
            }
        } else {
            ScrollView {
                content.smallRefreshControl()
            }
            .refreshable { await action() }
        }
    }
}
