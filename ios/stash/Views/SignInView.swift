import SwiftUI

/// Signing in, in a box over the stash, in two goes like the website: the
/// name first, which says whether it is an account at all, then the password
/// — to open it or, for a name nobody has, to create it.
struct SignInView: View {
    @Environment(StashModel.self) private var model

    @State private var username = ""
    @State private var password = ""
    /// The name has been asked about.
    @State private var checked = false
    /// Nobody has the name; the password will create the account.
    @State private var creating = false
    /// The account has no password yet: the one typed becomes it.
    @State private var choosing = false
    @State private var busy = false
    @State private var error: String?
    /// What is wrong with the server's address: said under its field.
    @State private var serverError: String?
    /// The server's address is asked for only by somebody who wants to change it.
    @State private var showingServer = false
    @FocusState private var focus: Field?

    private enum Field { case username, password }

    /// How tall the box is as it first stands: the name, the button and
    /// "Advanced", with the gaps between and the margin round them. What it
    /// is put in the middle of the window by (see RootView).
    static let closedHeight: CGFloat = Compact.row * 2 + 16 + 8 * 2 + Compact.margin * 2

    /// The space between the fields, the button and what is under it.
    private static let gap: CGFloat = 8

    /// The shortest password the server takes (PASSWORD_MIN).
    private static let passwordMin = 4

    private var buttonTitle: LocalizedStringKey {
        if !checked { return "Continue" }
        return creating ? "Create account" : "Sign in"
    }

    private var ready: Bool {
        guard !busy, !username.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        guard checked else { return true }
        return password.count >= Self.passwordMin
    }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: Self.gap) {
            // The fields, in one white box, a line between the two.
            VStack(spacing: 0) {
                TextField("Username", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.username)
                    .focused($focus, equals: .username)
                    .submitLabel(.next)
                    .onSubmit(go)
                    .onChange(of: username) {
                        checked = false
                        creating = false
                        choosing = false
                        error = nil
                    }
                    .compactRow()
                if checked {
                    Divider().padding(.leading, Compact.inset)
                    SecureField(creating || choosing ? "Choose a password" : "Password", text: $password)
                        .textContentType(creating || choosing ? .newPassword : .password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(go)
                        .compactRow()
                }
            }
            .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))

            // What the fields are being asked for, said under them.
            Group {
                if creating {
                    Text("No account is called \(StashAPI.normalize(username)). Choose a password of 4 characters or more to create it.")
                } else if choosing {
                    Text("\(StashAPI.normalize(username)) has no password yet. Choose one of 4 characters or more.")
                } else if checked {
                    Text("Welcome back, \(StashAPI.normalize(username)).")
                }
            }
            .font(Compact.small)
            .foregroundStyle(.secondary)
            .padding(.horizontal, Compact.inset)

            BlackButton(title: buttonTitle, ready: ready, busy: busy, action: go)

            if let error {
                Text(error)
                    .foregroundStyle(.red)
                    .padding(.horizontal, Compact.inset)
            }

            // "Advanced" is always there; pressing it opens what is under
            // it — the server's address — and pressing it again closes it.
            VStack(alignment: .leading, spacing: 6) {
                Button("Advanced") { showingServer.toggle() }
                    .buttonStyle(StillButtonStyle())
                if showingServer { Text("Server") }
            }
            .font(Compact.small)
            .foregroundStyle(.secondary)
            .padding(.horizontal, Compact.inset)
            if showingServer {
                HStack(spacing: 0) {
                    TextField(StashModel.defaultServer, text: $model.server)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: model.server) {
                            checked = false
                            creating = false
                            choosing = false
                            serverError = nil
                        }
                        .compactRow()
                    // Back to stash's own address: at the field's right end,
                    // in its box. Faint while the address is already that one.
                    Button {
                        model.server = StashModel.defaultServer
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: Compact.row, height: Compact.row)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .disabled(model.server == StashModel.defaultServer)
                    .accessibilityLabel("Reset")
                }
                .background(Color.white, in: RoundedRectangle(cornerRadius: Compact.corner))
                // Close under its own label: nearer than two boxes stand.
                .padding(.top, 4 - Self.gap)
                if let serverError {
                    Text(serverError)
                        .font(Compact.small)
                        .foregroundStyle(.red)
                        .padding(.horizontal, Compact.inset)
                        .padding(.top, 4 - Self.gap)
                }
            }
        }
        .font(Compact.font)
        .compactBox()
        .transaction { $0.animation = nil }
        .onAppear { focus = .username }
    }

    private func go() {
        guard ready else { return }
        busy = true
        error = nil
        serverError = nil
        Task {
            defer { busy = false }
            do {
                if !checked {
                    let answer = try await model.check(username: username)
                    creating = !answer.exists
                    choosing = answer.exists && !answer.hasPassword
                    checked = true
                    focus = .password
                } else {
                    try await model.signIn(username: username, password: password, creating: creating)
                    password = ""
                }
            } catch {
                fail(error)
            }
        }
    }

    /// Says what went wrong: an address that is not one under the server's
    /// field, which is opened for it; anything else under the button.
    private func fail(_ error: Error) {
        if let fault = error as? APIError, fault.code == "BAD_SERVER" {
            serverError = fault.message
            showingServer = true
        } else if (error as? URLError) != nil {
            serverError = error.localizedDescription
            showingServer = true
        } else {
            self.error = error.localizedDescription
        }
    }
}
