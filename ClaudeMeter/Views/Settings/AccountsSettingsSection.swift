import SwiftUI

/// Settings section listing Claude accounts and the menu bar choice.
struct AccountsSettingsSection: View {
    @Bindable var appModel: AppModel
    @State private var isAddingAccount: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Claude Accounts")
                        .font(.subheadline)
                    Text("Add up to \(ClaudeAccount.maxCount) accounts. Import from browser or paste a Claude session.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }

            ForEach(appModel.settings.accounts) { account in
                AccountRowView(appModel: appModel, account: account)
            }

            if isAddingAccount || appModel.settings.accounts.isEmpty {
                AddAccountView(appModel: appModel, canCancel: !appModel.settings.accounts.isEmpty) {
                    isAddingAccount = false
                }
            } else if appModel.canAddAccount {
                Button {
                    isAddingAccount = true
                } label: {
                    Label("Add Account", systemImage: "plus")
                }
                .controlSize(.small)
            }

            if appModel.settings.accounts.count > 1 {
                Divider()
                menuBarPicker
            }
        }
        .padding()
        .background(.quaternary.opacity(0.3))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var menuBarPicker: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Menu Bar Shows")
                    .font(.subheadline)
                Text("One account, or all accounts side by side")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("", selection: $appModel.settings.menuBarSelection) {
                ForEach(appModel.settings.accounts) { account in
                    Text(account.name).tag(MenuBarSelection.account(account.id))
                }
                Divider()
                Text("All accounts").tag(MenuBarSelection.all)
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(width: 160)
        }
    }
}

// MARK: - Account Row

private struct AccountRowView: View {
    @Bindable var appModel: AppModel
    let account: ClaudeAccount

