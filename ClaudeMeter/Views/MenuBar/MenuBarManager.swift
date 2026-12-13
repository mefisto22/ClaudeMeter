//
//  MenuBarManager.swift
//  ClaudeMeter
//
//  Created by Edd on 2026-01-14.
//

import AppKit
import Observation
import SwiftUI

/// Manages NSStatusItem and NSPopover presentation.
@MainActor
final class MenuBarManager {
    private let appModel: AppModel
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private let iconCache = IconCache()
    private let iconRenderer = MenuBarIconRenderer()
    private var openUsageObserver: NSObjectProtocol?

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    func start() {
        setupStatusItem()
        createPopover()
        observeIconUpdates()
        observeOpenPopoverRequests()

        Task {
            await appModel.bootstrap()
        }
    }

    #if DEBUG
    /// Starts the menu bar without calling bootstrap.
    /// Used in demo mode when state is pre-configured.
    func startWithoutBootstrap() {
        setupStatusItem()
        createPopover()
        observeIconUpdates()
        observeOpenPopoverRequests()
    }
    #endif

    deinit {
        if let openUsageObserver {
            NotificationCenter.default.removeObserver(openUsageObserver)
        }
    }

    // MARK: - Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem?.button else { return }

        button.target = self
        button.action = #selector(togglePopover)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageOnly
        button.setAccessibilityLabel("ClaudeMeter")

        updateIcon()
    }

    private func createPopover() {
        let popoverView = MenuBarPopoverView(appModel: appModel) { [weak self] in
            self?.closePopover()
        }
        let hostingController = NSHostingController(rootView: popoverView)

        let popover = NSPopover()
        popover.contentViewController = hostingController
        popover.behavior = .transient
        popover.animates = true

        self.popover = popover
    }

    private func observeOpenPopoverRequests() {
        openUsageObserver = NotificationCenter.default.addObserver(
            forName: .openUsagePopover,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.showPopover()
            }
        }
    }

    // MARK: - Observation

    private func observeIconUpdates() {
        withObservationTracking {
            _ = appModel.accountStates
            _ = appModel.settings.accounts
            _ = appModel.settings.menuBarDisplayMode
            _ = appModel.settings.menuBarAccountId
            _ = appModel.settings.iconStyle
            _ = appModel.settings.isColoredIcon
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateIcon()
                self.observeIconUpdates()
            }
        }
    }

    private func updateIcon() {
        guard let button = statusItem?.button else { return }

        let style = appModel.settings.iconStyle
        let isColored = appModel.settings.isColoredIcon
        let entries = appModel.settings.menuBarAccounts.map(iconEntry(for:))

        if entries.count > 1 {
            let key = "combined|\(style.rawValue)|\(isColored)|" + entries.map(\.cacheKey).joined(separator: "||")
            let image = iconCache.get(key: key) ?? {
                let rendered = iconRenderer.renderCombined(entries: entries, iconStyle: style, isColored: isColored)
                iconCache.set(rendered, key: key)
                return rendered
            }()
            button.image = image
            button.setAccessibilityLabel("ClaudeMeter: " + entries.map { "\($0.label) \(Int($0.percentage))%" }.joined(separator: ", "))
            return
        }

        let entry = entries.first ?? MenuBarIconEntry(
            label: "",
            percentage: 0,
            weeklyPercentage: 0,
            status: .safe,
            isLoading: false,
            isStale: false
        )
        let percentage = entry.percentage
        let weeklyPercentage = entry.weeklyPercentage
        let status = entry.status
        let isStale = entry.isStale
        let isLoading = entry.isLoading
        button.setAccessibilityLabel("ClaudeMeter")

        if let cachedImage = iconCache.get(
            percentage: percentage,
            status: status,
            isLoading: isLoading,
            isStale: isStale,
            iconStyle: style,
            weeklyPercentage: weeklyPercentage,
            isColored: isColored
        ) {
            button.image = cachedImage
            return
        }

        let image = iconRenderer.render(
            percentage: percentage,
            status: status,
            isLoading: isLoading,
            isStale: isStale,
            iconStyle: style,
            weeklyPercentage: weeklyPercentage,
            isColored: isColored
        )

        iconCache.set(
            image,
            percentage: percentage,
            status: status,
            isLoading: isLoading,
            isStale: isStale,
            iconStyle: style,
            weeklyPercentage: weeklyPercentage,
            isColored: isColored
        )

        button.image = image
    }

    private func iconEntry(for account: ClaudeAccount) -> MenuBarIconEntry {
        let state = appModel.state(for: account.id)
        return MenuBarIconEntry(
            label: account.shortLabel,
            percentage: clamped(state.usageData?.sessionUsage.percentage ?? 0),
            weeklyPercentage: clamped(state.usageData?.weeklyUsage.percentage ?? 0),
            status: state.usageData?.primaryStatus ?? .safe,
            isLoading: state.isLoading,
            isStale: state.usageData?.isStale ?? false
        )
    }

    private func clamped(_ value: Double) -> Double {
        max(0, min(value, 100))
    }

    // MARK: - Popover Control

    @objc private func togglePopover() {
        guard let popover else { return }
        popover.isShown ? closePopover() : showPopover()
    }

    private func showPopover() {
        guard let button = statusItem?.button, let popover else { return }
        guard !popover.isShown else { return }

        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func closePopover() {
        popover?.performClose(nil)
    }
}
