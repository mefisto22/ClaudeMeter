import AppKit
import Foundation
import Observation

/// Usage state of a single Claude account.
struct AccountUsageState: Equatable {
    var usageData: UsageData?
    var isLoading: Bool = false
    var isRefreshing: Bool = false
    var errorMessage: String?
}

/// Main application model for SwiftUI-first architecture.
@MainActor
@Observable
final class AppModel {
    // MARK: - Published State

    var settings: AppSettings = .default {
        didSet {
            guard hasLoadedSettings else { return }
            scheduleSettingsSave(previous: oldValue)
        }
    }

    /// Usage state per account ID.
    var accountStates: [UUID: AccountUsageState] = [:]

    /// Account shown in the popover; `nil` means the primary account.
    var selectedAccountId: UUID?

    var isSetupComplete: Bool = false
    var isReady: Bool = false

    // MARK: - Displayed Account Convenience

    /// Account whose details the popover shows.
    var displayedAccount: ClaudeAccount? {
        if let selectedAccountId, let account = settings.account(withId: selectedAccountId) {
            return account
        }
        return settings.primaryAccount
    }

    /// Usage of the displayed account.
    var usageData: UsageData? {
        displayedAccount.flatMap { accountStates[$0.id]?.usageData }
    }

    /// Error of the displayed account.
    var errorMessage: String? {
        displayedAccount.flatMap { accountStates[$0.id]?.errorMessage }
    }

    /// Whether the displayed account is loading its first data.
    var isLoading: Bool {
        displayedAccount.flatMap { accountStates[$0.id]?.isLoading } ?? false
    }

    /// Whether any account is refreshing.
    var isRefreshing: Bool {
        accountStates.values.contains { $0.isRefreshing }
    }

    func state(for accountId: UUID) -> AccountUsageState {
        accountStates[accountId] ?? AccountUsageState()
    }

    // MARK: - Dependencies

    @ObservationIgnored private let settingsRepository: SettingsRepositoryProtocol
    @ObservationIgnored private let keychainRepository: KeychainRepositoryProtocol
    @ObservationIgnored private let cacheRepository: CacheRepositoryProtocol
    @ObservationIgnored private let usageService: UsageServiceProtocol
    @ObservationIgnored private let notificationService: NotificationServiceProtocol
    @ObservationIgnored private let sessionKeyImportService: SessionKeyImportServiceProtocol

    // MARK: - Private

    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var settingsSaveTask: Task<Void, Never>?
    @ObservationIgnored private var wakeTask: Task<Void, Never>?
    @ObservationIgnored private var hasLoadedSettings: Bool = false
    @ObservationIgnored private var isDemoMode: Bool = false
    @ObservationIgnored private let refreshClock = ContinuousClock()

    // MARK: - Initialization

    init(
        settingsRepository: SettingsRepositoryProtocol = SettingsRepository(),
        keychainRepository: KeychainRepositoryProtocol = CachedKeychainRepository(),
        cacheRepository: CacheRepositoryProtocol? = nil,
        usageService: UsageServiceProtocol? = nil,
        notificationService: NotificationServiceProtocol? = nil,
        sessionKeyImportService: SessionKeyImportServiceProtocol = SessionKeyImportService()
    ) {
        self.settingsRepository = settingsRepository
        self.keychainRepository = keychainRepository
        self.sessionKeyImportService = sessionKeyImportService

        let cacheRepository = cacheRepository ?? CacheRepository()
        self.cacheRepository = cacheRepository
        self.usageService = usageService ?? UsageService(
            networkService: NetworkService(),
            cacheRepository: cacheRepository,
            keychainRepository: keychainRepository
        )
        self.notificationService = notificationService ?? NotificationService(
            settingsRepository: settingsRepository
        )

        self.notificationService.setupDelegate()
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        guard !isReady else { return }
        settings = await settingsRepository.load()
        hasLoadedSettings = true

        await migrateLegacyAccountIfNeeded()

        isSetupComplete = !settings.accounts.isEmpty
        await syncPublicExport()
        isReady = true

        if isSetupComplete {
            await refreshUsage(forceRefresh: true)
            startRefreshLoop()
        }

        startWakeObserver()
    }

