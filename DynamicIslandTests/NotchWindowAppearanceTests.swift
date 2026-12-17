/*
 * Isle (built on Atoll / DynamicIsland)
 * See NOTICE for details.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import AppKit
import XCTest
@testable import Isle

@MainActor
final class NotchWindowAppearanceTests: XCTestCase {
    /// The notch surface is black, so its text must not follow a light system appearance.
    func testNotchWindowStaysDarkInLightAppearance() {
        let previous = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .aqua)
        defer { NSApp.appearance = previous }

        let window = DynamicIslandWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )

        XCTAssertEqual(
            window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]),
            .darkAqua
        )
    }
}
