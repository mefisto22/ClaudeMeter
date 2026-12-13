import Foundation
@testable import ClaudeMeter

actor CacheRepositoryFake: CacheRepositoryProtocol {
    private(set) var cached: [UUID: UsageData] = [:]
    private(set) var lastKnown: [UUID: UsageData] = [:]
    private(set) var removedAccountIds: [UUID] = []
    private(set) var exportedAccounts: [ClaudeAccount] = []
    private(set) var exportedPrimaryAccountId: UUID?

    func cachedData(for accountId: UUID) -> UsageData? {
        cached[accountId]
    }

    func get(accountId: UUID) async -> UsageData? {
        cached[accountId]
    }

    func set(_ data: UsageData, accountId: UUID) async {
        cached[accountId] = data
        lastKnown[accountId] = data
    }

    func invalidate(accountId: UUID) async {
        cached[accountId] = nil
    }

    func getLastKnown(accountId: UUID) async -> UsageData? {
        lastKnown[accountId]
    }

    func remove(accountId: UUID) async {
        cached[accountId] = nil
        lastKnown[accountId] = nil
        removedAccountIds.append(accountId)
    }

    func configurePublicExport(accounts: [ClaudeAccount], primaryAccountId: UUID?) async {
        exportedAccounts = accounts
        exportedPrimaryAccountId = primaryAccountId
    }
}