    // MARK: - Usage

    /// Refreshes every account concurrently; one account's failure doesn't affect the others.
    func refreshUsage(forceRefresh: Bool = false) async {
        guard isSetupComplete else {
            accountStates = [:]
            return
        }

        let accountIds = settings.accounts.map(\.id)
        await withTaskGroup(of: Void.self) { group in
            for accountId in accountIds {
                group.addTask { [weak self] in
                    await self?.refreshUsage(accountId: accountId, forceRefresh: forceRefresh)
                }
            }
        }
    }

    /// Refreshes a single account.
    func refreshUsage(accountId: UUID, forceRefresh: Bool = false) async {
        guard let account = settings.account(withId: accountId) else { return }
        guard !state(for: accountId).isRefreshing else { return }

        updateState(accountId) { state in
            if state.usageData == nil {
                state.isLoading = true
            }
            state.isRefreshing = true
            state.errorMessage = nil
        }

        do {
            let data = try await usageService.fetchUsage(for: account, forceRefresh: forceRefresh)
            updateState(accountId) { $0.usageData = data }
            if settings.account(withId: accountId) != nil {
                await notificationService.evaluateThresholds(
                    usageData: data,
                    settings: settings,
                    account: account
                )
            }
        } catch {
            updateState(accountId) { $0.errorMessage = error.localizedDescription }
        }

        updateState(accountId) { state in
            state.isLoading = false
            state.isRefreshing = false
        }
    }

    // MARK: - Accounts

    /// Whether another account can be added.
    var canAddAccount: Bool {
        settings.accounts.count < ClaudeAccount.maxCount
    }

    /// Stored session key of an account.
    func loadSessionKey(accountId: UUID) async -> String? {
        guard let account = settings.account(withId: accountId) else { return nil }
        return try? await keychainRepository.retrieve(account: account.keychainAccount)
    }

    /// Validates a session key and adds it as a new account.
    /// - Returns: the new account, or `nil` when Claude rejects the key.
    @discardableResult
    func addAccount(sessionKey rawValue: String, name: String? = nil) async throws -> ClaudeAccount? {
        guard canAddAccount else {
            throw AppError.accountLimitReached
        }

        let sessionKey = try SessionKey(rawValue)
        if let existing = await existingAccount(withSessionKey: sessionKey.value) {
            throw AppError.accountAlreadyAdded(existing.name)
        }

        guard let organization = try await validatedOrganization(for: sessionKey) else {
            return nil
        }

        let number = nextAccountNumber()
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let account = ClaudeAccount(
            name: trimmedName.isEmpty ? "Account \(number)" : trimmedName,
            shortLabel: "\(number)",
            organizationId: organization.organizationUUID,
            organizationName: organization.name
        )

        try await keychainRepository.save(sessionKey: sessionKey.value, account: account.keychainAccount)

        var updated = settings
        updated.accounts.append(account)
        if updated.menuBarAccountId == nil {
            updated.menuBarAccountId = account.id
        }
        updated.isFirstLaunch = false
        settings = updated
        isSetupComplete = true

        await syncPublicExport()
        await refreshUsage(accountId: account.id, forceRefresh: true)
        startRefreshLoop()

        return account
    }

    /// Replaces the session key of an existing account.
    /// - Returns: `false` when Claude rejects the key.
    func updateSessionKey(accountId: UUID, sessionKey rawValue: String) async throws -> Bool {
        guard let account = settings.account(withId: accountId) else {
            throw AppError.accountNotFound
        }

        let sessionKey = try SessionKey(rawValue)
        if let existing = await existingAccount(withSessionKey: sessionKey.value), existing.id != accountId {
            throw AppError.accountAlreadyAdded(existing.name)
        }

        guard let organization = try await validatedOrganization(for: sessionKey) else {
            return false
        }

        try await keychainRepository.save(sessionKey: sessionKey.value, account: account.keychainAccount)
        updateAccount(accountId) { account in
            account.organizationId = organization.organizationUUID
            account.organizationName = organization.name
        }

        await refreshUsage(accountId: accountId, forceRefresh: true)
        return true
    }

