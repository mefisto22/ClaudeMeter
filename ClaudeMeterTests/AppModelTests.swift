import XCTest
@testable import ClaudeMeter

@MainActor
final class AppModelTests: XCTestCase {
    private var settingsRepository: SettingsRepositoryFake!
    private var keychainRepository: KeychainRepositoryFake!
    private var cacheRepository: CacheRepositoryFake!
    private var notificationService: NotificationServiceSpy!

    override func setUp() async throws {
        settingsRepository = SettingsRepositoryFake()
        keychainRepository = KeychainRepositoryFake()
        cacheRepository = CacheRepositoryFake()
        notificationService = NotificationServiceSpy()
    }

    // MARK: - Launch

    func test_bootstrap_withoutAccounts_showsSetupState() async {
        let appModel = makeAppModel(usageService: failingUsageService())

        await appModel.bootstrap()

        XCTAssertTrue(appModel.isReady)
        XCTAssertFalse(appModel.isSetupComplete)
        XCTAssertNil(appModel.usageData)
        XCTAssertNil(appModel.errorMessage)
    }

    func test_bootstrap_migratesSingleAccountSessionKey() async throws {
        let expectedUsage = makeUsageData(percentage: TestConstants.sessionPercentage)
        let organizationId = UUID(uuidString: TestConstants.organizationUUIDString)
        var legacySettings = AppSettings.default
        legacySettings.cachedOrganizationId = organizationId
        legacySettings.isFirstLaunch = false
        await settingsRepository.save(legacySettingsOrFail: legacySettings)
        try await keychainRepository.save(
            sessionKey: TestConstants.sessionKeyValue,
            account: ClaudeAccount.legacyKeychainAccount
        )
        let appModel = makeAppModel(usageService: UsageServiceStub(fetchUsageResult: .success(expectedUsage)))

        await appModel.bootstrap()

        let account = try XCTUnwrap(appModel.settings.accounts.first)
        let movedKey = try await keychainRepository.retrieve(account: account.keychainAccount)
        let legacyExists = await keychainRepository.exists(account: ClaudeAccount.legacyKeychainAccount)
        XCTAssertEqual(appModel.settings.accounts.count, 1)
        XCTAssertEqual(account.organizationId, organizationId)
        XCTAssertNil(appModel.settings.cachedOrganizationId)
        XCTAssertEqual(appModel.settings.menuBarAccountId, account.id)
        XCTAssertEqual(movedKey, TestConstants.sessionKeyValue)
        XCTAssertFalse(legacyExists)
        XCTAssertTrue(appModel.isSetupComplete)
        XCTAssertEqual(appModel.usageData, expectedUsage)
    }

    func test_userWithAccount_seesUsageAfterLaunch() async throws {
        let expectedUsage = makeUsageData(percentage: TestConstants.sessionPercentage)
        try await storeAccounts([makeAccount("Work")])
        let appModel = makeAppModel(usageService: UsageServiceStub(fetchUsageResult: .success(expectedUsage)))

        await appModel.bootstrap()

        XCTAssertTrue(appModel.isReady)
        XCTAssertTrue(appModel.isSetupComplete)
        XCTAssertEqual(appModel.usageData, expectedUsage)
        XCTAssertNil(appModel.errorMessage)
        XCTAssertEqual(notificationService.lastEvaluatedUsageData, expectedUsage)
    }

    func test_userWithAccount_seesErrorWhenUsageFailsAfterLaunch() async throws {
        let failure = TestError(message: TestConstants.fetchFailureMessage)
        try await storeAccounts([makeAccount("Work")])
        let appModel = makeAppModel(usageService: UsageServiceStub(fetchUsageResult: .failure(failure)))

        await appModel.bootstrap()

        XCTAssertTrue(appModel.isSetupComplete)
        XCTAssertNil(appModel.usageData)
        XCTAssertEqual(appModel.errorMessage, failure.localizedDescription)
        XCTAssertNil(notificationService.lastEvaluatedUsageData)
    }

