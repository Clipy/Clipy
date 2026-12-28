// 
//  WaitUntil.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
// 
//  Created by Shunsuke Furubayashi on 2026/07/10.
// 
//  Copyright © 2015-2026 Clipy Project.
//

import Foundation
import Testing

/// Waits until the condition is met, or fails the test at the call site after the timeout.
func waitUntil(
    timeout: Duration = .seconds(30),
    interval: TimeInterval = 0.01,
    sourceLocation: SourceLocation = #_sourceLocation,
    condition: @escaping @MainActor () async -> Bool
) async throws {
    // Time spent asleep does not count, so suspending the Mac does not fail the test.
    let clock = SuspendingClock()
    let deadline = clock.now + timeout
    while await !condition() {
        try #require(clock.now < deadline, "Timed out after \(timeout)", sourceLocation: sourceLocation)
        try await Task.sleep(for: .seconds(interval))
    }
}
