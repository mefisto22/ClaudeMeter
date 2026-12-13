import XCTest
@testable import ClaudeMeter

final class BrowserDataAccessProbeTests: XCTestCase {
    func test_missingBrowserFolders_areNotReportedAsBlocked() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }

        XCTAssertEqual(BrowserDataAccessProbe.blockedBrowserNames(homeDirectory: home), [])
    }

    func test_unreadableBrowserFolder_isReportedAsBlocked() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let chrome = home.appendingPathComponent("Library/Application Support/Google/Chrome")
        try FileManager.default.createDirectory(at: chrome, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: chrome.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: chrome.path)
            try? FileManager.default.removeItem(at: home)
        }

        XCTAssertEqual(BrowserDataAccessProbe.blockedBrowserNames(homeDirectory: home), ["Chrome"])
    }

    func test_permissionErrors_areRecognized() {
        XCTAssertTrue(BrowserDataAccessProbe.isPermissionDenied(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError)))
        XCTAssertFalse(BrowserDataAccessProbe.isPermissionDenied(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError)))
    }
}
