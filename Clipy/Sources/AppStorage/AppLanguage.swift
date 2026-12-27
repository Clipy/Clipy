//
//  AppLanguage.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/09.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Dependencies
import Foundation
import Sharing

struct AppLanguage {
    static let supportedLanguages = Bundle.main.localizations.filter { $0 != "Base" }.sorted {
        displayName(for: $0).localizedStandardCompare(displayName(for: $1)) == .orderedAscending
    }

    static func displayName(for identifier: String) -> String {
        Locale(identifier: identifier).localizedString(forIdentifier: identifier) ?? identifier
    }

    @Dependency(\.defaultAppStorage)
    private var appStorage

    private let domainName: String?
    private let key = "AppleLanguages"

    init(domainName: String? = Bundle.main.bundleIdentifier) {
        self.domainName = domainName
    }

    var selectedLanguage: String? {
        get {
            guard let domainName,
                  let languages = appStorage.persistentDomain(forName: domainName)?[key] as? [String],
                  !languages.isEmpty else { return nil }
            return Bundle.preferredLocalizations(from: Self.supportedLanguages, forPreferences: languages).first
        }
        nonmutating set {
            if let newValue {
                appStorage.set([newValue], forKey: key)
            } else {
                appStorage.removeObject(forKey: key)
            }
        }
    }
}
