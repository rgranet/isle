/*
 * Atoll (DynamicIsland)
 * Copyright (C) 2024-2026 Atoll Contributors
 *
 * Originally from boring.notch project
 * Modified and adapted for Atoll (DynamicIsland)
 * See NOTICE for details.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import AppKit

extension NSScreen {
    /// Whether this is the Mac's built-in panel (the one with the notch on notched Macs).
    var isBuiltInDisplay: Bool {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return false
        }
        return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) != 0
    }

    /// Display that hosts the single notch window when "Show on all displays" is off.
    ///
    /// The display chosen in Settings wins while it is connected. Otherwise the notch
    /// must still land somewhere: macOS 27 renamed the built-in display, so the stored
    /// name stopped matching and the notch window was hidden entirely. The saved
    /// preference is left untouched, so the chosen display is used again on reconnect.
    static func notchHostScreen(preferredName: String, automaticallySwitch: Bool) -> NSScreen? {
        if let preferred = screens.first(where: { $0.localizedName == preferredName }) {
            return preferred
        }
        let builtIn = screens.first(where: \.isBuiltInDisplay)
        if automaticallySwitch { return main ?? builtIn ?? screens.first }
        return builtIn ?? main ?? screens.first
    }
}
