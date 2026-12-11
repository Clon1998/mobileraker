//
//  SpoolStyleViews.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 11.12.26.
//

import SwiftUI
import WidgetKit

/// A filament spool in the state color, its filament gets less with the progress. Designed for 72x72.
@available(iOS 16.1, *)
struct SpoolView: View {
    let progress: Double
    let color: Color
    let size: CGFloat
    var dark = true
    /// The Dynamic Island is always black, with its own greys
    var onIsland = false
    /// The inner lip and the windings, too small to see in the island's compact views
    var detailed = true
    var rimLineWidth: CGFloat = 3
    var hubLineWidth: CGFloat = 2.1

    /// Radius of the filament on the spool, in the 72x72 design
    static func filamentRadius(_ progress: Double) -> CGFloat {
        14 + 16 * (1 - min(max(progress, 0), 1))
    }

    var body: some View {
        let scale = size / 72
        let rimFill = onIsland ? colorWithRGBA(0xFF222225) : (dark ? colorWithRGBA(0xFF2C2C2F) : colorWithRGBA(0xFFF0F0F3))
        let rimStroke = onIsland ? colorWithRGBA(0xFF636366) : (dark ? colorWithRGBA(0xFF48484C) : colorWithRGBA(0xFFD4D4DA))
        let hub = onIsland ? colorWithRGBA(0xFF8E8E93) : mutedColor(dark: dark)
        let filament = Self.filamentRadius(progress)

        ZStack {
            circle(68, scale).fill(rimFill)
            circle(68, scale).stroke(rimStroke, lineWidth: rimLineWidth * scale)
            if detailed {
                circle(61, scale).stroke(rimStroke, lineWidth: 1.5 * scale)
            }
            circle(filament * 2, scale).fill(color)
            if detailed {
                ForEach(Array(stride(from: CGFloat(16.5), to: filament - 1, by: 3)), id: \.self) { radius in
                    circle(radius * 2, scale).stroke(Color.black.opacity(0.22), lineWidth: 1)
                }
            }
            circle(26, scale).fill(hub)
            // Cut-outs, the background shows through them
            circle(26, scale).stroke(lineWidth: hubLineWidth * scale).blendMode(.destinationOut)
            circle(5.2, scale).blendMode(.destinationOut)
            ForEach([-90.0, 30.0, 150.0], id: \.self) { angle in
                let radians = angle * .pi / 180
                circle(6, scale)
                    .offset(x: 7.5 * cos(radians) * scale, y: 7.5 * sin(radians) * scale)
                    .blendMode(.destinationOut)
            }
        }
        .frame(width: size, height: size)
        .compositingGroup()
    }

    private func circle(_ diameter: CGFloat, _ scale: CGFloat) -> some Shape {
        Circle().size(width: diameter * scale, height: diameter * scale)
            .offset(x: (size - diameter * scale) / 2, y: (size - diameter * scale) / 2)
    }
}

/// The filament leaving the spool: down, then to the right as far as the print got. The rest is dotted.
/// Lies over the whole content, so it can start at the spool.
@available(iOS 16.1, *)
struct FilamentStrandView: View {
    let progress: Double
    let color: Color
    /// Center and size of the spool, in the coordinates of this view
    let spoolCenter: CGPoint
    let spoolSize: CGFloat
    /// The height of the horizontal part
    let lineY: CGFloat
    var cornerRadius: CGFloat = 8
    var endInset: CGFloat = 7
    var lineWidth: CGFloat = 3
    var headRadius: CGFloat = 4
    var dotSpacing: CGFloat = 6
    var trackColor: Color = .gray
    var showsHead = true
    var headColor: Color = .white
    /// Cancelled or failed: the head becomes a ring where it stopped
    var ended = false