    /// Renames an account and/or changes its menu bar label.
    func renameAccount(_ accountId: UUID, name: String, shortLabel: String) {
        updateAccount(accountId) { account in
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedName.isEmpty {
                account.name = trimmedName
            }
            let label = ClaudeAccount.sanitizedShortLabel(shortLabel)
            if !label.isEmpty {
                account.shortLabel = label
            }
        }
    }

    /// Removes an account, its Keychain entry and its cached data.
    func removeAccount(_ accountId: UUID) async throws {
        guard let account = settings.account(withId: accountId) else { return }

        try await keychainRepository.delete(account: account.keychainAccount)
        await cacheRepository.remove(accountId: accountId)

        var updated = settings
        updated.accounts.removeAll { $0.id == accountId }
        if updated.menuBarAccountId == accountId {
            updated.menuBarAccountId = updated.accounts.first?.id
        }
        if updated.accounts.isEmpty {
            updated.isFirstLaunch = true
            updated.menuBarDisplayMode = .single
        }
        settings = updated

        accountStates[accountId] = nil
        if selectedAccountId == accountId {
            selectedAccountId = nil
        }

        if updated.accounts.isEmpty {
            isSetupComplete = false
            refreshTask?.cancel()
        }

        await syncPublicExport()
    }

    // MARK: - Session Key (setup wizard)

    /// Adds the first account from a pasted session key.
    func validateAndSaveSessionKey(_ rawValue: String) async throws -> Bool {
        try await addAccount(sessionKey: rawValue) != nil
    }

    /// Imports the first browser session and adds it as an account.
    func importAndSaveSessionKey() async throws -> ImportedSessionKey {
        let imported = try await sessionKeyImportService.importSessionKey()
        guard try await addAccount(sessionKey: imported.value) != nil else {
            throw SessionKeyImportError.invalidImportedSessionKey
        }
        return imported
    }

    /// Browser sessions not yet added as accounts.
    func importableSessionKeys() async throws -> [ImportedSessionKey] {
        let all = try await sessionKeyImportService.importAllSessionKeys()
        var result: [ImportedSessionKey] = []
        for imported in all where await existingAccount(withSessionKey: imported.value) == nil {
            result.append(imported)
        }
        if result.isEmpty && !all.isEmpty {
            // Other accounts may sit in browsers macOS doesn't let us read.
            let blockedBrowsers = await sessionKeyImportService.blockedBrowserNames()
            if !blockedBrowsers.isEmpty {
                throw SessionKeyImportError.browserDataAccessDenied(blockedBrowsers)
            }
            throw SessionKeyImportError.allSessionsAlreadyAdded
        }
        return result
    }

    /// Adds a browser session chosen from `importableSessionKeys()`.
    @discardableResult
    func addImportedAccount(_ imported: ImportedSessionKey, name: String? = nil) async throws -> ClaudeAccount {
        guard let account = try await addAccount(sessionKey: imported.value, name: name) else {
            throw SessionKeyImportError.invalidImportedSessionKey
        }
        return account
    }

    // MARK: - Notifications

    func requestNotificationPermissionIfNeeded() async {
        let hasPermission = await notificationService.checkNotificationPermissions()
        if !hasPermission {
            _ = try? await notificationService.requestAuthorization()
        }
    }

    func checkNotificationPermissions() async -> Bool {
        await notificationService.checkNotificationPermissions()
    }

    func sendTestNotification() async throws {
        try await notificationService.sendThresholdNotification(
            percentage: 85.0,
            threshold: .warning,
            resetTime: Date().addingTimeInterval(3600)
        )
    }

    // MARK: - Private

    /// Moves the session key of single-account versions (Keychain account "default") to a new account.
    private func migrateLegacyAccountIfNeeded() async {
        let legacy = ClaudeAccount.legacyKeychainAccount
        guard settings.accounts.isEmpty,
              await keychainRepository.exists(account: legacy),
              let sessionKey = try? await keychainRepository.retrieve(account: legacy) else {
            return
        }

        let account = ClaudeAccount(
            name: "Account 1",
            shortLabel: "1",
            organizationId: settings.cachedOrganizationId
        )

        do {
            try await keychainRepository.save(sessionKey: sessionKey, account: account.keychainAccount)
        } catch {
            return
        }

        var updated = settings
        updated.accounts = [account]
        updated.menuBarAccountId = account.id
        updated.menuBarDisplayMode = .single
        updated.cachedOrganizationId = nil
        updated.isFirstLaunch = false
        settings = updated

        try? await keychainRepository.delete(account: legacy)
    }

