//
//  CacheRepository.swift
//  ClaudeMeter
//
//  Created by Edd on 2025-11-14.
//

import Foundation

/// Actor-isolated two-tier cache repository, keyed by account.
///
/// Public export (for statusline scripts and other external tools):
/// - `~/.claudemeter/usage.json` – usage of the primary (menu bar) account, same format as before
/// - `~/.claudemeter/accounts/<account-id>.json` – usage of each account
/// - `~/.claudemeter/accounts.json` – index of accounts (id, name, label, file)
actor CacheRepository: CacheRepositoryProtocol {
    private struct MemoryEntry {
        let data: UsageData
        let timestamp: Date
    }

    private struct AccountIndexEntry: Encodable {
        let id: UUID
        let name: String
        let shortLabel: String
        let isPrimary: Bool
        let file: String

        enum CodingKeys: String, CodingKey {
            case id
            case name
            case shortLabel = "short_label"
            case isPrimary = "is_primary"
            case file
        }
    }

    private var memoryCache: [UUID: MemoryEntry] = [:]
    private var primaryAccountId: UUID?
    private let cacheTTL: TimeInterval = Constants.Cache.ttl
    private let cacheDirectory: URL
    private let publicDirectory: URL
    private let publicAccountsDirectory: URL
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager

        let appSupport = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!

        cacheDirectory = appSupport.appendingPathComponent("com.claudemeter", isDirectory: true)
        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)

        let homeDir = fileManager.homeDirectoryForCurrentUser
        publicDirectory = homeDir.appendingPathComponent(".claudemeter", isDirectory: true)
        publicAccountsDirectory = publicDirectory.appendingPathComponent("accounts", isDirectory: true)
        try? fileManager.createDirectory(at: publicAccountsDirectory, withIntermediateDirectories: true)
    }

    // MARK: - CacheRepositoryProtocol

    func get(accountId: UUID) async -> UsageData? {
        guard let entry = memoryCache[accountId],
              Date().timeIntervalSince(entry.timestamp) < cacheTTL else {
            return nil
        }
        return entry.data
    }

    func set(_ data: UsageData, accountId: UUID) async {
        memoryCache[accountId] = MemoryEntry(data: data, timestamp: Date())
        write(data, to: diskCacheURL(for: accountId), pretty: false)
        write(data, to: publicAccountURL(for: accountId), pretty: true)
        if accountId == primaryAccountId {
            write(data, to: publicUsageURL, pretty: true)
        }
    }

    func invalidate(accountId: UUID) async {
        memoryCache[accountId] = nil
    }

    func getLastKnown(accountId: UUID) async -> UsageData? {
        guard let jsonData = try? Data(contentsOf: diskCacheURL(for: accountId)) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(UsageData.self, from: jsonData)
    }

    func remove(accountId: UUID) async {
        memoryCache[accountId] = nil
        try? fileManager.removeItem(at: diskCacheURL(for: accountId))
        try? fileManager.removeItem(at: publicAccountURL(for: accountId))
    }

    func configurePublicExport(accounts: [ClaudeAccount], primaryAccountId: UUID?) async {
        let primaryChanged = self.primaryAccountId != primaryAccountId
        self.primaryAccountId = primaryAccountId

        let index = accounts.map { account in
            AccountIndexEntry(
                id: account.id,
                name: account.name,
                shortLabel: account.shortLabel,
                isPrimary: account.id == primaryAccountId,
                file: publicAccountURL(for: account.id).path
            )
        }
        write(index, to: publicDirectory.appendingPathComponent("accounts.json"), pretty: true)

        if primaryChanged, let primaryAccountId,
           let data = await getLastKnown(accountId: primaryAccountId) {
            write(data, to: publicUsageURL, pretty: true)
        }
    }

    // MARK: - Private

    private var publicUsageURL: URL {
        publicDirectory.appendingPathComponent("usage.json")
    }

    private func diskCacheURL(for accountId: UUID) -> URL {
        cacheDirectory.appendingPathComponent("usage_cache_\(accountId.uuidString).json")
    }

    private func publicAccountURL(for accountId: UUID) -> URL {
        publicAccountsDirectory.appendingPathComponent("\(accountId.uuidString).json")
    }

    private func write<T: Encodable>(_ value: T, to url: URL, pretty: Bool) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if pretty {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        }
        guard let jsonData = try? encoder.encode(value) else { return }
        // Silently fail: the cache and the public export are best effort.
        try? jsonData.write(to: url, options: .atomic)
    }
}
