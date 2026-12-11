//
//  StandardPrintLockScreenView.swift
//  Runner
//
//  Created by Patrick Schmidt on 28.02.25.
//

import SwiftUI
import WidgetKit
import Foundation

@available(iOS 16.1, *)
struct StandardPrintLockScreenView: View {
    let activity: PrintActivity

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // Before the glass platter (iOS 26) the background is always dark
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let stateColor = activity.stateColor(dark: dark)

        VStack(spacing: 6) {
            HStack(spacing: 14) {
                GrowingPrintView(
                    image: activity.printImage,
                    progress: activity.printProgress,
                    color: stateColor,
                    size: 72,
                    desaturated: activity.isDesaturated,
                    ended: activity.hasEnded,
                    dark: dark
                )
                .overlay(alignment: .bottomTrailing) {
                    if let symbol = activity.stateSymbol {
                        PrintStateBadge(symbol: symbol, color: stateColor, dark: dark)
                            .offset(x: 6, y: 6)
                    }
                }

                PrintInfoColumn(
                    activity: activity,
                    stateColor: stateColor,
                    labelColor: labelColor,
                    secondaryLabel: secondaryLabel
                )
            }

            ToolpathView(
                progress: activity.printProgress,
                color: stateColor,
                trackColor: dark ? .white.opacity(0.2) : .black.opacity(0.15),
                showsNozzle: activity.showsNozzle,
                nozzleColor: activity.headlineIsNeutral ? labelColor : stateColor,
                ended: activity.hasEnded,
                dotColor: dotColor(dark: dark)
            )
            .frame(height: 40)
        }
    }
}

/// The bottom of the expanded Dynamic Island, toolpath style
@available(iOS 16.1, *)
struct ToolpathIslandExpandedView: View {
    let activity: PrintActivity

    var body: some View {
        let stateColor = activity.stateColor(dark: true)

        VStack(spacing: 4) {
            HStack(spacing: 12) {
                GrowingPrintView(
                    image: activity.printImage,
                    progress: activity.printProgress,
                    color: stateColor,
                    size: 52,
                    cornerRadius: 13,
                    desaturated: activity.isDesaturated,
                    ended: activity.hasEnded
                )
                IslandHeadlineColumn(activity: activity)
            }
            ToolpathView(
                progress: activity.printProgress,
                color: stateColor,
                showsNozzle: activity.showsNozzle,
                nozzleColor: activity.headlineIsNeutral ? .white : stateColor,
                ended: activity.hasEnded,
                dotColor: dotColor(dark: true)
            )
            .frame(height: 38)
        }
    }
}

/// Printer, remaining time or state, percentage and file, beside the picture of the print
@available(iOS 16.1, *)
struct PrintInfoColumn: View {
    let activity: PrintActivity
    let stateColor: Color
    let labelColor: Color
    let secondaryLabel: Color
    var headlineSize: CGFloat = 31

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 10) {
                Text(activity.printerName)
                    .lineLimit(1)
                Spacer(minLength: 0)
                PrintSideInfoView(activity: activity)
            }
            .font(.footnote)
            .foregroundStyle(secondaryLabel)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                PrintHeadlineView(activity: activity)
                    .font(.system(size: headlineSize, weight: .semibold))
                    .foregroundStyle(activity.headlineIsNeutral ? labelColor : stateColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if activity.showsPercentBesideHeadline {
                    PrintPercentText(progress: activity.printProgress)
                        .font(.headline)
                        .foregroundStyle(activity.isPrinting ? stateColor : secondaryLabel)
                }
            }

            Text(activity.fileName)
                .font(.footnote)
                .foregroundStyle(secondaryLabel)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

/// While printing the remaining time (or the end, if that is far away), else the state.
@available(iOS 16.1, *)
struct PrintHeadlineView: View {
    let activity: PrintActivity
    var timerDelta: Int = 3

    var body: some View {
        Group {
            if activity.isPrinting || activity.isOutdated {
                if let eta = activity.etaDate {
                    PrintJobEtaView(etaDate: eta, delta: timerDelta)
                } else {
                    PrintPercentText(progress: activity.printProgress)
                }
            } else {
                Text(activity.printerStateLabel)
            }
        }
        .monospacedDigit()
    }
}

/// The end of the print beside the remaining time, or a hint that the shown data is outdated.
@available(iOS 16.1, *)
struct PrintSideInfoView: View {
    let activity: PrintActivity

    var body: some View {
        if activity.isOutdated {
            Text(activity.outdatedLabel)
                .lineLimit(1)
        } else if activity.isPrinting, let eta = activity.etaDate {
            if shouldShowAsTimer(eta) {
                HStack(spacing: 4) {
                    Text(activity.etaLabel)
                    DateDisplayView(date: eta)
                }
                .lineLimit(1)
            } else {
                // The headline already shows the end
                Text(activity.etaLabel)
            }
        }
    }
}

@available(iOS 16.1, *)
struct PrintPercentText: View {
    let progress: Double

    var body: some View {
        Text(progress, format: .percent.precision(.fractionLength(0)))
            .monospacedDigit()
    }
}

@available(iOS 16.1, *)
extension PrintActivity {
    /// The headline shows the time, so the percentage goes beside it
    var showsPercentBesideHeadline: Bool {
        let headlineIsPercent = (isPrinting || isOutdated) && etaDate == nil
        return isRunning && !headlineIsPercent
    }

    var showsNozzle: Bool {
        isRunning
    }

    /// While printing the headline is in the label color, else in the state's
    var headlineIsNeutral: Bool {
        isPrinting && !isOutdated
    }

    /// Cancelled or not up to date: the colors of the print would suggest it is going on
    var isGreyedOut: Bool {
        isDesaturated && printerState != "error"
    }
}