    func test_bootstrap_publishesAccountIndexForExternalTools() async throws {
        let work = makeAccount("Work")
        let personal = makeAccount("Personal")
        try await storeAccounts([work, personal], menuBarAccountId: personal.id)
        let appModel = makeAppModel(usageService: failingUsageService())

        await appModel.bootstrap()

        let exportedAccounts = await cacheRepository.exportedAccounts
        let exportedPrimary = await cacheRepository.exportedPrimaryAccountId
        XCTAssertEqual(exportedAccounts.map(\.name), ["Work", "Personal"])
        XCTAssertEqual(exportedPrimary, personal.id)
    }

    // MARK: - Refreshing

    func test_refreshingUsage_showsLatestUsageAndClearsError() async throws {
        let expectedUsage = makeUsageData(percentage: TestConstants.sessionPercentage)
        let appModel = try await makeReadyAppModel(
            accounts: [makeAccount("Work")],
            usageService: UsageServiceStub(fetchUsageResult: .success(expectedUsage))
        )

        await appModel.refreshUsage(forceRefresh: true)

        XCTAssertEqual(appModel.usageData, expectedUsage)
        XCTAssertNil(appModel.errorMessage)
        XCTAssertFalse(appModel.isRefreshing)
        XCTAssertFalse(appModel.isLoading)
        XCTAssertEqual(notificationService.lastEvaluatedUsageData, expectedUsage)
    }

    func test_refreshingUsage_showsErrorWhenFetchFails() async throws {
        let failure = TestError(message: TestConstants.fetchFailureMessage)
        let appModel = try await makeReadyAppModel(
            accounts: [makeAccount("Work")],
            usageService: UsageServiceStub(fetchUsageResult: .failure(failure))
        )

        await appModel.refreshUsage(forceRefresh: false)

        XCTAssertNil(appModel.usageData)
        XCTAssertEqual(appModel.errorMessage, failure.localizedDescription)
        XCTAssertFalse(appModel.isRefreshing)
        XCTAssertFalse(appModel.isLoading)
        XCTAssertNil(notificationService.lastEvaluatedUsageData)
    }

    func test_refreshingUsage_withoutAccounts_clearsUsage() async {
        let appModel = makeAppModel(usageService: failingUsageService())
        appModel.accountStates[UUID()] = AccountUsageState(usageData: makeUsageData(percentage: 50))

        await appModel.refreshUsage(forceRefresh: false)

        XCTAssertTrue(appModel.accountStates.isEmpty)
        XCTAssertNil(notificationService.lastEvaluatedUsageData)
    }

    func test_twoAccounts_areRefreshedIndependently() async throws {
        let workUsage = makeUsageData(percentage: 72)
        let failure = TestError(message: TestConstants.fetchFailureMessage)
        let work = makeAccount("Work")
        let personal = makeAccount("Personal")
        let usageService = UsageServiceStub(
            fetchUsageResult: .failure(TestError(message: TestConstants.unexpectedErrorMessage)),
            resultsByAccountName: ["Work": .success(workUsage), "Personal": .failure(failure)]
        )
        let appModel = try await makeReadyAppModel(accounts: [work, personal], usageService: usageService)

        await appModel.refreshUsage(forceRefresh: true)

        XCTAssertEqual(appModel.state(for: work.id).usageData, workUsage)
        XCTAssertNil(appModel.state(for: work.id).errorMessage)
        XCTAssertNil(appModel.state(for: personal.id).usageData)
        XCTAssertEqual(appModel.state(for: personal.id).errorMessage, failure.localizedDescription)
        XCTAssertEqual(Set(notificationService.evaluatedAccountIds), [work.id])
    }

    func test_popoverSelection_showsSelectedAccountUsage() async throws {
        let work = makeAccount("Work")
        let personal = makeAccount("Personal")
        let personalUsage = makeUsageData(percentage: 18)
        let usageService = UsageServiceStub(
            fetchUsageResult: .success(makeUsageData(percentage: 72)),
            resultsByAccountName: ["Personal": .success(personalUsage)]
        )
        let appModel = try await makeReadyAppModel(accounts: [work, personal], usageService: usageService)
        await appModel.refreshUsage(forceRefresh: true)

        appModel.selectedAccountId = personal.id

        XCTAssertEqual(appModel.displayedAccount, personal)
        XCTAssertEqual(appModel.usageData, personalUsage)
    }

