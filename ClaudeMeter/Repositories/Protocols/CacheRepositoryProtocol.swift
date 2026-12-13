import Foundation

/// Per-account usage cache.
protocol CacheRepositoryProtocol: Actor {
    /// Get cached usage data for an account (respects TTL)
    func get(accountId: UUID) async -> UsageData?

    /// Cache usage data for an account
    func set(_ data: UsageData, accountId: UUID) async

    /// Invalidate the memory cache of an account
    func invalidate(accountId: UUID) async

    /// Get last known data for an account (ignores TTL) for offline display
    func getLastKnown(accountId: UUID) async -> UsageData?

    /// Remove every cached and exported file of an account
    func remove(accountId: UUID) async

    /// Update the public export: account index and which account backs `usage.json`
    func configurePublicExport(accounts: [ClaudeAccount], primaryAccountId: UUID?) async
}
