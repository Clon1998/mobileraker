//
//  MobilrakerLiveActivityLiveActivity.swift
//  MobilrakerLiveActivity
//
//  Created by Patrick Schmidt on 08.09.23.
//

import ActivityKit
import WidgetKit
import SwiftUI
import Foundation


@main
struct MobilrakerLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        PrintingLiveActivity()
    }
}


struct PrintingLiveActivity: Widget {
    /// Fixed for previews, else the one the user chose in the app
    var style: LiveActivityStyle? = nil

    var body: some WidgetConfiguration {
        let liveAc = ActivityConfiguration(for: LiveActivitiesAppAttributes.self) { context in
            PrintLockScreenView(activity: PrintActivity(context), style: style ?? .current)
            .padding(14)
            // nil renders the opaque default background, a clear tint lets the system's glass platter show through (iOS 26+)
            .activityBackgroundTint(activityUsesSystemGlass ? Color.clear : Color.black.opacity(0.55))
            .activitySystemActionForegroundColor(activityUsesSystemGlass ? nil : Color(UIColor.label.dark))
            .widgetURL(PrintActivity(context).openPrinterURL)
        } dynamicIsland: { context in
            let activity = PrintActivity(context)
            // The island is always black
            let stateColor = activity.stateColor(dark: true)
            let style = style ?? .current
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(activity.printerName)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .padding(.leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if style == .classic {
                        PrintStatusIndicatorView(activity: activity, widthHeight: 25, progressLineWidth: 3.3)
                            .padding(.trailing)
                    } else {
                        Group {
                            if let symbol = activity.stateSymbol {
                                Image(systemName: symbol)
                            } else {
                                PrintPercentText(progress: activity.printProgress)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(stateColor)
                        .padding(.trailing)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Group {
                        switch style {
                        case .toolpath:
                            ToolpathIslandExpandedView(activity: activity)
                        case .spool:
                            SpoolIslandExpandedView(activity: activity)
                        case .classic:
                            ClassicIslandExpandedView(activity: activity)
                        }
                    }
                    .padding(.horizontal)
                }
            } compactLeading: {
                switch style {
                case .toolpath:
                    GrowingPrintView(
                        image: activity.printImage,
                        progress: activity.printProgress,
                        color: stateColor,
                        size: 24,
                        cornerRadius: 6,
                        showsLayerLine: false,
                        desaturated: activity.isDesaturated,
                        ended: activity.hasEnded
                    )
                case .spool:
                    SpoolView(progress: activity.printProgress, color: stateColor, size: 26, onIsland: true,
                              detailed: false, rimLineWidth: 5, hubLineWidth: 3.5)
                case .classic:
                    IslandWidthAdaptiveView {
                        ClassicIslandCompactLeadingView(activity: activity)
                    } limited: {
                        Image("mr_logo")
                            .resizable()
                            .scaledToFit()
                    }
                }
            } compactTrailing: {
                if style == .classic {
                    IslandWidthAdaptiveView {
                        PrintStatusIndicatorView(activity: activity, widthHeight: 15, progressLineWidth: 2.5)
                            .scaledToFit()
                            .padding(.horizontal, 2.0)
                    } limited: {
                        PrintStatusIndicatorView(activity: activity, widthHeight: 15, progressLineWidth: 2.5)
                    }
                } else {
                    IslandWidthAdaptiveView {
                        if let symbol = activity.stateSymbol {
                            Image(systemName: symbol)
                                .fontWeight(.semibold)
                                .foregroundStyle(stateColor)
                        } else if let eta = activity.etaDate, shouldShowAsTimer(eta, delta: 1) {
                            // Workaround because .timer is broken and takes up to much space...
                            Text("00:00")
                                .hidden()
                                .overlay(alignment: .leading) {
                                    DateTimerView(date: eta)
                                }
                                .foregroundStyle(stateColor)
                        } else {
                            PrintPercentText(progress: activity.printProgress)
                                .fontWeight(.semibold)
                                .foregroundStyle(stateColor)
                        }
                    } limited: {
                        PrintStatusIndicatorView(activity: activity, widthHeight: 15, progressLineWidth: 2.5)
                    }
                }
            } minimal: {
                switch style {
                case .toolpath:
                    ToolpathView(
                        progress: activity.printProgress,
                        color: stateColor,
                        shape: ToolpathShape(topInset: 3, bottomInset: 3, sideInset: 3, step: 6),
                        lineWidth: 3.5,
                        showsNozzle: false,
                        ended: activity.hasEnded,
                        dotColor: dotColor(dark: true),
                        endMarkRadius: nil
                    )
                    .frame(width: 24, height: 24)
                case .spool:
                    SpoolView(progress: activity.printProgress, color: stateColor, size: 24, onIsland: true,
                              detailed: false, rimLineWidth: 5, hubLineWidth: 3.5)
                case .classic:
                    PrintStatusIndicatorView(activity: activity, widthHeight: 15, progressLineWidth: 2.5)
                        .scaledToFit()
                        .padding(.horizontal, 2.0)
                }
            }
            .keylineTint(colorWithRGBA(activity.printerColorDark))
            .widgetURL(activity.openPrinterURL)
        }
        
        if #available(iOS 18.0, *) {
            //TODO: The liveAc primary OperationLockScreenView needs to have multiple options
            return liveAc.supplementalActivityFamilies([.small])
        }
        
        return liveAc
    }
}

/// iOS 27+: in landscape the compact Dynamic Island is limited in width. The [limited] content is centered there,
/// text heavy content should be replaced by icons. Portrait and older versions always use [regular].
struct IslandWidthAdaptiveView<Regular: View, Limited: View>: View {
    @ViewBuilder let regular: () -> Regular
    @ViewBuilder let limited: () -> Limited

