//
//  StandardPrintLockScreenView.swift
//  Runner
//
//  Created by Patrick Schmidt on 28.02.25.
//

import SwiftUI
import WidgetKit
import Foundation

struct StandardPrintLockScreenView: View {
    let activityContext: ActivityViewContext<LiveActivitiesAppAttributes>

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // Before the glass platter (iOS 26) the background is always dark
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let stateColor = activityContext.stateColor(dark: dark)

        VStack(spacing: 6) {
            HStack(spacing: 14) {
                GrowingPrintView(
                    image: activityContext.printImage,
                    progress: activityContext.printProgress,
                    color: stateColor,
                    size: 72,
                    desaturated: activityContext.isDesaturated,
                    dark: dark
                )
                .overlay(alignment: .bottomTrailing) {
                    if let symbol = activityContext.stateSymbol {
                        PrintStateBadge(symbol: symbol, color: stateColor, dark: dark)
                            .offset(x: 6, y: 6)
                    }
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 10) {
                        Text(activityContext.printerName)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        PrintSideInfoView(activityContext: activityContext)
                    }
                    .font(.footnote)
                    .foregroundStyle(secondaryLabel)

                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        PrintHeadlineView(activityContext: activityContext)
                            .font(.system(size: 31, weight: .semibold))
                            .foregroundStyle(activityContext.isPrinting && !activityContext.isOutdated ? labelColor : stateColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        if activityContext.showsPercentBesideHeadline {
                            PrintPercentText(progress: activityContext.printProgress)
                                .font(.headline)
                                .foregroundStyle(activityContext.isPrinting ? stateColor : secondaryLabel)
                        }
                    }

                    Text(activityContext.fileName)
                        .font(.footnote)
                        .foregroundStyle(secondaryLabel)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            ToolpathView(
                progress: activityContext.printProgress,
                color: stateColor,
                trackColor: dark ? .white.opacity(0.2) : .black.opacity(0.15),
                showsNozzle: activityContext.showsNozzle,
                nozzleColor: activityContext.isPrinting && !activityContext.isOutdated ? labelColor : stateColor,
                nozzleLifted: activityContext.printerState == "error"
            )
            .frame(height: 40)
        }
    }
}

/// While printing the remaining time (or the end, if that is far away), else the state.
struct PrintHeadlineView: View {
    let activityContext: ActivityViewContext<LiveActivitiesAppAttributes>
    var timerDelta: Int = 3

    var body: some View {
        Group {
            if activityContext.isPrinting || activityContext.isOutdated {
                if let eta = activityContext.etaDate {
                    PrintJobEtaView(etaDate: eta, delta: timerDelta)
                } else {
                    PrintPercentText(progress: activityContext.printProgress)
                }
            } else {
                Text(activityContext.printerStateLabel)
            }
        }
        .monospacedDigit()
    }
}

/// The end of the print beside the remaining time, or a hint that the shown data is outdated.
struct PrintSideInfoView: View {
    let activityContext: ActivityViewContext<LiveActivitiesAppAttributes>

    var body: some View {
        if activityContext.isOutdated {
            Text(activityContext.outdatedLabel)
                .lineLimit(1)
        } else if activityContext.isPrinting, let eta = activityContext.etaDate {
            if shouldShowAsTimer(eta) {
                HStack(spacing: 4) {
                    Text(activityContext.etaLabel)
                    DateDisplayView(date: eta)
                }
                .lineLimit(1)
            } else {
                // The headline already shows the end
                Text(activityContext.etaLabel)
            }
        }
    }
}

struct PrintPercentText: View {
    let progress: Double

    var body: some View {
        Text(progress, format: .percent.precision(.fractionLength(0)))
            .monospacedDigit()
    }
}

extension ActivityViewContext where Attributes == LiveActivitiesAppAttributes {
    /// The headline shows the time, so the percentage goes beside it
    var showsPercentBesideHeadline: Bool {
        let headlineIsPercent = (isPrinting || isOutdated) && etaDate == nil
        return !headlineIsPercent && printerState != "complete" && printerState != "standby"
    }

    var showsNozzle: Bool {
        printerState != "complete" && printerState != "cancelled" && printerState != "standby"
    }
}
