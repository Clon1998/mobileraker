//
//  ClassicStyleViews.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 12.12.26.
//

import SwiftUI
import WidgetKit

/// The design before the redesign, for users who prefer it.
/// Only prints that ended early (cancelled or failed) look like in the other styles:
/// the picture with the state's badge, and the progress bar stops at a mark with the rest dotted.

/// Progress bar of the classic style
@available(iOS 16.1, *)
struct ClassicProgressBar: View {
    let activity: PrintActivity
    let color: Color
    var dark = true

    var body: some View {
        if activity.hasEnded {
            EndedProgressBar(progress: activity.printProgress, color: color, dotColor: dotColor(dark: dark))
        } else {
            ProgressView(value: activity.printProgress)
                .tint(color)
        }
    }
}

/// A straight bar up to where the print stopped, the rest dotted
@available(iOS 16.1, *)
struct EndedProgressBar: View {
    let progress: Double
    let color: Color
    let dotColor: Color
    var lineWidth: CGFloat = 4
    var endMarkRadius: CGFloat = 4

    var body: some View {
        let progress = min(max(progress, 0), 1)

        GeometryReader { geometry in
            let midY = geometry.size.height / 2
            // Keeps the mark inside the bar's bounds
            let endX = endMarkRadius + (geometry.size.width - endMarkRadius * 2) * progress

            Path { path in
                path.move(to: CGPoint(x: endX, y: midY))
                path.addLine(to: CGPoint(x: geometry.size.width, y: midY))
            }
            .stroke(dotColor, style: StrokeStyle(lineWidth: lineWidth * 0.6, lineCap: .round, dash: [0.1, lineWidth * 1.4]))

            Capsule()
                .fill(color)
                .frame(width: endX, height: lineWidth)
                .position(x: endX / 2, y: midY)

            // The cut-out shows the background around the mark, whatever it is (glass, island, dark card)
            Circle()
                .frame(width: endMarkRadius * 2 + 2.5, height: endMarkRadius * 2 + 2.5)
                .blendMode(.destinationOut)
                .position(x: endX, y: midY)
            Circle()
                .stroke(color, lineWidth: 2)
                .frame(width: endMarkRadius * 2, height: endMarkRadius * 2)
                .position(x: endX, y: midY)
        }
        .frame(height: endMarkRadius * 2 + 3)
        .compositingGroup()
    }
}

/// The picture of a print that ended early, greyed out, with the state's badge
@available(iOS 16.1, *)
struct ClassicEndedPicture: View {
    let activity: PrintActivity
    let image: UIImage
    let color: Color
    var size: CGFloat = 56
    var dark = true

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .grayscale(activity.isGreyedOut ? 1 : 0)
            .opacity(0.75)
            .frame(maxWidth: size, maxHeight: size)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if let symbol = activity.stateSymbol {
                    PrintStateBadge(symbol: symbol, color: color, size: 20, dark: dark)
                        .offset(x: 5, y: 5)
                }
            }
            .padding([.trailing, .bottom], 5)
    }
}

/// Lock screen, classic style
@available(iOS 16.1, *)
struct ClassicPrintLockScreenView: View {
    let activity: PrintActivity

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        // Semantic colors adapt to the glass platter, the fixed dark ones match the old dark background
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let stateColor = activity.stateColor(dark: dark)

