//
//  BundleExtensionsTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/09/05.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Foundation
import XCTest
@testable import Clipy

final class BundleExtensionsTests: XCTestCase {
    func testAppNameFromMainBundle() {
        #if DEBUG
        XCTAssertEqual(Bundle.main.appName, "ClipyDEBUG")
        #else
        XCTAssertEqual(Bundle.main.appName, "Clipy")
        #endif
    }
}
