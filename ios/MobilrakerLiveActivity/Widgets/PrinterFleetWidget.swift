/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import SwiftUI
import WidgetKit

/// All printers, sorted by what needs attention first
struct PrinterFleetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshotStore.fleetKind, provider: StaticPrinterProvider()) { entry in
            PrinterFleetEntryView(entry: entry)
        }
        .configurationDisplayName("Printer fleet")
        .description("All your printers at a glance, the ones that need attention first.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabledIfAvailable()
    }
}

struct PrinterFleetEntryView: View {
    let entry: PrinterWidgetEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WidgetPalette(snapshot: entry.snapshot, dark: colorScheme == .dark)
        Group {
            if entry.snapshot?.supporter != true {
                WidgetLockedView(snapshot: entry.snapshot, palette: palette, compact: family == .systemSmall)
            } else if let snapshot = entry.snapshot, !snapshot.printers.isEmpty {
                switch family {
                case .systemSmall: FleetSummaryView(snapshot: snapshot, palette: palette, now: entry.date)
                case .systemLarge: FleetListView(snapshot: snapshot, palette: palette, now: entry.date, large: true)
                default: FleetListView(snapshot: snapshot, palette: palette, now: entry.date, large: false)
                }
            } else {
                WidgetEmptyView(snapshot: entry.snapshot, palette: palette)
            }
        }
        .padding(family == .systemSmall ? 14 : 16)
        .widgetBackground(palette.background)
    }
}

// MARK: - Small

struct FleetSummaryView: View {
    let snapshot: WidgetSnapshot
    let palette: WidgetPalette
    let now: Date

