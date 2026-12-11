//
//  PrintActivity.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 12.12.26.
//

import UIKit

/// What the activity's views show. Built from the system's context in the widget, and by the app for the
/// previews in its settings, so both render the very same views.
@available(iOS 16.1, *)
struct PrintActivity {
    let attributes: LiveActivitiesAppAttributes
    let state: LiveActivitiesAppAttributes.ContentState
    /// There was no update for a while
    var isStale = false
    /// Shown instead of the thumbnail stored for the file, e.g. in the app's previews
    var image: UIImage? = nil
}
