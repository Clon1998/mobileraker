/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import Foundation

/// How the live activity looks, chosen by the user in the app's notification settings.
/// The app stores it in the shared App Group, so it also applies to activities started remotely by the companion.
enum LiveActivityStyle: String, CaseIterable {
    /// The picture of the print grows with the progress, a nozzle draws the toolpath
    case toolpath
    /// A spool unwinds its filament, the picture of the print is in the background
    case spool
    /// The design before the redesign: text and a progress bar
    case classic

    private static let key = "liveActivityStyle"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: LiveActivityThumbnail.appGroupId)
    }

    static var current: LiveActivityStyle {
        defaults?.string(forKey: key).flatMap(LiveActivityStyle.init(rawValue:)) ?? .toolpath
    }

    /// Returns whether the style changed
    @discardableResult
    static func save(_ style: LiveActivityStyle) -> Bool {
        guard style != current else { return false }
        defaults?.set(style.rawValue, forKey: key)
        return true
    }
}
