/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import SwiftUI
import UIKit
import WidgetKit

/// Progress ring with the state in its center
struct WidgetProgressRing: View {
    let printer: WidgetPrinter
    let palette: WidgetPalette
    let size: CGFloat
    var lineWidth: CGFloat = 8
    var outdated = false

    var body: some View {
        let color = palette.color(for: printer.status)
        ZStack {
            Circle()
                .stroke(palette.track, style: StrokeStyle(lineWidth: lineWidth, dash: printer.status == .offline ? [3, 5] : []))
            if printer.status != .offline && printer.status != .standby {
                Circle()
                    .trim(from: 0, to: printer.status == .complete ? 1 : min(max(printer.progress, 0), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
            }
            center(color: color)
        }
        .frame(width: size, height: size)
        .opacity(outdated ? 0.6 : 1)
    }

    @ViewBuilder
    private func center(color: Color) -> some View {
        switch printer.status {
        case .printing:
            Text(WidgetFormat.percent(printer.progress))
                .font(.system(size: size * 0.26, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .foregroundStyle(palette.text)
        default:
            WidgetStatusSymbol(status: printer.status)
                .font(.system(size: size * 0.3, weight: .bold))
                .foregroundStyle(color)
        }
    }
}

/// SF Symbol of a state that is not "printing"
struct WidgetStatusSymbol: View {
    let status: WidgetPrinterStatus

    var body: some View {
        Image(systemName: Self.name(for: status))
    }

    static func name(for status: WidgetPrinterStatus) -> String {
        switch status {
        case .printing: "printer.fill"
        case .paused: "pause.fill"
        case .complete: "checkmark"
        case .cancelled: "xmark"
        case .error, .shutdown: "exclamationmark"
        case .standby: "moon.zzz.fill"
        case .startup: "arrow.clockwise"
        case .offline: "wifi.slash"
        }
    }
}

/// A slim progress bar in the state's color
struct WidgetProgressBar: View {
    let progress: Double
    let color: Color
    let track: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(color)
                    .frame(width: max(height, geometry.size.width * min(max(progress, 0), 1)))
                    .opacity(progress > 0 ? 1 : 0)
                    .widgetAccentable()
            }
        }
        .frame(height: height)
    }
}

/// Dot in the state's color, hollow if the printer can not be reached
struct WidgetStatusDot: View {
    let status: WidgetPrinterStatus
    let palette: WidgetPalette
    var size: CGFloat = 7

    var body: some View {
        if status == .offline {
            Circle().strokeBorder(palette.color(for: status), lineWidth: 1.5).frame(width: size, height: size)
        } else {
            Circle().fill(palette.color(for: status)).frame(width: size, height: size).widgetAccentable()
        }
    }
}

/// Thumbnail of the printer's file, a printer symbol if there is none
struct WidgetThumbnail: View {
    let printer: WidgetPrinter
    let palette: WidgetPalette
    let size: CGFloat
    var cornerRadius: CGFloat = 14

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(palette.surface)
            .frame(width: size, height: size)
            .overlay {
                if !printer.status.showsJob {
                    // No job: the app's logo instead of the last print
                    Image("mr_logo")
                        .resizable()
                        .widgetAccentedRenderingModeIfAvailable()
                        .scaledToFit()
                        .padding(size * 0.2)
                        .opacity(printer.status == .offline ? 0.5 : 1)
                } else if let image = Self.image(for: printer) {
                    Image(uiImage: image)
                        .resizable()
                        .widgetAccentedRenderingModeIfAvailable()
                        .scaledToFit()
                        .padding(size * 0.08)
                } else {
                    Image(systemName: "printer.fill")
                        .font(.system(size: size * 0.36))
                        .foregroundStyle(palette.secondaryText)
                }
            }
    }

    static func image(for printer: WidgetPrinter) -> UIImage? {
        guard let file = printer.file,
              let url = LiveActivityThumbnail.url(machineUUID: printer.uuid, fileName: file) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}

/// Shown instead of the content for non supporters
struct WidgetLockedView: View {
    let snapshot: WidgetSnapshot?
    let palette: WidgetPalette
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: compact ? 18 : 22, weight: .semibold))
                .foregroundStyle(palette.accent)
                .widgetAccentable()
            Spacer(minLength: 0)
            Text(snapshot?.label("locked_title", "Supporter feature") ?? "Supporter feature")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(palette.text)
            Text(snapshot?.label("locked_body", "Become a supporter in Mobileraker to use widgets")
                ?? "Become a supporter in Mobileraker to use widgets")
                .font(.system(size: 12))
                .foregroundStyle(palette.secondaryText)
                .lineLimit(compact ? 3 : 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Shown if there is no printer (yet)
struct WidgetEmptyView: View {
    let snapshot: WidgetSnapshot?
    let palette: WidgetPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "printer.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(palette.accent)
                .widgetAccentable()
            Spacer(minLength: 0)
            Text(snapshot?.label("no_printers", "Add a printer in Mobileraker") ?? "Add a printer in Mobileraker")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.text)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

extension Image {
    /// Pictures stay in color in the tinted mode of iOS 18, instead of becoming a flat silhouette
    @ViewBuilder
    func widgetAccentedRenderingModeIfAvailable() -> some View {
        if #available(iOS 18.0, *) {
            widgetAccentedRenderingMode(.desaturated)
        } else {
            self
        }
    }
}
