import Foundation
@testable import ClaudeMeter

@MainActor
final class NotificationServiceSpy: NotificationServiceProtocol {
    private(set) var lastEvaluatedUsageData: UsageData?
    private(set) var evaluatedAccountIds: [UUID] = []
    var hasPermission: Bool = true
    private(set) var requestAuthorizationCallCount: Int = 0
    private(set) var sentThresholdPercentage: Double?
    private(set) var sentThresholdType: UsageThresholdType?

    func setupDelegate() {}

    func requestAuthorization() async throws -> Bool {
        requestAuthorizationCallCount += 1
        return true
    }

    func evaluateThresholds(usageData: UsageData, settings: AppSettings, account: ClaudeAccount) async {
        lastEvaluatedUsageData = usageData
        evaluatedAccountIds.append(account.id)
    }

    func sendThresholdNotification(
        percentage: Double,
        threshold: UsageThresholdType,
        resetTime: Date,
        accountName: String?
    ) async throws {
        sentThresholdPercentage = percentage
        sentThresholdType = threshold
    }

    func sendResetNotification(accountName: String?) async throws {}

    func checkNotificationPermissions() async -> Bool {
        hasPermission
    }
}
