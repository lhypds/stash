import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// "stash" in another app's share sheet: what was shared there, read into
/// the card it is stashed with, in the account the app is signed into.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        KeyboardBar.install()
        let root = ShareRoot(
            load: { [weak self] in await self?.shared() },
            close: { [weak self] stashed in self?.finish(stashed) }
        )
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = UIColor(Stash.background)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    private func finish(_ stashed: Bool) {
        if stashed {
            extensionContext?.completeRequest(returningItems: nil)
        } else {
            extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
        }
    }

    /// What the other app shared: a link where there is one among what it
    /// handed over — Safari hands over the page and its title, a post its
    /// words and its address — then words, then a picture.
    private func shared() async -> Shared? {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL,
               ["http", "https"].contains(url.scheme?.lowercased()) {
                return .link(url)
            }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String,
               let shared = Shared.from(text: text) {
                return shared
            }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            // Handed over as a file, as its bytes, or as a picture: whichever
            // the other app chose.
            let item = try? await provider.loadItem(forTypeIdentifier: UTType.image.identifier)
            let image: UIImage? = switch item {
            case let url as URL: (try? Data(contentsOf: url)).flatMap(UIImage.init(data:))
            case let data as Data: UIImage(data: data)
            case let image as UIImage: image
            default: nil
            }
            if let image { return .image(image) }
        }
        return nil
    }
}

/// The share sheet's page: stash's header with the way out, and under it the
/// card — or why there is none.
private struct ShareRoot: View {
    let load: () async -> Shared?
    let close: (Bool) -> Void

    @State private var loaded = false
    @State private var draft: StashDraft?
    @State private var signedIn = true

    var body: some View {
        VStack(spacing: 0) {
            StashHeader {
                Button {
                    close(false)
                } label: {
                    BarIcon(name: "xmark", scale: 0.8)
                }
                .buttonStyle(StillButtonStyle())
                .accessibilityLabel("Cancel")
            }
            .padding(.top, 6)

            ScrollView {
                Group {
                    if let draft {
                        StashCard(draft: draft, close: close)
                    } else if !loaded {
                        HStack { RowSpinner(); Spacer() }.compactRow()
                    } else if !signedIn {
                        message("Sign in first: open the stash app, sign in, and share again.")
                    } else {
                        message("There is nothing here stash can keep — share a link, some words or a picture.")
                    }
                }
                .padding(.horizontal, Compact.margin)
                .padding(.top, Compact.gap)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Stash.background.ignoresSafeArea())
        .foregroundStyle(.black)
        .stashLook()
        .keyboardBar()
        .task {
            let shared = await load()
            if let api = StashAPI(session: Keychain.load()) {
                if let shared { draft = StashDraft(shared: shared, api: api) }
            } else {
                signedIn = false
            }
            loaded = true
        }
    }

    private func message(_ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            Text(text)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Compact.inset)
            BlackButton(title: "Close") { close(false) }
        }
    }
}
