//
//  UsagePopoverView.swift
//  ClaudeMeter
//
//  Created by Edd on 2025-11-14.
//

import SwiftUI
import AppKit

/// Usage popover view with detailed metrics
struct UsagePopoverView: View {
    @Bindable var appModel: AppModel
    let onRequestClose: (() -> Void)?
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Claude Usage")
                    .font(.title2)
                    .fontWeight(.bold)

                Spacer()

                // Refresh button
                Button(action: {
                    Task {
                        await appModel.refreshUsage(forceRefresh: true)
                    }
                }) {
                    if appModel.isRefreshing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.plain)
                .disabled(appModel.isRefreshing)
                .help("Refresh usage data")
                .keyboardShortcut("r", modifiers: .command)
            }
            .padding()

            if appModel.settings.accounts.count > 1 {
                accountPicker
                    .padding(.horizontal)
                    .padding(.bottom, 6)
                menuBarSelectionPicker
                    .padding(.horizontal)
                    .padding(.bottom, 10)
            }

            Divider()

            // Error banner
            if let errorMessage = appModel.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundColor(.primary)

                        Spacer()
                    }

                    HStack(spacing: 8) {
                        // Retry button for recoverable errors
                        Button("Retry") {
                            Task {
                                if let accountId = appModel.displayedAccount?.id {
                                    await appModel.refreshUsage(accountId: accountId, forceRefresh: true)
                                }
                            }
                        }
                        .buttonStyle(.bordered)

                        // Update Key button for authentication errors (per account, in Settings)
                        if errorMessage.contains("invalid") || errorMessage.contains("expired") || errorMessage.contains("authentication") {
                            Button("Update Session Key") {
                                openSettingsFront()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
                .padding()
                .background(Color.orange.opacity(0.1))

                Divider()
            }

            // Content
            if let usageData = appModel.usageData {
                ScrollView {
                    VStack(spacing: 16) {
                        // Session usage card
                        UsageCardView(
                            title: "5-Hour Session",
                            usageLimit: usageData.sessionUsage,
                            icon: "gauge.with.dots.needle.67percent",
                            windowDuration: Constants.Pacing.sessionWindow
                        )

                        // Weekly usage card
                        UsageCardView(
                            title: "Weekly Usage",
                            usageLimit: usageData.weeklyUsage,
                            icon: "calendar",
                            windowDuration: Constants.Pacing.weeklyWindow
                        )

                        // Sonnet usage card (conditional rendering)
                        if appModel.settings.isSonnetUsageShown, let sonnetUsage = usageData.sonnetUsage {
                            UsageCardView(
                                title: "Weekly Sonnet",
                                usageLimit: sonnetUsage,
                                icon: "sparkles",
                                windowDuration: Constants.Pacing.weeklyWindow
                            )
                        }
                    }
                    .padding()
                }
            } else {
                // Loading state
                VStack(spacing: 16) {
                    ProgressView()
                    Text("Loading usage data...")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            }

            Divider()

            // Footer with settings button
            HStack {
                Button("Settings") {
                    openSettingsFront()
                }
                .buttonStyle(.plain)
                .keyboardShortcut(",", modifiers: .command)
                .accessibilityLabel("Open settings window")

                Spacer()

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .keyboardShortcut("q", modifiers: .command)
                .accessibilityLabel("Quit application")
            }
            .padding()
        }
        .frame(width: 320, height: 460)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Usage Dashboard")
    }

    private var accountPicker: some View {
        Picker("Account", selection: accountSelection) {
            ForEach(appModel.settings.accounts) { account in
                Text(accountPickerTitle(for: account)).tag(account.id)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityLabel("Account")
    }

    /// What the menu bar icon shows: one account or all of them side by side.
    private var menuBarSelectionPicker: some View {
        HStack(spacing: 6) {
            Image(systemName: "menubar.rectangle")
                .foregroundStyle(.secondary)
            Text("Menu bar shows")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Picker("Menu bar shows", selection: $appModel.settings.menuBarSelection) {
                ForEach(appModel.settings.accounts) { account in
                    Text(account.name).tag(MenuBarSelection.account(account.id))
                }
                Divider()
                Text("All accounts").tag(MenuBarSelection.all)
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
        }
    }

    private var accountSelection: Binding<UUID> {
        Binding(
            get: { appModel.displayedAccount?.id ?? appModel.settings.accounts.first?.id ?? UUID() },
            set: { appModel.selectedAccountId = $0 }
        )
    }

    private func accountPickerTitle(for account: ClaudeAccount) -> String {
        guard let usage = appModel.state(for: account.id).usageData else {
            return account.name
        }
        return "\(account.name) · \(Int(usage.sessionUsage.percentage))%"
    }

    private func openSettingsFront() {
        onRequestClose?()
        if let keyWindow = NSApp.keyWindow, keyWindow.level != .normal {
            keyWindow.orderOut(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }
}
