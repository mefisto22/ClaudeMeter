import XCTest
@testable import ClaudeMeter

final class CachedKeychainRepositoryTests: XCTestCase {
    func test_repeatedReads_hitKeychainOnce() async throws {
        let keychain = KeychainRepositoryFake()
        try await keychain.save(sessionKey: TestConstants.sessionKeyValue, account: "a")
        let repository = CachedKeychainRepository(base: keychain)

        for _ in 0..<5 {
            let value = try await repository.retrieve(account: "a")
            XCTAssertEqual(value, TestConstants.sessionKeyValue)
        }

        let retrieveCount = await keychain.retrieveCount
        XCTAssertEqual(retrieveCount, 1)
    }

    func test_savedKey_isServedWithoutKeychainRead() async throws {
        let keychain = KeychainRepositoryFake()
        let repository = CachedKeychainRepository(base: keychain)

        try await repository.save(sessionKey: TestConstants.sessionKeyValue, account: "a")
        let value = try await repository.retrieve(account: "a")

        let retrieveCount = await keychain.retrieveCount
        XCTAssertEqual(value, TestConstants.sessionKeyValue)
        XCTAssertEqual(retrieveCount, 0)
    }

    func test_deletedKey_isNotServedFromCache() async throws {
        let keychain = KeychainRepositoryFake()
        let repository = CachedKeychainRepository(base: keychain)
        try await repository.save(sessionKey: TestConstants.sessionKeyValue, account: "a")

        try await repository.delete(account: "a")

        let exists = await repository.exists(account: "a")
        XCTAssertFalse(exists)
        do {
            _ = try await repository.retrieve(account: "a")
            XCTFail("Expected notFound")
        } catch KeychainError.notFound {
            // Expected
        }
    }
}
