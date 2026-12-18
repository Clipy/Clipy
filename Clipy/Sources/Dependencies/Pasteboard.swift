//
//  Pasteboard.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/11/30.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies

protocol PasteboardProtocol: Sendable {
    var changeCount: Int { get }
    var types: [NSPasteboard.PasteboardType]? { get }
    var pasteboardItems: [NSPasteboardItem]? { get }

    func data(forType dataType: NSPasteboard.PasteboardType) -> Data?
    @discardableResult func clearContents() -> Int
    @discardableResult func declareTypes(_ newTypes: [NSPasteboard.PasteboardType], owner newOwner: Any?) -> Int
    @discardableResult func setData(_ data: Data?, forType dataType: NSPasteboard.PasteboardType) -> Bool
    @discardableResult func setString(_ string: String, forType dataType: NSPasteboard.PasteboardType) -> Bool
    @discardableResult func writeObjects(_ objects: [any NSPasteboardWriting]) -> Bool
}

extension NSPasteboard: PasteboardProtocol {}

extension DependencyValues {
    var pasteboard: any PasteboardProtocol {
        get { self[PasteboardKey.self] }
        set { self[PasteboardKey.self] = newValue }
    }

    private enum PasteboardKey: DependencyKey {
        static let liveValue: any PasteboardProtocol = NSPasteboard.general
        static var testValue: any PasteboardProtocol { NSPasteboard.withUniqueName() }
    }
}
