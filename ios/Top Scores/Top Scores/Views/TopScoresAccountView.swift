import AuthenticationServices
import SwiftUI

struct TopScoresAccountView: View {
    @Environment(\.webAuthenticationSession) private var authenticate
    @EnvironmentObject private var preferences: PreferencesStore
    @ObservedObject private var sync = FantasyPreferenceSync.shared
    @State private var providers: [String] = []
    @State private var appleLogin: FantasyPreferenceSync.Login?
    @State private var working = false
    @State private var confirmDeletion = false
    @State private var sharing = false
    @State private var message = ""

    var body: some View {
        Form {
            Section("Top Scores account") {
                if let provider = sync.accountProvider {
                    Text("Signed in with " + provider.capitalized)
                    Toggle("Share pitch and Scout with signed-in browsers", isOn: Binding(
                        get: { sync.accountSharesSquad }, set: { allow in Task { await sync.shareAccountSquad(allow) } }))
                    Text("Browsers signed in to this account can see your upcoming picks, bank, selling prices, transfers and chips. Refresh FPL to publish the latest squad.").font(.footnote)
                    if !sync.status.isEmpty { Text(sync.status).font(.footnote) }
                    Button("Manage individual browser sharing") { sharing = true }
                    Button("Sign out") { Task { await sync.disconnect() } }
                    Button("Delete account", role: .destructive) { confirmDeletion = true }
                } else {
                    Text("Sync your competitions, FPL team, rivals and leagues across your devices, including your FPL pitch and Scout.")
                    Button("Sign in with Google") { Task { await signIn("google") } }
                        .disabled(!providers.contains("google"))
                    SignInWithAppleButton(.signIn) { request in
                        request.nonce = appleLogin?.nonce
                    } onCompletion: { result in
                        Task {
                            working = true
                            defer { working = false }
                            do {
                                guard let appleLogin, let credential = try result.get().credential as? ASAuthorizationAppleIDCredential,
                                      let token = credential.identityToken else { throw URLError(.userAuthenticationRequired) }
                                try await sync.finishAppleLogin(appleLogin, token: token)
                                await sync.syncCompetitions(preferences)
                                message = ""
                            } catch let error as ASAuthorizationError where error.code == .canceled { message = "" }
                            catch { message = error.localizedDescription }
                            if sync.accountProvider == nil { appleLogin = try? await sync.startLogin("apple") }
                        }
                    }.frame(height: 44).disabled(appleLogin?.nonce == nil)
                }
                if working { ProgressView() }
                if !message.isEmpty { Text(message) }
            }.disabled(working)
            if sync.competitionChoiceNeeded {
                Section("Which competition settings should sync?") {
                    Text("This device and your account have different settings. Your choice includes the favourite view, match order and notification competitions.")
                    Button("Use this device’s settings") { Task { await sync.syncCompetitions(preferences, useLocal: true) } }
                    Button("Use account settings") { Task { await sync.syncCompetitions(preferences, useLocal: false) } }
                }
            }
            if sync.conflict != nil {
                Section("FPL settings differ") {
                    Button("Keep this device’s settings") { Task { await sync.resolve(useLocal: true) } }
                    Button("Keep synced settings") { Task { await sync.resolve(useLocal: false) } }
                }
            }
        }
        .navigationTitle("Account")
        .sheet(isPresented: $sharing) { FantasyConnectionView() }
        .confirmationDialog("Permanently delete your synced account and disconnect all devices?", isPresented: $confirmDeletion) {
            Button("Verify and delete account", role: .destructive) {
                if let provider = sync.accountProvider { Task { await signIn(provider, deleting: true) } }
            }
        } message: { Text("Your settings will stay on this device.") }
        .task(id: sync.accountProvider) {
            do {
                providers = try await sync.accountStatus().providers
                if providers.contains("apple") && sync.accountProvider == nil { appleLogin = try await sync.startLogin("apple") }
                if sync.accountProvider != nil { await sync.loadDevices() }
                if providers.isEmpty { message = "Account sign-in is currently unavailable." }
            } catch { message = error.localizedDescription }
        }
    }

    private func signIn(_ provider: String, deleting: Bool = false) async {
        working = true
        defer { working = false }
        do {
            let login = try await sync.startLogin(provider, deleting: deleting)
            guard let authorizationURL = login.url else { throw URLError(.badServerResponse) }
            let url = try await authenticate.authenticate(using: authorizationURL, callbackURLScheme: "topscores", preferredBrowserSession: .shared)
            if deleting { try await sync.deleteAccount(login: login, callback: url); message = "Account deleted."; return }
            try await sync.finishLogin(provider, login: login, callback: url)
            await sync.syncCompetitions(preferences)
            message = ""
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            message = ""
        } catch { message = error.localizedDescription }
    }
}
