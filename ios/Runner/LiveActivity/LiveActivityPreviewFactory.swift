/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import Flutter
import SwiftUI
import UIKit

/// Shows the live activity's Lock Screen view in Flutter, e.g. to preview the styles in the settings.
/// It renders the widget's own SwiftUI views, which are part of the app target for this.
final class LiveActivityPreviewFactory: NSObject, FlutterPlatformViewFactory {
    static let viewType = "mobileraker/live_activity_preview"

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        // Flutter only shows it where live activities are supported
        guard #available(iOS 16.1, *) else { return EmptyPlatformView(frame: frame) }
        return LiveActivityPreviewPlatformView(frame: frame, arguments: args as? [String: Any] ?? [:])
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        FlutterStandardMessageCodec.sharedInstance()
    }
}

private final class EmptyPlatformView: NSObject, FlutterPlatformView {
    private let empty: UIView

    init(frame: CGRect) {
        empty = UIView(frame: frame)
    }

    func view() -> UIView {
        empty
    }
}

/// Arguments (all optional): style (`LiveActivityStyle` raw value), dark, machineName, colorLight, colorDark,
/// etaLabel, remainingLabel, stateLabels, printState, progress (0-1), remainingSeconds
@available(iOS 16.1, *)
private final class LiveActivityPreviewPlatformView: NSObject, FlutterPlatformView {
    private let host: UIHostingController<AnyView>

    init(frame: CGRect, arguments: [String: Any]) {
        let style = (arguments["style"] as? String).flatMap(LiveActivityStyle.init(rawValue:)) ?? .toolpath
        let dark = arguments["dark"] as? Bool ?? true
        let attributes = LiveActivitiesAppAttributes(
            machineUUID: nil,
            machineName: arguments["machineName"] as? String ?? "Prusa MK3S+",
            colorLight: arguments["colorLight"] as? Int ?? 0xFF2196F3,
            colorDark: arguments["colorDark"] as? Int ?? 0xFF2196F3,
            etaLabel: arguments["etaLabel"] as? String ?? "ETA",
            remainingLabel: arguments["remainingLabel"] as? String ?? "Remaining",
            stateLabels: arguments["stateLabels"] as? [String: String] ?? [:]
        )
        let remaining = arguments["remainingSeconds"] as? Double ?? 2 * 3600
        let state = LiveActivitiesAppAttributes.ContentState(
            progress: arguments["progress"] as? Double ?? 0.62,
            eta: Int(Date().addingTimeInterval(remaining).timeIntervalSince1970),
            printState: arguments["printState"] as? String ?? "printing",
            file: "Star-Destroyer_Secondary_Engine.gcode"
        )
        let activity = PrintActivity(attributes: attributes, state: state, image: UIImage(named: "preview_thumbnail"))

        host = UIHostingController(rootView: AnyView(LiveActivityPreviewView(activity: activity, style: style)))
        host.view.frame = frame
        host.view.backgroundColor = .clear
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        super.init()
    }

    func view() -> UIView {
        host.view
    }
}

/// The Lock Screen view on a platter like the system's
@available(iOS 16.1, *)
private struct LiveActivityPreviewView: View {
    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        MediumPrintLockScreenView(activity: activity, style: style)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                // Before iOS 26 the activity is always dark, from then on it is on the adaptive glass platter
                if activityUsesSystemGlass {
                    Color(UIColor.secondarySystemBackground)
                } else {
                    Color(white: 0.11)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
