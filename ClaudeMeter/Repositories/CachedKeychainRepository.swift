import Foundation

/// Keeps session keys in memory after the first Keychain read.
///
/// macOS asks for the login password whenever an app whose signature is not on an item's
/// access list reads it. Reading every key once per launch (instead of on every refresh)
/// keeps those prompts to at most one per account per launch.
actor CachedKeychainRepository: KeychainRepositoryProtocol {
    private let base: KeychainRepositoryProtocol
    private var cache: [String: String] = [:]

    init(base: KeychainRepositoryProtocol = KeychainRepository()) {
        self.base = base
    }

    func save(sessionKey: String, account: String) async throws {
        try await base.save(sessionKey: sessionKey, account: account)
        cache[account] = sessionKey
    }

    func retrieve(account: String) async throws -> String {
        if let cached = cache[account] {
            return cached
        }
        let sessionKey = try await base.retrieve(account: account)
        cache[account] = sessionKey
        return sessionKey
    }

    func update(sessionKey: String, account: String) async throws {
        try await base.update(sessionKey: sessionKey, account: account)
        cache[account] = sessionKey
    }

    func delete(account: String) async throws {
        cache[account] = nil
        try await base.delete(account: account)
    }

    func exists(account: String) async -> Bool {
        if cache[account] != nil {
            return true
        }
        return await base.exists(account: account)
    }
}