    var body: some View {
        if #available(iOS 27.0, *) {
            LimitedWidthAwareView(regular: regular, limited: limited)
        } else {
            regular()
        }
    }
}

@available(iOS 27.0, *)
private struct LimitedWidthAwareView<Regular: View, Limited: View>: View {
    @Environment(\.isDynamicIslandLimitedInWidth) private var isDynamicIslandLimitedInWidth

    let regular: () -> Regular
    let limited: () -> Limited

    var body: some View {
        if isDynamicIslandLimitedInWidth {
            limited()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            regular()
        }
    }
}

extension PrintActivity {
    init(_ context: ActivityViewContext<LiveActivitiesAppAttributes>) {
        self.init(attributes: context.attributes, state: context.state, isStale: context.isStale)
    }
}

extension LiveActivitiesAppAttributes {
    static var previewAttributes: LiveActivitiesAppAttributes {
        LiveActivitiesAppAttributes(
            machineUUID: "preview",
            machineName: "Prusa MK3S+",
            colorLight: 0xFF0FF0FF,
            colorDark: 0xFFFF0000,
            etaLabel: "ETA",
            remainingLabel: "Time Remaining",
            stateLabels: ["printing": "Printing", "complete": "Complete", "paused": "Paused", "error": "Error", "cancelled": "Cancelled", "stale": "Not up to date"]
        )
    }
}

extension LiveActivitiesAppAttributes.ContentState {
    
    static var missingEta: Self {
        .init(
            progress: 0.00,
            eta: nil,
            printState: "printing",
            file: "benchy.gcode"
        )
    }
    
    static var printingShortEta: Self {
        .init(
            progress: 0.45,
            eta: Int(Date().addingTimeInterval(3600).timeIntervalSince1970),
            printState: "printing",
            file: "benchy.gcode"
        )
    }
    
