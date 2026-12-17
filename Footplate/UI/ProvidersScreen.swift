import SwiftUI

struct ProvidersScreen: View {
    @Bindable var model: ProvidersModel
    var onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if model.state.reading {
                        ProgressView()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let error = model.state.error {
                        Text(error)
                            .themeType(.body)
                            .foregroundStyle(ThemeColor.textError.color)
                    }
                    if let rows = model.state.rows {
                        ForEach(rows) { row in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.label)
                                    .themeType(.label)
                                    .foregroundStyle(ThemeColor.textPrimary.color)
                                if let word = row.word {
                                    Text(providerWord(word))
                                        .themeType(.meta)
                                        .foregroundStyle(ThemeColor.textSecondary.color)
                                }
                                if let action = row.action {
                                    Button(actionText(action)) {
                                        model.signIn(row)
                                    }
                                    .buttonStyle(FootplateButtonStyle(primary: false))
                                    .disabled(row.busy)
                                }
                                if let refusal = row.refusal {
                                    Text(refusal)
                                        .themeType(.body)
                                        .foregroundStyle(ThemeColor.textError.color)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                        }
                    } else if !model.state.reading, model.state.error == nil {
                        Text("Providers are not offered by this yard")
                            .themeType(.body)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .refreshable {
                await model.refresh()
            }
            .background(ThemeColor.surfaceApp.color)
            .navigationTitle("Providers")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", action: onClose)
                }
            }
        }
        .onAppear { model.open() }
        .onDisappear { model.leave() }
    }

    private func providerWord(_ word: ProviderWord) -> String {
        switch word {
        case .signedIn: "Signed in"
        case .lost: "Sign-in lost"
        case .notSignedIn: "Not signed in"
        case .notInstalled: "Not installed"
        }
    }

    private func actionText(_ action: ProviderAction) -> String {
        switch action {
        case .signIn: "Sign in"
        case .signInAgain: "Sign in again…"
        case .inDecide: "In Decide →"
        }
    }
}
