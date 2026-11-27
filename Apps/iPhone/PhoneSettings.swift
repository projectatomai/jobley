import SwiftUI
import JobleyKit
import JobleyUI

struct PhoneSettings: View {
    @ObservedObject var curator: CuratorModel
    @State private var token = ""

    var body: some View {
        Form {
            Section {
                if let me = curator.me {
                    LabeledContent("Signed in as", value: me.isCurator ? "Curator" : "Moderator · \(me.name)")
                    Button("Sign out", role: .destructive) { curator.signOut() }
                } else {
                    SecureField("Paste your token", text: $token)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button(curator.signingIn ? "Checking…" : "Sign in") { Task { if await curator.signIn(token: token) { token = "" } } }
                        .disabled(token.isEmpty || curator.signingIn)
                    if let error = curator.error { Text(error).font(.caption).foregroundStyle(Theme.danger) }
                }
            } header: {
                Text("Curators and moderators")
            } footer: {
                Text("Your token adds the Review tab. It's kept in this iPhone's Keychain. Moderators get one when their application is approved.")
            }
            Section {
                SupportRows()
            } header: {
                Text("Support Jobley")
            } footer: {
                SupportFooter()
            }
            Section("About") {
                LabeledContent("Version", value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                Link("Source code (public domain, Unlicense)", destination: Engagement.Links.source)
                Link("Privacy", destination: URL(string: "https://jobley.ai/privacy/")!)
                Link("What counts as a good job", destination: URL(string: "https://jobley.ai/help/#rules")!)
            }
            Section {
                AtomProductPill().frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle("Settings")
    }
}
