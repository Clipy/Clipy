//
//  SQLiteDataMigrator+V6.swift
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

extension DatabaseMigrator {
    mutating func registerMigrationV6() {
        registerMigration("Add history content hashes and stabilize asset IDs") { database in
            try #sql(
                """
                ALTER TABLE "pasteboardHistories"
                ADD COLUMN "contentHash" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT ''
                """
            )
            .execute(database)

            try #sql(
                """
                UPDATE "pasteboardHistories" SET "contentHash" = "id"
                """
            )
            .execute(database)

            try #sql(
                """
                CREATE INDEX "index_pasteboardHistories_on_contentHash" ON "pasteboardHistories" ("contentHash")
                """
            )
            .execute(database)

            try #sql(
                """
                UPDATE OR IGNORE "pasteboardHistoryAssets"
                SET "id" = "pasteboardHistoryID" || '_' || "index"
                """
            )
            .execute(database)
        }
    }
}
