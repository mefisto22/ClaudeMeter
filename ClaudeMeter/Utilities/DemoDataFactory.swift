//
//  DemoDataFactory.swift
//  ClaudeMeter
//
//  Created by Edd on 2026-02-02.
//

#if DEBUG
import Foundation

/// Factory for creating demo state for App Store screenshots.
@MainActor
enum DemoDataFactory {
    /// Configures the app model for the given demo mode.
    static func configure(_ appModel: AppModel, for mode: DemoMode) {
        switch mode {
        case .safeUsage:
            apply(appModel, usage: makeUsageData(sessionPercentage: 42, weeklyPercentage: 10))

        case .warningUsage:
            apply(appModel, usage: makeUsageData(sessionPercentage: 72, weeklyPercentage: 45))

        case .criticalUsage:
            apply(appModel, usage: makeUsageData(sessionPercentage: 92, weeklyPercentage: 85))

        case .exceededUsage:
            apply(appModel, usage: makeUsageData(sessionPercentage: 105, weeklyPercentage: 100))

        case .withSonnet:
            apply(appModel, usage: makeUsageData(
                sessionPercentage: 65,
                weeklyPercentage: 40,
                sonnetPercentage: 25
            ))
            appModel.settings.isSonnetUsageShown = true

        case .loading:
            apply(appModel, usage: nil, isLoading: true)

        case .error:
            apply(
                appModel,
                usage: makeUsageData(sessionPercentage: 55, weeklyPercentage: 30),
                errorMessage: "Unable to connect to Claude.ai. Check your internet connection."
            )

        case .setupWizard:
            appModel.applyDemoState(accounts: [])

        case .twoAccounts:
            let work = ClaudeAccount(name: "Work", shortLabel: "W")
            let personal = ClaudeAccount(name: "Personal", shortLabel: "P")
            appModel.applyDemoState(accounts: [
                (work, AccountUsageState(usageData: makeUsageData(sessionPercentage: 72, weeklyPercentage: 45))),
                (personal, AccountUsageState(usageData: makeUsageData(sessionPercentage: 18, weeklyPercentage: 30))),
            ])
        }
    }

    private static func apply(
        _ appModel: AppModel,
        usage: UsageData?,
        errorMessage: String? = nil,
        isLoading: Bool = false
    ) {
        let account = ClaudeAccount(name: "Personal", shortLabel: "P")
        let state = AccountUsageState(
            usageData: usage,
            isLoading: isLoading,
            isRefreshing: false,
            errorMessage: errorMessage
        )
        appModel.applyDemoState(accounts: [(account, state)])
    }

    /// Creates UsageData with the given percentages.
    private static func makeUsageData(
        sessionPercentage: Double,
        weeklyPercentage: Double,
        sonnetPercentage: Double? = nil
    ) -> UsageData {
        let sessionResetAt = Date().addingTimeInterval(3 * 3600) // 3 hours from now
        let weeklyResetAt = Date().addingTimeInterval(4 * 24 * 3600) // 4 days from now

        let sessionUsage = UsageLimit(utilization: sessionPercentage, resetAt: sessionResetAt)
        let weeklyUsage = UsageLimit(utilization: weeklyPercentage, resetAt: weeklyResetAt)

        let sonnetUsage: UsageLimit?
        if let sonnetPercentage {
            sonnetUsage = UsageLimit(utilization: sonnetPercentage, resetAt: weeklyResetAt)
        } else {
            sonnetUsage = nil
        }

        return UsageData(
            sessionUsage: sessionUsage,
            weeklyUsage: weeklyUsage,
            sonnetUsage: sonnetUsage,
            lastUpdated: Date()
        )
    }
}
#endif