    // MARK: - Adding Accounts

    func test_userWithInvalidSessionKey_staysInSetup() async throws {
        let appModel = makeAppModel(usageService: UsageServiceStub(
            fetchUsageResult: .failure(TestError(message: TestConstants.unexpectedErrorMessage)),
            isSessionKeyValid: false
        ))

        let result = try await appModel.validateAndSaveSessionKey(TestConstants.sessionKeyValue)

        XCTAssertFalse(result)
        XCTAssertFalse(appModel.isSetupComplete)
        XCTAssertTrue(appModel.settings.isFirstLaunch)
        XCTAssertTrue(appModel.settings.accounts.isEmpty)
        XCTAssertNil(appModel.usageData)
    }

    func test_userWithValidSessionKey_entersUsageAndLoadsData() async throws {
        let expectedUsage = makeUsageData(percentage: TestConstants.sessionPercentage)
        let appModel = makeAppModel(usageService: UsageServiceStub(
            fetchUsageResult: .success(expectedUsage),
            organizations: [testOrganization],
            isSessionKeyValid: true
        ))

        let result = try await appModel.validateAndSaveSessionKey(TestConstants.sessionKeyValue)

        let account = try XCTUnwrap(appModel.settings.accounts.first)
        let savedKey = try await keychainRepository.retrieve(account: account.keychainAccount)
        XCTAssertTrue(result)
        XCTAssertTrue(appModel.isSetupComplete)
        XCTAssertFalse(appModel.settings.isFirstLaunch)
        XCTAssertEqual(account.name, "Account 1")
        XCTAssertEqual(account.shortLabel, "1")
        XCTAssertEqual(account.organizationId, UUID(uuidString: TestConstants.organizationUUIDString))
        XCTAssertEqual(account.organizationName, "Test Org")
        XCTAssertEqual(appModel.settings.menuBarAccountId, account.id)
        XCTAssertEqual(savedKey, TestConstants.sessionKeyValue)
        XCTAssertEqual(appModel.usageData, expectedUsage)
    }

    func test_addingSecondAccount_keepsMenuBarOnFirstAccount() async throws {
        let appModel = makeAppModel(usageService: UsageServiceStub(
            fetchUsageResult: .success(makeUsageData(percentage: TestConstants.sessionPercentage)),
            organizations: [testOrganization]
        ))

        let first = try await appModel.addAccount(sessionKey: TestConstants.sessionKeyValue)
        let second = try await appModel.addAccount(sessionKey: "sk-ant-second-session-key", name: "Personal")

        XCTAssertEqual(appModel.settings.accounts.map(\.name), ["Account 1", "Personal"])
        XCTAssertEqual(second?.shortLabel, "2")
        XCTAssertEqual(appModel.settings.menuBarAccountId, first?.id)
        XCTAssertEqual(appModel.settings.menuBarAccounts.map(\.id), [first?.id])
    }

    func test_addingSameSessionTwice_isRejected() async throws {
        let appModel = makeAppModel(usageService: UsageServiceStub(
            fetchUsageResult: .success(makeUsageData(percentage: TestConstants.sessionPercentage)),
            organizations: [testOrganization]
        ))
        try await appModel.addAccount(sessionKey: TestConstants.sessionKeyValue, name: "Work")

        do {
            try await appModel.addAccount(sessionKey: TestConstants.sessionKeyValue)
            XCTFail("Expected accountAlreadyAdded")
        } catch AppError.accountAlreadyAdded(let name) {
            XCTAssertEqual(name, "Work")
            XCTAssertEqual(appModel.settings.accounts.count, 1)
        }
    }

    func test_addingAccountBeyondLimit_isRejected() async throws {
        let accounts = (1...ClaudeAccount.maxCount).map { makeAccount("A\($0)") }
        let appModel = try await makeReadyAppModel(
            accounts: accounts,
            usageService: UsageServiceStub(
                fetchUsageResult: .success(makeUsageData(percentage: 10)),
                organizations: [testOrganization]
            )
        )

        XCTAssertFalse(appModel.canAddAccount)
        do {
            try await appModel.addAccount(sessionKey: "sk-ant-one-too-many-key")
            XCTFail("Expected accountLimitReached")
        } catch AppError.accountLimitReached {
            XCTAssertEqual(appModel.settings.accounts.count, ClaudeAccount.maxCount)
        }
    }

