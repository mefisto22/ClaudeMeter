import Foundation

/// A Claude account tracked by ClaudeMeter.
/// The session key itself lives in the Keychain under `keychainAccount`.
struct ClaudeAccount: Codable, Identifiable, Equatable, Hashable, Sendable {
    /// Maximum number of accounts the UI supports.
    static let maxCount = 4

    /// Keychain account name used by single-account versions of ClaudeMeter.
    static let legacyKeychainAccount = "default"

    let id: UUID

    /// User-facing account name, e.g. "Work" or "Personal".
    var name: String

    /// One or two characters shown next to the icon in the menu bar.
    var shortLabel: String

    /// Claude organization used for usage lookups.
    var organizationId: UUID?

    /// Claude organization display name (informational).
    var organizationName: String?

    init(
        id: UUID = UUID(),
        name: String,
        shortLabel: String,
        organizationId: UUID? = nil,
        organizationName: String? = nil
    ) {
        self.id = id
        self.name = name
        self.shortLabel = Self.sanitizedShortLabel(shortLabel)
        self.organizationId = organizationId
        self.organizationName = organizationName
    }

    /// Keychain account name holding this account's session key.
    var keychainAccount: String {
        id.uuidString
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortLabel = "short_label"
        case organizationId = "organization_id"
        case organizationName = "organization_name"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Account"
        let label = try container.decodeIfPresent(String.self, forKey: .shortLabel) ?? ""
        shortLabel = Self.sanitizedShortLabel(label.isEmpty ? String(name.prefix(1)) : label)
        organizationId = try container.decodeIfPresent(UUID.self, forKey: .organizationId)
        organizationName = try container.decodeIfPresent(String.self, forKey: .organizationName)
    }

    /// Trims and limits a menu bar label to two characters.
    static func sanitizedShortLabel(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(2))
    }
}

/// What the menu bar icon shows when more than one account is configured.
enum MenuBarDisplayMode: String, Codable, CaseIterable, Sendable {
    /// Only the selected account (`AppSettings.menuBarAccountId`).
    case single
    /// Every configured account side by side.
    case all
}

/// Picker-friendly representation of the menu bar choice.
enum MenuBarSelection: Hashable, Sendable {
    case account(UUID)
    case all
}
