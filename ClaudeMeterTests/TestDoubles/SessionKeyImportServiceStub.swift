import Foundation
@testable import ClaudeMeter

actor SessionKeyImportServiceStub: SessionKeyImportServiceProtocol {
    let result: Result<[ImportedSessionKey], Error>
    var blockedBrowsers: [String] = []

    func setBlockedBrowsers(_ names: [String]) {
        blockedBrowsers = names
    }

    func blockedBrowserNames() async -> [String] {
        blockedBrowsers
    }

    init(result: Result<ImportedSessionKey, Error>) {
        self.result = result.map { [$0] }
    }

    init(results: Result<[ImportedSessionKey], Error>) {
        self.result = results
    }

    func importSessionKey() async throws -> ImportedSessionKey {
        guard let first = try importAll().first else {
            throw SessionKeyImportError.noSessionKeyFound
        }
        return first
    }

    func importAllSessionKeys() async throws -> [ImportedSessionKey] {
        try importAll()
    }

    private func importAll() throws -> [ImportedSessionKey] {
        switch result {
        case .success(let imported):
            return imported
        case .failure(let error):
            throw error
        }
    }
}