        VStack(alignment: .leading, spacing: 8.0) {
            if activity.isPrinting {
                HStack {
                    VStack(alignment: .leading) {
                        PrintJobEtaView(etaDate: activity.etaDate)
                            .font(.title)
                            .fontWeight(.medium)
                            .foregroundStyle(labelColor)
                            .minimumScaleFactor(0.8)
                            .opacity(activity.isOutdated ? 0.5 : 1)
                        Text(activity.fileName)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(secondaryLabel)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .minimumScaleFactor(0.8)
                    }
                    if let thumbnail = activity.thumbnail {
                        Spacer(minLength: 8)
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 56, maxHeight: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            } else {
                HStack {
                    Text(activity.fileName)
                        .font(.subheadline)
                        .foregroundStyle(labelColor)
                        .fontWeight(.bold)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.8)
                    if activity.hasEnded, let thumbnail = activity.thumbnail {
                        Spacer(minLength: 8)
                        ClassicEndedPicture(activity: activity, image: thumbnail, color: stateColor, dark: dark)
                    }
                }
            }
            ClassicProgressBar(activity: activity, color: stateColor, dark: dark)
                .opacity(activity.isOutdated ? 0.5 : 1)
            HStack {
                Text(activity.printerName)
                Spacer()
                if activity.isOutdated {
                    Text(activity.outdatedLabel)
                } else if !activity.isPrinting {
                    Text(activity.printerStateLabel)
                        .foregroundStyle(stateColor)
                        .fontWeight(.bold)
                } else if let eta = activity.etaDate, shouldShowAsTimer(eta) {
                    DateDisplayView(date: eta)
                } else {
                    PrintPercentText(progress: activity.printProgress)
                }
            }
            .font(.caption)
            .foregroundStyle(secondaryLabel)
            .fontWeight(.light)
        }
    }
}

/// Apple Watch and CarPlay, classic style
@available(iOS 16.1, *)
struct SmallClassicPrintLockScreenView: View {
    let activity: PrintActivity

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let stateColor = activity.stateColor(dark: dark)

        ZStack(alignment: .trailing) {
            Image("mr_logo")
                .resizable()
                .scaledToFill()
                .offset(x: 70)
                .opacity(0.3)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    if !activity.isPrinting {
                        Image(systemName: activity.classicStateIcon)
                            .font(.title3)
                            .foregroundStyle(stateColor)
                    }
                    Text(activity.printerName)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .font(.caption2)
                        .foregroundStyle(secondaryLabel)
                        .fontWeight(.regular)
                }

                if activity.isPrinting {
                    HStack {
                        Image(systemName: "clock")
                            .font(.headline)
                        PrintJobEtaView(etaDate: activity.etaDate, delta: 1)
                            .font(.title3)
                            .monospacedDigit()
                    }
                } else {
                    Text(activity.printerStateLabel)
                        .font(.title3)
                        .foregroundStyle(stateColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if activity.isPrinting || activity.hasEnded {
                    ClassicProgressBar(activity: activity, color: stateColor, dark: dark)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(activity.isOutdated ? 0.5 : 1)
    }
}

/// The bottom of the expanded Dynamic Island, classic style
@available(iOS 16.1, *)
struct ClassicIslandExpandedView: View {
    let activity: PrintActivity

    var body: some View {
        VStack(alignment: .leading) {
            Text(activity.fileName)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if activity.isPrinting {
                HStack(alignment: .center) {
                    Text(shouldShowAsTimer(activity.etaDate) ? activity.remainingLabel : activity.etaLabel)
                    Spacer()
                    PrintJobEtaView(etaDate: activity.etaDate)
                        .multilineTextAlignment(.trailing)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .font(.title2)
                .fontWeight(.light)
            } else if activity.hasEnded {
                EndedProgressBar(progress: activity.printProgress, color: activity.stateColor(dark: true), dotColor: dotColor(dark: true))
                    .padding(.top, 4)
            }
        }
    }
}

/// The compact leading Dynamic Island, classic style: a timer when the print is about to finish, else the logo
@available(iOS 16.1, *)
struct ClassicIslandCompactLeadingView: View {
    let activity: PrintActivity

    var body: some View {
        if activity.isRunning, let eta = activity.etaDate, shouldShowAsTimer(eta, delta: 1) {
            // Workaround because .timer is broken and takes up to much space...
            Text("00:00")
                .hidden()
                .overlay(alignment: .leading) {
                    DateTimerView(date: eta)
                }
        } else {
            Image("mr_logo")
                .resizable()
                .scaledToFit()
        }
    }
}

@available(iOS 16.1, *)
extension PrintActivity {
    /// The state's icon in the classic style
    var classicStateIcon: String {
        switch printerState {
        case "complete": return "checkmark.circle.fill"
        case "paused": return "pause.circle.fill"
        case "error": return "exclamationmark.triangle.fill"
        case "cancelled": return "xmark.circle.fill"
        default: return "printer.fill"
        }
    }
}
