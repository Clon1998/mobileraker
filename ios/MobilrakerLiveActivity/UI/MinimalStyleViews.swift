//
//  MinimalStyleViews.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 11.12.26.
//

import SwiftUI
import WidgetKit

/// The picture of the print on a tile
@available(iOS 16.1, *)
struct PrintPictureTile: View {
    let activity: PrintActivity
    let size: CGFloat
    let cornerRadius: CGFloat
    var dark = true

    var body: some View {
        activity.printImage
            .resizable()
            .scaledToFit()
            .grayscale(activity.isGreyedOut ? 1 : 0)
            .frame(width: size, height: size)
            .background(dark ? colorWithRGBA(0xFF2C2C2F) : colorWithRGBA(0xFFF0F0F3))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// A plain progress bar, hidden for prints that ended early
@available(iOS 16.1, *)
struct PrintProgressBar: View {
    let activity: PrintActivity
    let color: Color
    var height: CGFloat = 4
    var dark = true

    var body: some View {
        if !activity.hasEnded {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(dark ? colorWithRGBA(0xFF3A3A3D) : colorWithRGBA(0xFFE3E3E8))
                    Capsule().fill(color)
                        .frame(width: geometry.size.width * min(max(activity.printProgress, 0), 1))
                }
            }
            .frame(height: height)
        }
    }
}

/// Lock screen, minimal style
@available(iOS 16.1, *)
struct MinimalPrintLockScreenView: View {
    let activity: PrintActivity

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let stateColor = activity.stateColor(dark: dark)

        HStack(spacing: 14) {
            PrintPictureTile(activity: activity, size: 56, cornerRadius: 12, dark: dark)

            VStack(alignment: .leading, spacing: 8) {
                PrintInfoColumn(
                    activity: activity,
                    stateColor: stateColor,
                    labelColor: labelColor,
                    secondaryLabel: secondaryLabel,
                    headlineSize: 28
                )
                PrintProgressBar(activity: activity, color: stateColor, dark: dark)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// Apple Watch and CarPlay, minimal style
@available(iOS 16.1, *)
struct SmallMinimalPrintLockScreenView: View {
    let activity: PrintActivity

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let stateColor = activity.stateColor(dark: dark)

        HStack(spacing: 10) {
            PrintPictureTile(activity: activity, size: 40, cornerRadius: 10, dark: dark)

            VStack(alignment: .leading, spacing: 0) {
                Text(activity.printerName)
                    .font(.caption2)
                    .foregroundStyle(secondaryLabel)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    PrintHeadlineView(activity: activity, timerDelta: 1)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(activity.headlineIsNeutral ? labelColor : stateColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if activity.showsPercentBesideHeadline {
                        PrintPercentText(progress: activity.printProgress)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(activity.isPrinting ? stateColor : secondaryLabel)
                    }
                }
                Text(activity.fileName)
                    .font(.system(size: 11))
                    .foregroundStyle(secondaryLabel)
                    .lineLimit(1)
                    .truncationMode(.middle)
                PrintProgressBar(activity: activity, color: stateColor, height: 3, dark: dark)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The bottom of the expanded Dynamic Island, minimal style
@available(iOS 16.1, *)
struct MinimalIslandExpandedView: View {
    let activity: PrintActivity

    var body: some View {
        HStack(spacing: 14) {
            PrintPictureTile(activity: activity, size: 56, cornerRadius: 14)
            VStack(alignment: .leading, spacing: 8) {
                IslandHeadlineColumn(activity: activity, headlineSize: 26)
                PrintProgressBar(activity: activity, color: activity.stateColor(dark: true))
            }
        }
    }
}

/// The minimal Dynamic Island, minimal style: the percentage, or the state's symbol
@available(iOS 16.1, *)
struct MinimalIslandMinimalView: View {
    let activity: PrintActivity

    var body: some View {
        Group {
            if let symbol = activity.stateSymbol {
                Image(systemName: symbol)
            } else {
                Text("\(Int((activity.printProgress * 100).rounded(.down)))")
                    .monospacedDigit()
            }
        }
        .font(.system(size: 13, weight: .bold))
        .foregroundStyle(activity.stateColor(dark: true))
    }
}