    var body: some View {
        GeometryReader { geometry in
            let progress = min(max(progress, 0), 1)
            let startY = spoolCenter.y + SpoolView.filamentRadius(progress) * spoolSize / 72
            let startX = spoolCenter.x
            let x0 = startX + cornerRadius + 4
            let x1 = geometry.size.width - endInset
            let head = CGPoint(x: x0 + (x1 - x0) * progress, y: lineY)

            ZStack {
                if progress < 1 && x1 - head.x > 8 {
                    Path { path in
                        path.move(to: CGPoint(x: head.x + 8, y: lineY))
                        path.addLine(to: CGPoint(x: x1, y: lineY))
                    }
                    .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth * 0.83, lineCap: .round, dash: [0.1, dotSpacing]))
                }

                Path { path in
                    path.move(to: CGPoint(x: startX, y: startY))
                    path.addLine(to: CGPoint(x: startX, y: lineY - cornerRadius))
                    path.addQuadCurve(to: CGPoint(x: startX + cornerRadius, y: lineY), control: CGPoint(x: startX, y: lineY))
                    path.addLine(to: head)
                }
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))

                if ended {
                    Circle()
                        .frame(width: headRadius * 2 + 2.5, height: headRadius * 2 + 2.5)
                        .blendMode(.destinationOut)
                        .position(head)
                    Circle()
                        .stroke(color, lineWidth: 2.5)
                        .frame(width: headRadius * 2, height: headRadius * 2)
                        .position(head)
                } else if showsHead {
                    Circle()
                        .frame(width: headRadius * 2 + 2, height: headRadius * 2 + 2)
                        .blendMode(.destinationOut)
                        .position(head)
                    Circle()
                        .fill(headColor)
                        .frame(width: headRadius * 2, height: headRadius * 2)
                        .position(head)
                }
            }
            .compositingGroup()
        }
    }
}

/// The picture of the print, large and faded behind the content
@available(iOS 16.1, *)
struct FadedPrintBackground: View {
    let activity: PrintActivity
    let size: CGFloat
    let offset: CGSize

    var body: some View {
        activity.printImage
            .resizable()
            .scaledToFit()
            .grayscale(activity.isGreyedOut ? 1 : 0)
            .frame(width: size, height: size)
            .opacity(0.22)
            .offset(offset)
    }
}

/// Lock screen, spool style
@available(iOS 16.1, *)
struct SpoolPrintLockScreenView: View {
    let activity: PrintActivity

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let stateColor = activity.stateColor(dark: dark)

        VStack(spacing: 6) {
            HStack(spacing: 14) {
                SpoolView(progress: activity.printProgress, color: stateColor, size: 72, dark: dark)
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
            .frame(height: 72)

            Color.clear.frame(height: 40)
        }
        .overlay {
            FilamentStrandView(
                progress: activity.printProgress,
                color: stateColor,
                spoolCenter: CGPoint(x: 36, y: 36),
                spoolSize: 72,
                lineY: 72 + 6 + 20,
                trackColor: activity.hasEnded ? dotColor(dark: dark) : (dark ? .white.opacity(0.2) : .black.opacity(0.15)),
                showsHead: activity.showsNozzle,
                headColor: activity.headlineIsNeutral ? labelColor : stateColor,
                ended: activity.hasEnded
            )
        }
        .background(alignment: .topTrailing) {
            FadedPrintBackground(activity: activity, size: 190, offset: CGSize(width: 50, height: -42))
        }
    }
}

/// Apple Watch and CarPlay, spool style
@available(iOS 16.1, *)
struct SmallSpoolPrintLockScreenView: View {
    let activity: PrintActivity

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = !activityUsesSystemGlass || colorScheme == .dark
        let labelColor = activityUsesSystemGlass ? Color.primary : Color(UIColor.label.dark)
        let secondaryLabel = activityUsesSystemGlass ? Color.secondary : Color(UIColor.secondaryLabel.dark)
        let stateColor = activity.stateColor(dark: dark)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                SpoolView(progress: activity.printProgress, color: stateColor, size: 44, dark: dark,
                          rimLineWidth: 3.5, hubLineWidth: 2.45)

