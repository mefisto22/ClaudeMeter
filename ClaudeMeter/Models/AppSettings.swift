//
//  AppSettings.swift
//  ClaudeMeter
//
//  Created by Edd on 2025-11-14.
//

import Foundation

/// User preferences and app configuration
struct AppSettings: Codable, Equatable, Sendable {
    /// Refresh interval in seconds (60-600)
    var refreshInterval: TimeInterval

    /// Whether notifications are enabled
    var hasNotificationsEnabled: Bool

    /// Notification thresholds
    var notificationThresholds: NotificationThresholds

    /// Whether this is first launch
    var isFirstLaunch: Bool

    /// Last known organization ID (single-account versions only; kept for migration)
    var cachedOrganizationId: UUID?

    /// Configured Claude accounts, in display order
    var accounts: [ClaudeAccount]

    /// Whether the menu bar shows one account or all of them
    var menuBarDisplayMode: MenuBarDisplayMode

    /// Account shown in the menu bar when `menuBarDisplayMode == .single`
    var menuBarAccountId: UUID?

    /// Whether to show Sonnet usage in the popover
    var isSonnetUsageShown: Bool

    /// Menu bar icon display style
    var iconStyle: IconStyle

    /// Whether menu bar icons are shown in color instead of monochrome.
    var isColoredIcon: Bool

    static let `default` = AppSettings(
        refreshInterval: 60,
        hasNotificationsEnabled: true,
        notificationThresholds: .default,
        isFirstLaunch: true,
        cachedOrganizationId: nil,
        accounts: [],
        menuBarDisplayMode: .single,
        menuBarAccountId: nil,
        isSonnetUsageShown: false,
        iconStyle: .battery,
        isColoredIcon: true
    )

    enum CodingKeys: String, CodingKey {
        case refreshInterval = "refresh_interval"
        case hasNotificationsEnabled = "notifications_enabled"
        case notificationThresholds = "notification_thresholds"
        case isFirstLaunch = "is_first_launch"
        case cachedOrganizationId = "cached_organization_id"
        case accounts
        case menuBarDisplayMode = "menu_bar_display_mode"
        case menuBarAccountId = "menu_bar_account_id"
        case isSonnetUsageShown = "show_sonnet_usage"
        case iconStyle = "icon_style"
        case isColoredIcon = "is_colored_icon"
    }
}

extension AppSettings {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings.default

        refreshInterval = try container.decodeIfPresent(TimeInterval.self, forKey: .refreshInterval) ?? defaults.refreshInterval
        hasNotificationsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hasNotificationsEnabled) ?? defaults.hasNotificationsEnabled
        notificationThresholds = try container.decodeIfPresent(NotificationThresholds.self, forKey: .notificationThresholds) ?? defaults.notificationThresholds
        isFirstLaunch = try container.decodeIfPresent(Bool.self, forKey: .isFirstLaunch) ?? defaults.isFirstLaunch
        cachedOrganizationId = try container.decodeIfPresent(UUID.self, forKey: .cachedOrganizationId)
        accounts = (try? container.decodeIfPresent([ClaudeAccount].self, forKey: .accounts)) ?? defaults.accounts
        menuBarDisplayMode = (try? container.decodeIfPresent(MenuBarDisplayMode.self, forKey: .menuBarDisplayMode)) ?? defaults.menuBarDisplayMode
        menuBarAccountId = try? container.decodeIfPresent(UUID.self, forKey: .menuBarAccountId)
        isSonnetUsageShown = try container.decodeIfPresent(Bool.self, forKey: .isSonnetUsageShown) ?? defaults.isSonnetUsageShown
        iconStyle = try container.decodeIfPresent(IconStyle.self, forKey: .iconStyle) ?? defaults.iconStyle
        isColoredIcon = try container.decodeIfPresent(Bool.self, forKey: .isColoredIcon) ?? defaults.isColoredIcon
    }
}

extension AppSettings {
    /// Account used for the single-account menu bar, the popover default and `~/.claudemeter/usage.json`.
    var primaryAccount: ClaudeAccount? {
        if let menuBarAccountId, let account = accounts.first(where: { $0.id == menuBarAccountId }) {
            return account
        }
        return accounts.first
    }

    /// Accounts whose usage is rendered in the menu bar, in order.
    var menuBarAccounts: [ClaudeAccount] {
        switch menuBarDisplayMode {
        case .all where accounts.count > 1:
            return accounts
        default:
            return primaryAccount.map { [$0] } ?? []
        }
    }

    /// Combined menu bar choice for pickers.
    var menuBarSelection: MenuBarSelection {
        get {
            if menuBarDisplayMode == .all && accounts.count > 1 {
                return .all
            }
            return primaryAccount.map { .account($0.id) } ?? .all
        }
        set {
            switch newValue {
            case .all:
                menuBarDisplayMode = .all
            case .account(let id):
                menuBarDisplayMode = .single
                menuBarAccountId = id
            }
        }
    }

    func account(withId id: UUID) -> ClaudeAccount? {
        accounts.first(where: { $0.id == id })
    }
}

extension AppSettings {
    /// Validate refresh interval is within bounds
    mutating func setRefreshInterval(_ interval: TimeInterval) {
        refreshInterval = max(60, min(600, interval))
    }
}
