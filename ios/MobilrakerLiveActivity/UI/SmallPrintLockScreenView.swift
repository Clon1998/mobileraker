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
struct SmallPrintLockScreenView: View {
    let activityContext: ActivityViewContext<LiveActivitiesAppAttributes>

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let stateColor = activityContext.stateColor(dark: dark)

        ZStack(alignment: .topTrailing) {
            Image("mr_logo")
                .resizable()
                .scaledToFit()
                .frame(width: 150, height: 150)
                .offset(x: 62, y: -34)
                .opacity(0.22)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    GrowingPrintView(
                        image: activityContext.printImage,
                        progress: activityContext.printProgress,
                        color: stateColor,
                        size: 44,
                        cornerRadius: 11,
                        desaturated: activityContext.isDesaturated,
                        ended: activityContext.hasEnded,
                        dark: dark
                    )

                    VStack(alignment: .leading, spacing: 0) {
                        Text(activityContext.printerName)
                            .font(.caption2)
                            .foregroundStyle(secondaryLabel)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            if let symbol = activityContext.stateSymbol {
                                Image(systemName: symbol)
                                    .font(.headline)
                            }
                            PrintHeadlineView(activityContext: activityContext, timerDelta: 1)
                        }
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundStyle(activityContext.isPrinting && !activityContext.isOutdated ? labelColor : stateColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    }
                }

                ToolpathView(
                    progress: activityContext.printProgress,
                    color: stateColor,
                    trackColor: dark ? .white.opacity(0.2) : .black.opacity(0.15),
                    shape: ToolpathShape(topInset: 3, bottomInset: 3, sideInset: 3, step: 8),
                    lineWidth: 4,
                    showsNozzle: false,
                    ended: activityContext.hasEnded,
                    dotColor: dotColor(dark: dark),
                    endMarkRadius: 3.5
                )
                .frame(height: 18)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .clipped()
    }
}
