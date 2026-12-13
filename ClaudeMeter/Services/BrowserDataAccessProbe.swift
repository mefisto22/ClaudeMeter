import Foundation

/// Detects browsers whose data macOS hides from ClaudeMeter.
///
/// Since macOS 14, other apps' data (Safari's container, Chrome's profile folder, …) is
/// protected: without Full Disk Access a listing fails with "no permission". The cookie
/// library reports that the same way as a missing browser, so check separately.
enum BrowserDataAccessProbe {
    /// Browser name and data folder relative to the home directory.
    static let browserDataFolders: [(name: String, path: String)] = [
        ("Safari", "Library/Containers/com.apple.Safari/Data/Library/Cookies"),
        ("Chrome", "Library/Application Support/Google/Chrome"),
        ("Arc", "Library/Application Support/Arc/User Data"),
        ("Brave", "Library/Application Support/BraveSoftware/Brave-Browser"),
        ("Edge", "Library/Application Support/Microsoft Edge"),
        ("Vivaldi", "Library/Application Support/Vivaldi"),
        ("Chromium", "Library/Application Support/Chromium"),
        ("Firefox", "Library/Application Support/Firefox/Profiles"),
    ]

    /// Names of installed browsers whose data folder exists but can't be read.
    static func blockedBrowserNames(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) -> [String] {
        browserDataFolders.compactMap { browser in
            let url = homeDirectory.appendingPathComponent(browser.path, isDirectory: true)
            do {
                _ = try fileManager.contentsOfDirectory(atPath: url.path)
                return nil
            } catch let error as NSError {
                return isPermissionDenied(error) ? browser.name : nil
            }
        }
    }

    static func isPermissionDenied(_ error: NSError) -> Bool {
        if error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError {
            return true
        }
        if error.domain == NSPOSIXErrorDomain && (error.code == Int(EPERM) || error.code == Int(EACCES)) {
            return true
        }
        return false
    }
}
