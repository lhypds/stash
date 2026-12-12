import SwiftUI
import UIKit

@main
struct StashApp: App {
    @State private var model = StashModel()

    init() {
        // No bar down the side of anything that scrolls up and down — the
        // fields of several lines too, which are the system's own text views.
        UIScrollView.appearance().showsVerticalScrollIndicator = false
        // Every keyboard can be put away again.
        KeyboardBar.install()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .stashLook()
                .keyboardBar()
        }
    }
}

struct RootView: View {
    @Environment(StashModel.self) private var model

    var body: some View {
        // The stash is the app; where nobody is signed in, the way in stands
        // over it, in the middle, until somebody is.
        StashView()
            .overlay {
                if !model.isSignedIn {
                    // In the middle as it first stands — a name and a button —
                    // and held by its top from then on: what opens in it
                    // opens downwards, and nothing above that moves.
                    GeometryReader { window in
                        ZStack(alignment: .top) {
                            Color.black.opacity(0.25).ignoresSafeArea()
                            SignInView()
                                .padding(.top, max(Compact.margin, (window.size.height - SignInView.closedHeight) / 2))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                    .transaction { $0.animation = nil }
                }
            }
    }
}
