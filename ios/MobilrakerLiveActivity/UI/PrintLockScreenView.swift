//
//  OperationLockScreenView.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 22.07.24.
//


import WidgetKit
import SwiftUI

@available(iOS 16.1, *)
struct PrintLockScreenView: View {
    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        if #available(iOS 18.0, *) {
            AdaptiveLockScreenView(activity: activity, style: style)
        } else {
            MediumPrintLockScreenView(activity: activity, style: style)
        }
    }
}

/// The lock screen and the banner of devices without a Dynamic Island
@available(iOS 16.1, *)
struct MediumPrintLockScreenView: View {
    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        switch style {
        case .toolpath: StandardPrintLockScreenView(activity: activity)
        case .spool: SpoolPrintLockScreenView(activity: activity)
        case .classic: ClassicPrintLockScreenView(activity: activity)
        }
    }
}

/// Apple Watch and CarPlay
@available(iOS 16.1, *)
struct SmallStyledPrintLockScreenView: View {
    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        switch style {
        case .toolpath: SmallPrintLockScreenView(activity: activity)
        case .spool: SmallSpoolPrintLockScreenView(activity: activity)
        case .classic: SmallClassicPrintLockScreenView(activity: activity)
        }
    }
}

@available(iOS 18.0, *)
struct AdaptiveLockScreenView: View {
    @Environment(\.activityFamily) var activityFamily

    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        switch activityFamily {
        case .small:
            SmallStyledPrintLockScreenView(activity: activity, style: style)
        case .medium:
            MediumPrintLockScreenView(activity: activity, style: style)
        @unknown default:
            MediumPrintLockScreenView(activity: activity, style: style)
        }
    }
}

/// The Live Activity previews can't pick the small family, so this approximates the Watch and CarPlay slots with
/// fixed frames. A view that is too tall for the frame gets cut off here like it does on the device. The padding
/// stands in for the margin the system puts around the content; like the system, the card clips the background.
/// The widget extension only hosts widget previews, so this one runs in the app; that's why it builds its own data.
/// From iOS 26 on the views follow the color scheme (system glass), so the cards use adaptive colors as well.
@available(iOS 17.0, *)
private struct SmallFamilyPreviewGallery: View {
    private let attributes = LiveActivitiesAppAttributes(
        machineUUID: "preview",
        machineName: "Prusa MK3S+",
        colorLight: 0xFF0FF0FF,
        colorDark: 0xFFFF0000,
        etaLabel: "ETA",
        remainingLabel: "Time Remaining",
        stateLabels: ["printing": "Printing", "complete": "Complete", "paused": "Paused", "error": "Error", "cancelled": "Cancelled", "stale": "Not up to date"]
    )

    private var states: [LiveActivitiesAppAttributes.ContentState] {
        let eta = Int(Date().addingTimeInterval(3600 * 2).timeIntervalSince1970)
        return [
            .init(progress: 0.62, eta: eta, printState: "printing", file: "benchy.gcode"),
            .init(progress: 0.45, eta: eta, printState: "paused", file: "benchy.gcode"),
            .init(progress: 0.45, eta: nil, printState: "cancelled", file: "benchy.gcode"),
            .init(progress: 1, eta: nil, printState: "complete", file: "benchy.gcode"),
        ]
    }

    private let slots: [(name: String, size: CGSize)] = [
        ("Watch", CGSize(width: 170, height: 72)),
        ("CarPlay", CGSize(width: 250, height: 100)),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(LiveActivityStyle.allCases, id: \.self) { style in
                    ForEach(slots, id: \.name) { slot in
                        Text("\(style.rawValue), \(slot.name)").font(.caption)
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(Array(states.enumerated()), id: \.offset) { _, state in
                                    SmallStyledPrintLockScreenView(
                                        activity: PrintActivity(attributes: attributes, state: state),
                                        style: style
                                    )
                                    .padding(10)
                                    .frame(width: slot.size.width, height: slot.size.height)
                                    .background(.regularMaterial, in: .rect(cornerRadius: 16))
                                    .clipShape(.rect(cornerRadius: 16))
                                }
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .background(Color(UIColor.systemGray4))
    }
}

@available(iOS 17.0, *)
#Preview("Small family, dark", traits: .sizeThatFitsLayout) {
    SmallFamilyPreviewGallery()
        .preferredColorScheme(.dark)
}

@available(iOS 17.0, *)
#Preview("Small family, light", traits: .sizeThatFitsLayout) {
    SmallFamilyPreviewGallery()
        .preferredColorScheme(.light)
}