    private func validatedOrganization(for sessionKey: SessionKey) async throws -> Organization? {
        guard try await usageService.validateSessionKey(sessionKey) else {
            return nil
        }

        let organizations = try await usageService.fetchOrganizations(sessionKey: sessionKey)
        guard let organization = organizations.first(where: { $0.organizationUUID != nil }) else {
            throw AppError.organizationNotFound
        }
        return organization
    }

    private func existingAccount(withSessionKey value: String) async -> ClaudeAccount? {
        for account in settings.accounts {
            if let stored = try? await keychainRepository.retrieve(account: account.keychainAccount),
               stored == value {
                return account
            }
        }
        return nil
    }

    /// Smallest positive number not used as "Account N" name or label yet.
    private func nextAccountNumber() -> Int {
        let usedLabels = Set(settings.accounts.map(\.shortLabel))
        let usedNames = Set(settings.accounts.map(\.name))
        var number = 1
        while usedLabels.contains("\(number)") || usedNames.contains("Account \(number)") {
            number += 1
        }
        return number
    }

    private func updateState(_ accountId: UUID, _ change: (inout AccountUsageState) -> Void) {
        guard settings.account(withId: accountId) != nil else { return }
        var state = accountStates[accountId] ?? AccountUsageState()
        change(&state)
        accountStates[accountId] = state
    }

    private func updateAccount(_ accountId: UUID, _ change: (inout ClaudeAccount) -> Void) {
        guard let index = settings.accounts.firstIndex(where: { $0.id == accountId }) else { return }
        var account = settings.accounts[index]
        change(&account)
        settings.accounts[index] = account
    }

    private func syncPublicExport() async {
        guard !isDemoMode else { return }
        await cacheRepository.configurePublicExport(
            accounts: settings.accounts,
            primaryAccountId: settings.primaryAccount?.id
        )
    }

    private func scheduleSettingsSave(previous: AppSettings) {
        guard !isDemoMode else { return }

        settingsSaveTask?.cancel()
        settingsSaveTask = Task {
            try? await settingsRepository.save(settings)
        }

        if previous.refreshInterval != settings.refreshInterval {
            startRefreshLoop()
        }

        if previous.accounts != settings.accounts
            || previous.primaryAccount?.id != settings.primaryAccount?.id {
            Task { await syncPublicExport() }
        }
    }

    private func startRefreshLoop() {
        refreshTask?.cancel()
        guard isSetupComplete else { return }

        let interval = Duration.seconds(Int(settings.refreshInterval))
        refreshTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await self.refreshClock.sleep(for: interval)
                await self.refreshUsage()
            }
        }
    }

    private func startWakeObserver() {
        wakeTask?.cancel()
        wakeTask = Task { [weak self] in
            guard let self else { return }
            for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didWakeNotification) {
                await self.refreshUsage(forceRefresh: true)
            }
        }
    }

    // MARK: - Demo Mode

    #if DEBUG
    /// Applies demo state for App Store screenshots.
    /// Skips normal bootstrap, sets state directly and never persists anything.
    func applyDemoState(accounts: [(account: ClaudeAccount, state: AccountUsageState)]) {
        isDemoMode = true
        var demoSettings = settings
        demoSettings.accounts = accounts.map(\.account)
        demoSettings.menuBarAccountId = accounts.first?.account.id
        demoSettings.menuBarDisplayMode = accounts.count > 1 ? .all : .single
        settings = demoSettings

        accountStates = Dictionary(uniqueKeysWithValues: accounts.map { ($0.account.id, $0.state) })
        isSetupComplete = !accounts.isEmpty
        isReady = true
        hasLoadedSettings = true
        // Don't start refresh loop or wake observer in demo mode
    }
    #endif
}
