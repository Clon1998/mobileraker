//
//  SmallPrintLockScreenView.swift
//  Runner
//
//  Created by Patrick Schmidt on 28.02.25.
//


import WidgetKit
import SwiftUI
import Foundation

/// Apple Watch and CarPlay
@available(iOS 16.1, *)
struct SmallPrintLockScreenView: View {
    let activity: PrintActivity

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let stateColor = activity.stateColor(dark: dark)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                GrowingPrintView(
                    image: activity.printImage,
                    progress: activity.printProgress,
                    color: stateColor,
                    size: 44,
                    cornerRadius: 11,
                    desaturated: activity.isDesaturated,
                    ended: activity.hasEnded,
                    dark: dark
                )

                VStack(alignment: .leading, spacing: 0) {
                    Text(activity.printerName)
                        .font(.caption2)
                        .foregroundStyle(secondaryLabel)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        if let symbol = activity.stateSymbol {
                            Image(systemName: symbol)
                                .font(.headline)
                        }
                        PrintHeadlineView(activity: activity, timerDelta: 1)
                    }
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(activity.isPrinting && !activity.isOutdated ? labelColor : stateColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
            }

            ToolpathView(
                progress: activity.printProgress,
                color: stateColor,
                trackColor: dark ? .white.opacity(0.2) : .black.opacity(0.15),
                shape: ToolpathShape(topInset: 3, bottomInset: 3, sideInset: 3, step: 8),
                lineWidth: 4,
                showsNozzle: false,
                ended: activity.hasEnded,
                dotColor: dotColor(dark: dark),
                endMarkRadius: 3.5
            )
            .frame(height: 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // As a background the logo takes no part in the layout. In a ZStack its 150 pt frame made the view taller
        // than the small slot on CarPlay and the Watch, which then cut off the top row.
        .background(alignment: .topTrailing) {
            Image("mr_logo")
                .resizable()
                .scaledToFit()
                .frame(width: 150, height: 150)
                .offset(x: 62, y: -34)
                .opacity(0.22)
        }
    }
}
