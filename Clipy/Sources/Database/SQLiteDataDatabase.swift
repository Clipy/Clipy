//
//  SQLiteDataDatabase.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/05/22.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Dependencies
import Foundation
import SQLiteData
import SwiftData

enum SQLiteDataDatabase {
    static func databaseURL() throws -> URL {
        var applicationSupportDirectory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        if let bundleIdentifier = Bundle.main.bundleIdentifier {
            applicationSupportDirectory.append(path: bundleIdentifier)
            try? FileManager.default.createDirectory(
                at: applicationSupportDirectory,
                withIntermediateDirectories: true,
                attributes: nil
            )
        }
        return applicationSupportDirectory.appendingPathComponent("sqlite.db")
    }

    static var configuration: Configuration {
        @Dependency(\.context) var context

        var configuration = Configuration()
        configuration.prepareDatabase {
            $0.add(function: $normalizeSearchText)
            #if DEBUG
            switch context {
            case .live, .preview:
                $0.trace { print($0.expandedDescription) }
            case .test:
                break
            }
            #endif
        }
        return configuration
    }

    @DatabaseFunction(isDeterministic: true)
    static func normalizeSearchText(_ text: String?) -> String {
        (text ?? "").precomposedStringWithCanonicalMapping
            .folding(options: .caseInsensitive, locale: nil)
            .precomposedStringWithCanonicalMapping
    }

    static var isCloudKitEnabled: Bool {
        ModelConfiguration(groupContainer: .automatic).cloudKitContainerIdentifier != nil
    }
}

extension DependencyValues {
    mutating func bootstrapDatabase() throws {
        let database = try SQLiteData.defaultDatabase(
            path: SQLiteDataDatabase.databaseURL().absoluteString,
            configuration: SQLiteDataDatabase.configuration
        )

        var migrator = DatabaseMigrator()
        migrator.registerMigration()

        #if DEBUG
        @Dependency(\.context) var context
        switch context {
        case .live, .preview:
            migrator.eraseDatabaseOnSchemaChange = true
        case .test:
            break
        }
        #endif

        try migrator.migrate(database)

        defaultDatabase = database
    }

    mutating func prepareSyncEngineIfAvailable() {
        guard SQLiteDataDatabase.isCloudKitEnabled else { return }

        do {
            defaultSyncEngine = try SyncEngine(
                for: defaultDatabase,
                tables: PasteboardHistory.self, PasteboardHistoryAsset.self, PasteboardHistoryThumbnailAsset.self, SnippetFolder.self, Snippet.self,
                // Keep iCloud synchronization disabled for now. Setting this to true starts
                // synchronization, and a future release will make this user-configurable.
                startImmediately: false
            )
        } catch {
            #if DEBUG
            print("Failed to initialize the iCloud sync engine: \(error)")
            #endif
        }
    }
}
