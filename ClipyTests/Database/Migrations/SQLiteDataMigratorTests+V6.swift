//
//  SQLiteDataMigratorTests+V6.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/05.
//
//  Copyright © 2015-2026 Clipy Project.
//

import SQLiteData
import Testing
@testable import Clipy

extension SQLiteDataMigratorTests {
    @Test
    func migrationV6() throws {
        let database = try DatabaseQueue(configuration: SQLiteDataDatabase.configuration)
        var migrator = DatabaseMigrator()
        migrator.registerMigrationV1()
        migrator.registerMigrationV2()
        migrator.registerMigrationV3()
        migrator.registerMigrationV4()
        migrator.registerMigrationV5()
        migrator.registerMigrationV6()
        try migrator.migrate(database)

        try expectV5TableNames(database)
        try expectV5Triggers(database)
        try expectV5Tables(database)
        try expectV6Indexes(database)
        try expectV6Tables(database)
    }

    func expectV6Indexes(_ database: DatabaseQueue) throws {
        try database.read { database in
            let indexes = try indexes(database)
            #expect(
                indexes == [
                    "index_pasteboardHistories_on_contentHash",
                    "index_pasteboardHistories_on_createdAt",
                    "index_pasteboardHistories_on_updateAt",
                    "index_pasteboardHistoryAssets_on_pasteboardHistoryID_index",
                    "index_snippetFolders_on_index",
                    "index_snippets_on_folderID",
                    "index_snippets_on_folderID_index",
                    "index_snippets_on_index"
                ]
            )
        }
    }

    func expectV6Tables(_ database: DatabaseQueue) throws {
        try database.read { database in
            let columnNames = try columnNames(of: "pasteboardHistories", database: database)
            #expect(
                columnNames == [
                    "contentHash",
                    "createdAt",
                    "deviceID",
                    "id",
                    "ocrText",
                    "pasteboardTypes",
                    "title",
                    "updateAt"
                ]
            )
        }
        try expectV4TablesExceptPasteboardHistories(database)
    }
}
