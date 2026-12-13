import Foundation
@testable import ClaudeMeter

actor UsageServiceStub: UsageServiceProtocol {
    let fetchUsageResult: Result<UsageData, Error>
    /// Per-account results keyed by account name; falls back to `fetchUsageResult`.
    let resultsByAccountName: [String: Result<UsageData, Error>]
    let isSessionKeyValid: Bool
    let organizations: [Organization]
    private(set) var fetchedAccountNames: [String] = []

    init(
        fetchUsageResult: Result<UsageData, Error>,
        resultsByAccountName: [String: Result<UsageData, Error>] = [:],
        organizations: [Organization] = [],
        isSessionKeyValid: Bool = true
    ) {
        self.fetchUsageResult = fetchUsageResult
        self.resultsByAccountName = resultsByAccountName
        self.organizations = organizations
        self.isSessionKeyValid = isSessionKeyValid
    }

    func fetchUsage(for account: ClaudeAccount, forceRefresh: Bool) async throws -> UsageData {
        fetchedAccountNames.append(account.name)
        switch resultsByAccountName[account.name] ?? fetchUsageResult {
        case .success(let data):
            return data
        case .failure(let error):
            throw error
        }
    }

    func fetchOrganizations(sessionKey: SessionKey) async throws -> [Organization] {
        organizations
    }

    func validateSessionKey(_ sessionKey: SessionKey) async throws -> Bool {
        isSessionKeyValid
    }
}