    func test_userWithValidSessionKeyWithoutOrganization_staysInSetup() async {
        let appModel = makeAppModel(usageService: UsageServiceStub(
            fetchUsageResult: .failure(TestError(message: TestConstants.unexpectedErrorMessage)),
            organizations: [],
            isSessionKeyValid: true
        ))

        do {
            _ = try await appModel.validateAndSaveSessionKey(TestConstants.sessionKeyValue)
            XCTFail("Expected organizationNotFound to be thrown")
        } catch AppError.organizationNotFound {
            XCTAssertFalse(appModel.isSetupComplete)
            XCTAssertNil(appModel.usageData)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_updatingSessionKey_replacesKeyOfThatAccountOnly() async throws {
        let work = makeAccount("Work")
        let personal = makeAccount("Personal")
        let appModel = try await makeReadyAppModel(
            accounts: [work, personal],
            usageService: UsageServiceStub(
                fetchUsageResult: .success(makeUsageData(percentage: 10)),
                organizations: [testOrganization]
            )
        )

        let result = try await appModel.updateSessionKey(accountId: personal.id, sessionKey: "sk-ant-new-personal-key")

        let workKey = try await keychainRepository.retrieve(account: work.keychainAccount)
        let personalKey = try await keychainRepository.retrieve(account: personal.keychainAccount)
        XCTAssertTrue(result)
        XCTAssertEqual(workKey, sessionKeyValue(for: work))
        XCTAssertEqual(personalKey, "sk-ant-new-personal-key")
        XCTAssertEqual(appModel.settings.account(withId: personal.id)?.organizationName, "Test Org")
    }

    // MARK: - Browser Import

    func test_importingSessionKey_savesImportedKeyAndLoadsData() async throws {
        let expectedUsage = makeUsageData(percentage: TestConstants.sessionPercentage)
        let appModel = makeAppModel(
            usageService: UsageServiceStub(
                fetchUsageResult: .success(expectedUsage),
                organizations: [testOrganization],
                isSessionKeyValid: true
            ),
            importService: SessionKeyImportServiceStub(result: .success(ImportedSessionKey(
                value: TestConstants.sessionKeyValue,
                sourceDescription: "Chrome Default"
            )))
        )

        let imported = try await appModel.importAndSaveSessionKey()

        let account = try XCTUnwrap(appModel.settings.accounts.first)
        let savedKey = try await keychainRepository.retrieve(account: account.keychainAccount)
        XCTAssertEqual(imported.sourceDescription, "Chrome Default")
        XCTAssertEqual(savedKey, TestConstants.sessionKeyValue)
        XCTAssertTrue(appModel.isSetupComplete)
        XCTAssertEqual(appModel.usageData, expectedUsage)
    }

    func test_importingSessionKey_whenImportedKeyInvalid_staysInSetup() async throws {
        let appModel = makeAppModel(
            usageService: UsageServiceStub(
                fetchUsageResult: .failure(TestError(message: TestConstants.unexpectedErrorMessage)),
                organizations: [],
                isSessionKeyValid: false
            ),
            importService: SessionKeyImportServiceStub(result: .success(ImportedSessionKey(
                value: TestConstants.sessionKeyValue,
                sourceDescription: "Chrome Default"
            )))
        )

        do {
            _ = try await appModel.importAndSaveSessionKey()
            XCTFail("Expected invalidImportedSessionKey to be thrown")
        } catch SessionKeyImportError.invalidImportedSessionKey {
            XCTAssertFalse(appModel.isSetupComplete)
            XCTAssertNil(appModel.usageData)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_importableSessionKeys_skipsSessionsAlreadyAdded() async throws {
        let work = makeAccount("Work")
        let appModel = try await makeReadyAppModel(
            accounts: [work],
            usageService: failingUsageService(),
            importService: SessionKeyImportServiceStub(results: .success([
                ImportedSessionKey(value: sessionKeyValue(for: work), sourceDescription: "Chrome Default"),
                ImportedSessionKey(value: "sk-ant-personal-session-key", sourceDescription: "Chrome Profile 2"),
            ]))
        )

        let importable = try await appModel.importableSessionKeys()

        XCTAssertEqual(importable.map(\.sourceDescription), ["Chrome Profile 2"])
    }

    func test_importableSessionKeys_whenEverySessionIsAdded_explains() async throws {
        let work = makeAccount("Work")
        let appModel = try await makeReadyAppModel(
            accounts: [work],
            usageService: failingUsageService(),
            importService: SessionKeyImportServiceStub(results: .success([
                ImportedSessionKey(value: sessionKeyValue(for: work), sourceDescription: "Chrome Default"),
            ]))
        )

        do {
            _ = try await appModel.importableSessionKeys()
            XCTFail("Expected allSessionsAlreadyAdded")
        } catch SessionKeyImportError.allSessionsAlreadyAdded {
            // Expected
        }
    }

    func test_importableSessionKeys_whenOtherBrowsersAreBlocked_asksForFullDiskAccess() async throws {
        let work = makeAccount("Work")
        let importService = SessionKeyImportServiceStub(results: .success([
            ImportedSessionKey(value: sessionKeyValue(for: work), sourceDescription: "Brave Default"),
        ]))
        await importService.setBlockedBrowsers(["Safari", "Chrome"])
        let appModel = try await makeReadyAppModel(
            accounts: [work],
            usageService: failingUsageService(),
            importService: importService
        )

        do {
            _ = try await appModel.importableSessionKeys()
            XCTFail("Expected browserDataAccessDenied")
        } catch SessionKeyImportError.browserDataAccessDenied(let browsers) {
            XCTAssertEqual(browsers, ["Safari", "Chrome"])
            XCTAssertTrue(SessionKeyImportError.browserDataAccessDenied(browsers).offersFullDiskAccessSettings)
        }
    }

    // MARK: - Removing and Renaming

    func test_removingMenuBarAccount_movesMenuBarToRemainingAccount() async throws {
        let work = makeAccount("Work")
        let personal = makeAccount("Personal")
        let appModel = try await makeReadyAppModel(
            accounts: [work, personal],
            menuBarAccountId: work.id,
            usageService: UsageServiceStub(fetchUsageResult: .success(makeUsageData(percentage: 10)))
        )
        await appModel.refreshUsage(forceRefresh: true)

        try await appModel.removeAccount(work.id)

        let workKeyExists = await keychainRepository.exists(account: work.keychainAccount)
        let removedIds = await cacheRepository.removedAccountIds
        XCTAssertEqual(appModel.settings.accounts, [personal])
        XCTAssertEqual(appModel.settings.menuBarAccountId, personal.id)
        XCTAssertNil(appModel.accountStates[work.id])
        XCTAssertFalse(workKeyExists)
        XCTAssertEqual(removedIds, [work.id])
        XCTAssertTrue(appModel.isSetupComplete)
    }

    func test_removingLastAccount_returnsToSetupState() async throws {
        let work = makeAccount("Work")
        let appModel = try await makeReadyAppModel(
            accounts: [work],
            usageService: UsageServiceStub(fetchUsageResult: .success(makeUsageData(percentage: 10)))
        )
        await appModel.refreshUsage(forceRefresh: true)

        try await appModel.removeAccount(work.id)

        XCTAssertFalse(appModel.isSetupComplete)
        XCTAssertNil(appModel.usageData)
        XCTAssertNil(appModel.errorMessage)
        XCTAssertTrue(appModel.settings.accounts.isEmpty)
        XCTAssertTrue(appModel.settings.isFirstLaunch)
    }

    func test_renamingAccount_updatesNameAndLabel() async throws {
        let work = makeAccount("Work")
        let appModel = try await makeReadyAppModel(accounts: [work], usageService: failingUsageService())

        appModel.renameAccount(work.id, name: "  Office ", shortLabel: "Office")

        XCTAssertEqual(appModel.settings.accounts.first?.name, "Office")
        XCTAssertEqual(appModel.settings.accounts.first?.shortLabel, "Of")
    }

    // MARK: - Notifications

    func test_userWithNotificationPermission_doesNotSeePermissionPrompt() async {
        notificationService.hasPermission = true
        let appModel = makeAppModel(usageService: failingUsageService())

        await appModel.requestNotificationPermissionIfNeeded()

        XCTAssertEqual(notificationService.requestAuthorizationCallCount, 0)
    }

    func test_userWithoutNotificationPermission_isPromptedForPermission() async {
        notificationService.hasPermission = false
        let appModel = makeAppModel(usageService: failingUsageService())

        await appModel.requestNotificationPermissionIfNeeded()

        XCTAssertEqual(notificationService.requestAuthorizationCallCount, 1)
    }

    func test_userSendsTestNotification_triggersNotificationService() async throws {
        let appModel = makeAppModel(usageService: failingUsageService())

        try await appModel.sendTestNotification()

        XCTAssertEqual(notificationService.sentThresholdType, .warning)
        XCTAssertEqual(notificationService.sentThresholdPercentage, 85.0)
    }

    // MARK: - Helpers

    private var testOrganization: Organization {
        Organization(id: 1, uuid: TestConstants.organizationUUIDString, name: "Test Org")
    }

    private func makeAppModel(
        usageService: UsageServiceStub,
        importService: SessionKeyImportServiceStub? = nil
    ) -> AppModel {
        AppModel(
            settingsRepository: settingsRepository,
            keychainRepository: keychainRepository,
            cacheRepository: cacheRepository,
            usageService: usageService,
            notificationService: notificationService,
            sessionKeyImportService: importService ?? SessionKeyImportServiceStub(
                result: .failure(SessionKeyImportError.noSessionKeyFound)
            )
        )
    }

    /// App model bootstrapped with the given accounts already saved.
    private func makeReadyAppModel(
        accounts: [ClaudeAccount],
        menuBarAccountId: UUID? = nil,
        usageService: UsageServiceStub,
        importService: SessionKeyImportServiceStub? = nil
    ) async throws -> AppModel {
        try await storeAccounts(accounts, menuBarAccountId: menuBarAccountId)
        let appModel = makeAppModel(usageService: usageService, importService: importService)
        await appModel.bootstrap()
        return appModel
    }

    private func storeAccounts(_ accounts: [ClaudeAccount], menuBarAccountId: UUID? = nil) async throws {
        var settings = AppSettings.default
        settings.accounts = accounts
        settings.menuBarAccountId = menuBarAccountId ?? accounts.first?.id
        settings.isFirstLaunch = accounts.isEmpty
        try await settingsRepository.save(settings)
        for account in accounts {
            try await keychainRepository.save(
                sessionKey: sessionKeyValue(for: account),
                account: account.keychainAccount
            )
        }
    }

    private func failingUsageService() -> UsageServiceStub {
        UsageServiceStub(fetchUsageResult: .failure(TestError(message: TestConstants.unexpectedErrorMessage)))
    }
}

private func makeAccount(_ name: String) -> ClaudeAccount {
    ClaudeAccount(
        name: name,
        shortLabel: String(name.prefix(1)),
        organizationId: UUID(uuidString: TestConstants.organizationUUIDString)
    )
}

private func sessionKeyValue(for account: ClaudeAccount) -> String {
    "sk-ant-\(account.name.lowercased())-session-key"
}

private extension SettingsRepositoryFake {
    func save(legacySettingsOrFail settings: AppSettings) async {
        try? await save(settings)
    }
}

private func makeUsageData(percentage: Double) -> UsageData {
    let resetDate = Date().addingTimeInterval(TestConstants.oneHourInterval)
    let sessionUsage = UsageLimit(utilization: percentage, resetAt: resetDate)
    let weeklyUsage = UsageLimit(utilization: TestConstants.weeklyPercentage, resetAt: resetDate)

    return UsageData(
        sessionUsage: sessionUsage,
        weeklyUsage: weeklyUsage,
        sonnetUsage: nil,
        lastUpdated: Date()
    )
}
