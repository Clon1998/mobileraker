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

    private let messenger: FlutterBinaryMessenger

    init(messenger: FlutterBinaryMessenger) {
        self.messenger = messenger
        super.init()
    }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        // Flutter only shows it where live activities are supported
        guard #available(iOS 16.1, *) else { return EmptyPlatformView(frame: frame) }
        let channel = FlutterMethodChannel(name: "\(Self.viewType)_\(viewId)", binaryMessenger: messenger)
        return LiveActivityPreviewPlatformView(frame: frame, arguments: args as? [String: Any] ?? [:], channel: channel)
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

/// What the preview shows, updated in place so the native view is not recreated (which flashes)
@available(iOS 16.1, *)
private final class LiveActivityPreviewModel: ObservableObject {
    @Published var activity: PrintActivity
    @Published var style: LiveActivityStyle

    init(activity: PrintActivity, style: LiveActivityStyle) {
        self.activity = activity
        self.style = style
    }
}

/// Arguments (all optional): style (`LiveActivityStyle` raw value), dark, machineName, colorLight, colorDark,
/// etaLabel, remainingLabel, stateLabels, printState, progress (0-1), remainingSeconds.
/// The method `update` on the view's channel `<viewType>_<viewId>` takes the same arguments.
@available(iOS 16.1, *)
private final class LiveActivityPreviewPlatformView: NSObject, FlutterPlatformView {
    private let host: UIHostingController<LiveActivityPreviewView>
    private let model: LiveActivityPreviewModel
    private let channel: FlutterMethodChannel

    init(frame: CGRect, arguments: [String: Any], channel: FlutterMethodChannel) {
        model = LiveActivityPreviewModel(activity: Self.activity(arguments), style: Self.style(arguments))
        host = UIHostingController(rootView: LiveActivityPreviewView(model: model))
        host.view.frame = frame
        host.view.backgroundColor = .clear
        host.overrideUserInterfaceStyle = Self.interfaceStyle(arguments)
        self.channel = channel
        super.init()

        channel.setMethodCallHandler { [weak self] call, result in
            guard let self, call.method == "update", let arguments = call.arguments as? [String: Any] else {
                result(FlutterMethodNotImplemented)
                return
            }
            self.update(arguments)
            result(nil)
        }
    }

    deinit {
        channel.setMethodCallHandler(nil)
    }

    func view() -> UIView {
        host.view
    }

    private func update(_ arguments: [String: Any]) {
        host.overrideUserInterfaceStyle = Self.interfaceStyle(arguments)
        model.activity = Self.activity(arguments)
        let style = Self.style(arguments)
        guard style != model.style else { return }
        // Same duration and curve as the size animation in Flutter
        withAnimation(.easeInOut(duration: 0.5)) {
            model.style = style
        }
    }

    private static func style(_ arguments: [String: Any]) -> LiveActivityStyle {
        (arguments["style"] as? String).flatMap(LiveActivityStyle.init(rawValue:)) ?? .toolpath
    }

    private static func interfaceStyle(_ arguments: [String: Any]) -> UIUserInterfaceStyle {
        arguments["dark"] as? Bool ?? true ? .dark : .light
    }

    private static func activity(_ arguments: [String: Any]) -> PrintActivity {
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
            file: "Mobileraker_Logo.gcode"
        )
        return PrintActivity(attributes: attributes, state: state, image: UIImage(named: "preview_thumbnail"))
    }
}

/// The Lock Screen view on a platter like the system's
@available(iOS 16.1, *)
private struct LiveActivityPreviewView: View {
    @ObservedObject var model: LiveActivityPreviewModel

    var body: some View {
        ZStack {
            // A new identity per style cross-fades between them
            MediumPrintLockScreenView(activity: model.activity, style: model.style)
                .id(model.style)
                .transition(.opacity)
        }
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
