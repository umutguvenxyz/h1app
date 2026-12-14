import SwiftUI

struct LoginView: View {
    @Environment(AppState.self) private var app
    @State private var username = ""
    @State private var token = ""
    @State private var showToken = false
    @State private var loading = false
    @State private var error: String?
    @State private var safariURL: URL?
    @FocusState private var focus: Field?

    private enum Field { case username, token }

    private var canSubmit: Bool { !username.isEmpty && !token.isEmpty && !loading }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero
                form
                footer
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background {
            ZStack {
                Theme.background
                Circle()
                    .fill(Theme.violet.opacity(0.35))
                    .frame(width: 320)
                    .blur(radius: 90)
                    .offset(x: 120, y: -260)
                Circle()
                    .fill(Theme.indigo.opacity(0.35))
                    .frame(width: 280)
                    .blur(radius: 90)
                    .offset(x: -140, y: 260)
            }
            .ignoresSafeArea()
        }
        .sheet(item: $safariURL) { SafariView(url: $0).ignoresSafeArea() }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: Theme.purple.opacity(0.5), radius: 24, y: 8)
            Text(L("H1"))
                .font(.system(size: 40, weight: .bold, design: .rounded))
            Text(L("Bug bounty istatistiklerin, Hacktivity ve raporların tek yerde."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 12)
    }

    private var form: some View {
        VStack(spacing: 14) {
            field(icon: "person.fill") {
                TextField(L("HackerOne kullanıcı adı"), text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.username)
                    .focused($focus, equals: .username)
                    .submitLabel(.next)
                    .onSubmit { focus = .token }
            }
            field(icon: "key.fill") {
                Group {
                    if showToken {
                        TextField(L("API token"), text: $token)
                    } else {
                        SecureField(L("API token"), text: $token)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.password)
                .focused($focus, equals: .token)
                .submitLabel(.go)
                .onSubmit { if canSubmit { Task { await submit() } } }
                Button { showToken.toggle() } label: {
                    Image(systemName: showToken ? "eye.slash" : "eye").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showToken ? L("Token'ı gizle") : L("Token'ı göster"))
            }

            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .transition(.opacity)
            }

            Button {
                Task { await submit() }
            } label: {
                HStack {
                    if loading { ProgressView().tint(.white) } else { Text(L("Giriş yap")).bold() }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .foregroundStyle(.white)
                .background(Theme.gradient.opacity(canSubmit ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(!canSubmit)
            .sensoryFeedback(.error, trigger: error)

            Button {
                safariURL = URL(string: "https://hackerone.com/settings/api_token/edit")
            } label: {
                Label(L("API token oluştur"), systemImage: "arrow.up.right.square")
                    .font(.subheadline.weight(.medium))
            }
        }
        .animation(.snappy, value: error)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("Token yalnızca bu cihazın Keychain'inde saklanır ve sadece api.hackerone.com'a gönderilir."), systemImage: "lock.shield")
            Label(L("Token yalnızca bir kez gösterilir; yeni token oluşturmak eskisini iptal eder."), systemImage: "info.circle")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func field<Content: View>(icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.tint)
                .frame(width: 20)
            content()
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border.opacity(0.6), lineWidth: 0.5))
    }

    private func submit() async {
        loading = true
        error = nil
        focus = nil
        defer { loading = false }
        do {
            try await app.login(username: username, token: token)
        } catch is CancellationError {
            // İptal: hata gösterme.
        } catch {
            self.error = error.localizedDescription
        }
    }
}