    /// Stores the preview asset where the app would store the downloaded thumbnail
    static var printingWithThumbnail: Self {
        let file = "Mobileraker_Logo.gcode"
        if let png = UIImage(named: "preview_thumbnail")?.pngData(),
           let directory = LiveActivityThumbnail.directory(machineUUID: "preview"),
           let url = LiveActivityThumbnail.url(machineUUID: "preview", fileName: file) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? png.write(to: url, options: .atomic)
        }
        return .init(
            progress: 0.62,
            eta: Int(Date().addingTimeInterval(3600*2).timeIntervalSince1970),
            printState: "printing",
            file: file
        )
    }
    
    static var printingLongEta: Self {
        .init(
            progress: 0.45,
            eta: Int(Date().addingTimeInterval(3600*2).timeIntervalSince1970),
            printState: "printing",
            file: "benchy.gcode"
        )
    }
    
    static var printingNextDayEta: Self {
        .init(
            progress: 0.45,
            eta: Int(Date().addingTimeInterval(3600*24).timeIntervalSince1970),
            printState: "printing",
            file: "benchy.gcode"
        )
    }
    
    static var paused: Self {
        .init(
            progress: 0.45,
            eta: Int(Date().addingTimeInterval(3600).timeIntervalSince1970),
            printState: "paused",
            file: printingWithThumbnail.file
        )
    }

    static var cancelled: Self {
        .init(
            progress: 0.45,
            eta: nil,
            printState: "cancelled",
            file: printingWithThumbnail.file
        )
    }
    
    static var error: Self {
        .init(
            progress: 0.45,
            eta: Int(Date().addingTimeInterval(3600).timeIntervalSince1970),
            printState: "error",
            file: printingWithThumbnail.file
        )
    }
    
    static var complete: Self {
        .init(
            progress: 1,
            eta: 2,
            printState: "complete",
            file: printingWithThumbnail.file
        )
    }
}


@available(iOS 18.0, *)
#Preview(
    "Toolpath: Content",
    as: .content,
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .toolpath)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.missingEta
    LiveActivitiesAppAttributes.ContentState.printingShortEta
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.printingLongEta
    LiveActivitiesAppAttributes.ContentState.printingNextDayEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.cancelled
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Toolpath: Island expanded",
    as: .dynamicIsland(.expanded),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .toolpath)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.missingEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.cancelled
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Toolpath: Island compact",
    as: .dynamicIsland(.compact),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .toolpath)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.printingShortEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Toolpath: Island minimal",
    as: .dynamicIsland(.minimal),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .toolpath)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Spool: Content",
    as: .content,
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .spool)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.missingEta
    LiveActivitiesAppAttributes.ContentState.printingShortEta
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.printingLongEta
    LiveActivitiesAppAttributes.ContentState.printingNextDayEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.cancelled
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Spool: Island expanded",
    as: .dynamicIsland(.expanded),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .spool)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.missingEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.cancelled
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Spool: Island compact",
    as: .dynamicIsland(.compact),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .spool)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.printingShortEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Spool: Island minimal",
    as: .dynamicIsland(.minimal),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .spool)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Classic: Content",
    as: .content,
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .classic)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.missingEta
    LiveActivitiesAppAttributes.ContentState.printingShortEta
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.printingLongEta
    LiveActivitiesAppAttributes.ContentState.printingNextDayEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.cancelled
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Classic: Island expanded",
    as: .dynamicIsland(.expanded),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .classic)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.missingEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.cancelled
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Classic: Island compact",
    as: .dynamicIsland(.compact),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .classic)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.printingShortEta
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.complete
}

@available(iOS 18.0, *)
#Preview(
    "Classic: Island minimal",
    as: .dynamicIsland(.minimal),
    using: LiveActivitiesAppAttributes.previewAttributes
) {
    PrintingLiveActivity(style: .classic)
} contentStates: {
    LiveActivitiesAppAttributes.ContentState.printingWithThumbnail
    LiveActivitiesAppAttributes.ContentState.paused
    LiveActivitiesAppAttributes.ContentState.error
    LiveActivitiesAppAttributes.ContentState.complete
}