    @State private var name: String = ""
    @State private var shortLabel: String = ""
    @State private var isEditingKey: Bool = false
    @State private var isConfirmingRemoval: Bool = false
    @State private var removalError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("Label", text: $shortLabel)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 40)
                    .multilineTextAlignment(.center)
                    .help("Shown next to the icon in the menu bar (1–2 characters)")
                    .onSubmit(commitRename)

                TextField("Account name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(commitRename)

                statusLabel

                Button {
                    isEditingKey.toggle()
                } label: {
                    Image(systemName: "key")
                }
                .buttonStyle(.borderless)
                .help("Update session key")

                Button {
                    isConfirmingRemoval = true
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Remove account")
            }

            if let organizationName = account.organizationName {
                Text(organizationName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if isEditingKey {
                SessionKeyEditor(
                    saveTitle: "Update",
                    loadInitialKey: { await appModel.loadSessionKey(accountId: account.id) ?? "" },
                    save: { key in
                        try await appModel.updateSessionKey(accountId: account.id, sessionKey: key)
                    },
                    loadCandidates: { try await appModel.importableSessionKeys() },
                    onSaved: { isEditingKey = false }
                )
            }

            if let removalError {
                Text(removalError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(10)
        .background(.background.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .onAppear {
            name = account.name
            shortLabel = account.shortLabel
        }
        .onChange(of: account) { _, newValue in
            name = newValue.name
            shortLabel = newValue.shortLabel
        }
        .onChange(of: name) { _, _ in commitRename() }
        .onChange(of: shortLabel) { _, newValue in
            let sanitized = ClaudeAccount.sanitizedShortLabel(newValue)
            if sanitized != newValue {
                shortLabel = sanitized
            } else {
                commitRename()
            }
        }
        .confirmationDialog(
            "Remove \"\(account.name)\"?",
            isPresented: $isConfirmingRemoval
        ) {
            Button("Remove", role: .destructive) {
                Task { @MainActor in
                    do {
                        try await appModel.removeAccount(account.id)
                    } catch {
                        removalError = "Failed to remove: \(error.localizedDescription)"
                    }
                }
            }
        } message: {
            Text("Its session key is deleted from the Keychain.")
        }
    }

    @ViewBuilder
    private var statusLabel: some View {
        let state = appModel.state(for: account.id)
        if state.isRefreshing {
            ProgressView()
                .controlSize(.small)
        } else if let error = state.errorMessage {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .help(error)
        } else if let usage = state.usageData {
            Text("\(Int(usage.sessionUsage.percentage))%")
                .font(.caption.monospacedDigit())
                .foregroundStyle(usage.primaryStatus.color)
        }
    }

    private func commitRename() {
        guard name != account.name || shortLabel != account.shortLabel else { return }
        appModel.renameAccount(account.id, name: name, shortLabel: shortLabel)
    }
}

// MARK: - Add Account

private struct AddAccountView: View {
    @Bindable var appModel: AppModel
    let canCancel: Bool
    let onDone: () -> Void

    @State private var name: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Account name (optional)", text: $name)
                    .textFieldStyle(.roundedBorder)

                if canCancel {
                    Button("Cancel", action: onDone)
                        .controlSize(.small)
                }
            }

            SessionKeyEditor(
                saveTitle: "Add",
                loadInitialKey: { "" },
                save: { key in
                    try await appModel.addAccount(sessionKey: key, name: name) != nil
                },
                loadCandidates: { try await appModel.importableSessionKeys() },
                onSaved: {
                    name = ""
                    onDone()
                }
            )
        }
        .padding(10)
        .background(.background.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Session Key Editor

/// Session key field with Save and Import from Browser.
/// When the browsers hold several Claude sessions, the user picks one.
struct SessionKeyEditor: View {
    let saveTitle: String
    let loadInitialKey: () async -> String
    /// Returns `false` when Claude rejects the key.
    let save: (String) async throws -> Bool
    let loadCandidates: () async throws -> [ImportedSessionKey]
    let onSaved: () -> Void

    @State private var sessionKey: String = ""
    @State private var isSessionKeyShown: Bool = false
    @State private var isBusy: Bool = false
    @State private var message: String?
    @State private var isSuccess: Bool = false
    @State private var offersFullDiskAccessSettings: Bool = false
    @State private var candidates: [ImportedSessionKey] = []
    @State private var isChoosingCandidate: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if isSessionKeyShown {
                    TextField("sk-ant-...", text: $sessionKey)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                } else {
                    SecureField("sk-ant-...", text: $sessionKey)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                }

                Button(action: { isSessionKeyShown.toggle() }) {
                    Image(systemName: isSessionKeyShown ? "eye.slash" : "eye")
                }
                .buttonStyle(.borderless)
                .help(isSessionKeyShown ? "Hide session key" : "Show session key")
            }

            HStack {
                Button(saveTitle) {
                    Task { await saveKey(sessionKey, source: nil) }
                }
                .controlSize(.small)
                .disabled(sessionKey.isEmpty || isBusy)

                Button("Import from Browser") {
                    Task { await importFromBrowser() }
                }
                .controlSize(.small)
                .disabled(isBusy)

                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                }

                if let message, isSuccess {
                    Label(message, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .lineLimit(1)
                }

                Spacer()
            }

            if let message, !isSuccess {
                VStack(alignment: .leading, spacing: 6) {
                    Label(message, systemImage: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)

                    if offersFullDiskAccessSettings {
                        Button("Open Full Disk Access") {
                            SystemSettingsOpener.openFullDiskAccess()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .task {
            sessionKey = await loadInitialKey()
        }
        .confirmationDialog(
            "Choose a Claude session",
            isPresented: $isChoosingCandidate
        ) {
            ForEach(candidates, id: \.value) { candidate in
                Button(candidate.sourceDescription) {
                    Task { await saveKey(candidate.value, source: candidate.sourceDescription) }
                }
            }
        } message: {
            Text("Several signed-in Claude sessions were found in your browsers.")
        }
    }

    @MainActor
    private func importFromBrowser() async {
        isBusy = true
        resetMessage()
        defer { isBusy = false }

        do {
            let found = try await loadCandidates()
            if found.count == 1, let candidate = found.first {
                isBusy = false
                await saveKey(candidate.value, source: candidate.sourceDescription)
            } else if found.isEmpty {
                showError(SessionKeyImportError.noSessionKeyFound.localizedDescription)
            } else {
                candidates = found
                isChoosingCandidate = true
            }
        } catch let error as SessionKeyImportError {
            showError(error.localizedDescription)
            offersFullDiskAccessSettings = error.offersFullDiskAccessSettings
        } catch {
            showError(error.localizedDescription)
        }
    }

    @MainActor
    private func saveKey(_ key: String, source: String?) async {
        isBusy = true
        resetMessage()
        defer { isBusy = false }

        do {
            if try await save(key) {
                sessionKey = key
                isSuccess = true
                message = source.map { "Imported from \($0)" } ?? "Session key saved"
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.5))
                    resetMessage()
                    onSaved()
                }
            } else {
                showError("Session key validation failed")
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func showError(_ text: String) {
        message = text
        isSuccess = false
    }

    private func resetMessage() {
        message = nil
        isSuccess = false
        offersFullDiskAccessSettings = false
    }
}
