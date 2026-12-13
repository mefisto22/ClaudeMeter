import Foundation

/// Browser import result for a Claude session key.
struct ImportedSessionKey: Equatable, Sendable {
    let value: String
    let sourceDescription: String
}

/// Errors that can occur while importing a session key from browser cookies.
enum SessionKeyImportError: LocalizedError {
    case noSessionKeyFound
    case accessDenied
    case safariAccessDenied
    case browserKeychainAccessDenied(String)
    case invalidImportedSessionKey
    case allSessionsAlreadyAdded
    case browserDataAccessDenied([String])

    var errorDescription: String? {
        switch self {
        case .noSessionKeyFound:
            return "No Claude browser session found. Sign in to claude.ai and try again."
        case .accessDenied:
            return "ClaudeMeter could not access browser cookies. Allow the macOS prompt or paste your session."
        case .safariAccessDenied:
            return "Safari needs Full Disk Access to import cookies. Use Chrome/Arc/Brave or paste your session."
        case .browserKeychainAccessDenied(let browserName):
            return "Allow \(browserName) Safe Storage in Keychain, or paste your session."
        case .invalidImportedSessionKey:
            return "The imported Claude session key could not be validated."
        case .browserDataAccessDenied(let browsers):
            let names = browsers.joined(separator: ", ")
            return "macOS blocks ClaudeMeter from reading browser data (\(names)). Give ClaudeMeter Full Disk Access in System Settings, then quit and reopen ClaudeMeter."
        case .allSessionsAlreadyAdded:
            return "Every Claude session found in your browsers is already added. Sign in with another account in a different browser or browser profile."
        }
    }

    var offersFullDiskAccessSettings: Bool {
        switch self {
        case .safariAccessDenied, .browserDataAccessDenied:
            return true
        default:
            return false
        }
    }
}

/// Protocol for importing Claude session keys from local browser data.
protocol SessionKeyImportServiceProtocol: Actor {
    /// First Claude session found in local browsers.
    func importSessionKey() async throws -> ImportedSessionKey

    /// Every distinct Claude session found in local browsers and browser profiles.
    func importAllSessionKeys() async throws -> [ImportedSessionKey]

    /// Installed browsers whose data macOS hides from ClaudeMeter (Full Disk Access missing).
    func blockedBrowserNames() async -> [String]
}