                VStack(alignment: .leading, spacing: 0) {
                    Text(activity.printerName)
                        .font(.caption2)
                        .foregroundStyle(secondaryLabel)
                        .lineLimit(1)
                    PrintHeadlineView(activity: activity, timerDelta: 1)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(activity.headlineIsNeutral ? labelColor : stateColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(height: 44)

            Color.clear.frame(height: 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            FilamentStrandView(
                progress: activity.printProgress,
                color: stateColor,
                spoolCenter: CGPoint(x: 22, y: 22),
                spoolSize: 44,
                lineY: 44 + 10 + 9,
                cornerRadius: 4,
                endInset: 4,
                lineWidth: 2,
                headRadius: 2.5,
                dotSpacing: 4.5,
                trackColor: activity.hasEnded ? dotColor(dark: dark) : (dark ? .white.opacity(0.2) : .black.opacity(0.15)),
                showsHead: activity.showsNozzle,
                headColor: activity.headlineIsNeutral ? labelColor : stateColor,
                ended: activity.hasEnded
            )
        }
        .background(alignment: .topTrailing) {
            FadedPrintBackground(activity: activity, size: 140, offset: CGSize(width: 50, height: -28))
        }
        .clipped()
    }
}

/// The bottom of the expanded Dynamic Island, spool style
@available(iOS 16.1, *)
struct SpoolIslandExpandedView: View {
    let activity: PrintActivity

    var body: some View {
        let stateColor = activity.stateColor(dark: true)

        VStack(spacing: 4) {
            HStack(spacing: 12) {
                SpoolView(progress: activity.printProgress, color: stateColor, size: 58, onIsland: true)
                IslandHeadlineColumn(activity: activity)
            }
            .frame(height: 58)

            Color.clear.frame(height: 38)
        }
        .overlay {
            FilamentStrandView(
                progress: activity.printProgress,
                color: stateColor,
                spoolCenter: CGPoint(x: 29, y: 29),
                spoolSize: 58,
                lineY: 58 + 4 + 19,
                cornerRadius: 7.5,
                endInset: 6.5,
                lineWidth: 2.8,
                headRadius: 3.8,
                dotSpacing: 5.6,
                trackColor: activity.hasEnded ? dotColor(dark: true) : colorWithRGBA(0xFF48484C),
                showsHead: activity.showsNozzle,
                headColor: activity.headlineIsNeutral ? .white : stateColor,
                ended: activity.hasEnded
            )
        }
        .background(alignment: .topTrailing) {
            FadedPrintBackground(activity: activity, size: 190, offset: CGSize(width: 40, height: -60))
        }
    }
}

/// Remaining time or state with the file, beside the picture or spool in the expanded Dynamic Island
@available(iOS 16.1, *)
struct IslandHeadlineColumn: View {
    let activity: PrintActivity
    var headlineSize: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrintHeadlineView(activity: activity)
                .font(.system(size: headlineSize, weight: .semibold))
                .foregroundStyle(activity.headlineIsNeutral ? Color.white : activity.stateColor(dark: true))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 8) {
                Text(activity.fileName)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                PrintSideInfoView(activity: activity)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}

@available(iOS 17.0, *)
#Preview("Spool parts", traits: .sizeThatFitsLayout) {
    VStack(spacing: 16) {
        HStack(spacing: 16) {
            SpoolView(progress: 0, color: .cyan, size: 72)
            SpoolView(progress: 0.62, color: .cyan, size: 72)
            SpoolView(progress: 1, color: .green, size: 72)
            SpoolView(progress: 0.45, color: .yellow, size: 26, onIsland: true, detailed: false, rimLineWidth: 5, hubLineWidth: 3.5)
        }
        ZStack(alignment: .topLeading) {
            SpoolView(progress: 0.62, color: .cyan, size: 72)
            FilamentStrandView(progress: 0.62, color: .cyan, spoolCenter: CGPoint(x: 36, y: 36), spoolSize: 72, lineY: 98)
        }
        .frame(width: 343, height: 118)
        ZStack(alignment: .topLeading) {
            SpoolView(progress: 0.45, color: .red, size: 72)
            FilamentStrandView(progress: 0.45, color: .red, spoolCenter: CGPoint(x: 36, y: 36), spoolSize: 72, lineY: 98, ended: true)
        }
        .frame(width: 343, height: 118)
    }
    .padding()
    .background(Color.black)
}