    var body: some View {
        let printers = snapshot.printersByAttention
        let printing = printers.filter { $0.status == .printing }.count
        let attention = printers.filter { $0.status.attentionRank <= 1 }.count
        let nextDone = printers
            .filter { $0.status == .printing && $0.etaDate != nil }
            .min { $0.etaDate! < $1.etaDate! }

        VStack(alignment: .leading, spacing: 0) {
            // One segment per printer, in its state's color
            HStack(spacing: 4) {
                ForEach(printers.prefix(8)) { printer in
                    Capsule()
                        .fill(printer.status == .offline ? palette.track : palette.color(for: printer.status))
                        .frame(height: 8)
                        .widgetAccentable()
                }
            }
            if printing > 0 || attention > 0 {
                (Text("\(printing) ").font(.system(size: 30, weight: .heavy, design: .rounded))
                    + Text(snapshot.label("printing_count", "printing")).font(.system(size: 14, weight: .semibold))
                        .foregroundColor(palette.secondaryText))
                    .foregroundColor(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 12)
                if attention > 0 {
                    Text("\(attention) \(snapshot.label("needs_attention", "need attention"))")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.color(for: .paused))
                        .lineLimit(1)
                }
            } else {
                // Nothing running: how many printers there are and which
                (Text("\(printers.count) ").font(.system(size: 30, weight: .heavy, design: .rounded))
                    + Text(snapshot.label("printers", "Printers")).font(.system(size: 14, weight: .semibold))
                        .foregroundColor(palette.secondaryText))
                    .foregroundColor(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 12)
                Text(snapshot.label("all_idle", "All printers idle"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(printers.prefix(3)) { printer in
                        HStack(spacing: 6) {
                            WidgetStatusDot(status: printer.status, palette: palette, size: 7)
                            Text(printer.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(printer.status == .offline ? palette.secondaryText : palette.text)
                                .lineLimit(1)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            if let nextDone, let eta = nextDone.etaDate {
                Text(snapshot.label("next_done", "Next done"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
                Text("\(nextDone.name) · \(WidgetFormat.time(eta, relativeTo: now))")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Medium and large

struct FleetListView: View {
    let snapshot: WidgetSnapshot
    let palette: WidgetPalette
    let now: Date
    let large: Bool

    var body: some View {
        let printers = Array(snapshot.printersByAttention.prefix(large ? 5 : 4))
        // Fixed spacing: a few printers stay at the top instead of spreading over the widget
        VStack(alignment: .leading, spacing: large ? 10 : 16) {
            if large {
                HStack {
                    Text(snapshot.label("printers", "Printers"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.text)
                    Spacer()
                    Text("\(snapshot.label("updated", "Updated")) \(WidgetFormat.time(Date(timeIntervalSince1970: TimeInterval(snapshot.writtenAt)), relativeTo: now))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                }
            }
            ForEach(printers) { printer in
                Link(destination: printerURL(printer.uuid) ?? URL(string: "mobileraker://")!) {
                    if large {
                        largeRow(printer)
                    } else {
                        row(printer)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Dot, name, bar and what matters
    private func row(_ printer: WidgetPrinter) -> some View {
        HStack(spacing: 10) {
            WidgetStatusDot(status: printer.status, palette: palette, size: 8)
            Text(printer.name)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(printer.status == .offline ? palette.secondaryText : palette.text)
                .lineLimit(1)
                .frame(width: 76, alignment: .leading)
            WidgetProgressBar(progress: barProgress(printer), color: palette.color(for: printer.status), track: palette.track)
                .opacity(printer.status.showsJob ? (printer.isOutdated(at: now) ? 0.5 : 1) : 0)
            trailing(printer)
                .frame(width: 70, alignment: .trailing)
        }
    }

    private func largeRow(_ printer: WidgetPrinter) -> some View {
        HStack(spacing: 10) {
            WidgetThumbnail(printer: printer, palette: palette, size: 46, cornerRadius: 10)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    WidgetStatusDot(status: printer.status, palette: palette)
                    Text(printer.name)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.text)
                        .lineLimit(1)
                }
                Text(detail(printer))
                    .font(.system(size: 11))
                    .foregroundStyle(printer.status == .paused || printer.status == .error || printer.status == .shutdown
                                     ? palette.color(for: printer.status) : palette.secondaryText)
                    .lineLimit(1)
                if printer.status.showsJob {
                    WidgetProgressBar(progress: barProgress(printer), color: palette.color(for: printer.status),
                                      track: palette.track, height: 4)
                        .opacity(printer.isOutdated(at: now) ? 0.5 : 1)
                }
            }
            trailing(printer)
                .frame(width: 64, alignment: .trailing)
        }
    }

    private func barProgress(_ printer: WidgetPrinter) -> Double {
        switch printer.status {
        case .printing, .paused, .error, .cancelled: printer.progress
        case .complete: 1
        default: 0
        }
    }

    private func detail(_ printer: WidgetPrinter) -> String {
        if printer.isOutdated(at: now) {
            return "\(snapshot.label("outdated", "Outdated")) · \(WidgetFormat.time(printer.updatedDate, relativeTo: now))"
        }
        switch printer.status {
        case .offline:
            return snapshot.lastSeen(printer, relativeTo: now)
        case .error, .shutdown:
            return printer.message ?? printer.statusLabel
        case .paused:
            return [printer.statusLabel, printer.message].compactMap { $0 }.joined(separator: " · ")
        default:
            if printer.status.showsJob { return printer.fileTitle ?? printer.statusLabel }
            // Idle printers keep the file of their last job, temperatures say more
            return "\(snapshot.label("nozzle", "Nozzle")) \(WidgetFormat.temperature(printer.nozzle)) · \(snapshot.label("bed", "Bed")) \(WidgetFormat.temperature(printer.bed))"
        }
    }

    @ViewBuilder
    private func trailing(_ printer: WidgetPrinter) -> some View {
        if printer.status == .printing {
            VStack(alignment: .trailing, spacing: 0) {
                Text(WidgetFormat.percent(printer.progress))
                    .font(.system(size: large ? 15 : 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(palette.text)
                if let eta = printer.etaDate {
                    Text(WidgetFormat.time(eta, relativeTo: now))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                }
            }
            .monospacedDigit()
            .lineLimit(1)
        } else {
            Text(printer.statusLabel)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.color(for: printer.status))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

extension WidgetConfiguration {
    /// The widgets lay out their own padding
    func contentMarginsDisabledIfAvailable() -> some WidgetConfiguration {
        if #available(iOSApplicationExtension 17.0, *) {
            return contentMarginsDisabled()
        } else {
            return self
        }
    }
}
