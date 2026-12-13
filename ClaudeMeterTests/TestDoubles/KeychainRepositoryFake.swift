import Foundation
@testable import ClaudeMeter

actor KeychainRepositoryFake: KeychainRepositoryProtocol {
    private(set) var storage: [String: String] = [:]
    private(set) var retrieveCount: Int = 0

    func save(sessionKey: String, account: String) async throws {
        storage[account] = sessionKey
    }

    func retrieve(account: String) async throws -> String {
        retrieveCount += 1
        guard let sessionKey = storage[account] else {
            throw KeychainError.notFound
        }
        return sessionKey
    }

    func update(sessionKey: String, account: String) async throws {
        storage[account] = sessionKey
    }

    func delete(account: String) async throws {
        storage[account] = nil
    }

    func exists(account: String) async -> Bool {
        storage[account] != nil
    }
}
