import Foundation
@testable import ClaudeMeter

actor SettingsRepositoryFake: SettingsRepositoryProtocol {
    var settings: AppSettings = .default
    var notificationState = NotificationState()
    var notificationStates: [String: NotificationState] = [:]

    func setNotificationState(_ state: NotificationState) {
        notificationState = state
    }

    func load() async -> AppSettings {
        settings
    }

    func save(_ settings: AppSettings) async throws {
        self.settings = settings
    }

    func loadNotificationState() async -> NotificationState {
        notificationState
    }

    func saveNotificationState(_ state: NotificationState) async throws {
        notificationState = state
    }

    func loadNotificationStates() async -> [String: NotificationState] {
        notificationStates
    }

    func saveNotificationStates(_ states: [String: NotificationState]) async throws {
        notificationStates = states
        notificationState = NotificationState()
    }
}
