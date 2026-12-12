/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import SwiftUI
import WidgetKit

/// One printer: home screen (small, medium, large), lock screen and StandBy
struct PrintProgressWidget: Widget {
    static let families: [WidgetFamily] = [
        .systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline,
    ]

    var body: some WidgetConfiguration {
        if #available(iOS 17.0, *) {
            return AppIntentConfiguration(kind: WidgetSnapshotStore.progressKind, intent: SelectPrinterIntent.self,
                                          provider: ConfigurablePrinterProvider()) { entry in
                PrintProgressEntryView(entry: entry)
            }
            .configurationDisplayName("Print progress")
            .description("Progress, time left and temperatures of one printer.")
            .supportedFamilies(Self.families)
            .contentMarginsDisabled()
        } else {
            return StaticConfiguration(kind: WidgetSnapshotStore.progressKind, provider: StaticPrinterProvider()) { entry in
                PrintProgressEntryView(entry: entry)
            }
            .configurationDisplayName("Print progress")
            .description("Progress, time left and temperatures of the printer that matters most.")
            .supportedFamilies(Self.families)
        }
    }
}

struct PrintProgressEntryView: View {
    let entry: PrinterWidgetEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WidgetPalette(snapshot: entry.snapshot, dark: colorScheme == .dark)
        content(palette: palette)
            .widgetURL(entry.printer.flatMap { printerURL($0.uuid) })
            .widgetBackground(palette.background)
    }

    @ViewBuilder
    private func content(palette: WidgetPalette) -> some View {
        let snapshot = entry.snapshot
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            AccessoryProgressView(entry: entry)
        default:
            Group {
                if snapshot?.supporter != true {
                    WidgetLockedView(snapshot: snapshot, palette: palette, compact: family == .systemSmall)
                } else if let printer = entry.printer, let snapshot {
                    switch family {
                    case .systemMedium:
                        MediumProgressView(printer: printer, snapshot: snapshot, palette: palette, now: entry.date)
                    case .systemLarge:
                        LargeProgressView(printer: printer, snapshot: snapshot, palette: palette, now: entry.date)
                    default:
                        SmallProgressView(printer: printer, snapshot: snapshot, palette: palette, now: entry.date)
                    }
                } else {
                    WidgetEmptyView(snapshot: snapshot, palette: palette)
                }
            }
            .padding(family == .systemSmall ? 14 : 16)
        }
    }
}

/// The line under the progress: time left and ETA, or how the job ended
private struct ProgressFooter {
    let printer: WidgetPrinter
    let snapshot: WidgetSnapshot
    let now: Date

    var outdated: Bool { printer.isOutdated(at: now) }

    /// e.g. "1h 12m left"
    var remaining: String? {
        guard printer.status == .printing, let eta = printer.etaDate, eta > now else { return nil }
        return "\(WidgetFormat.remaining(until: eta, from: now)) \(snapshot.label("left", "left"))"
    }

    /// e.g. "ETA 17:20"
    var eta: String? {
        guard printer.status.isActive, let eta = printer.etaDate else { return nil }
        return "\(snapshot.label("eta", "ETA")) \(WidgetFormat.time(eta, relativeTo: now))"
    }

    /// Short line for the small widget
    var short: String {
        if outdated {
            return "\(snapshot.label("outdated", "Outdated")) · \(WidgetFormat.time(printer.updatedDate, relativeTo: now))"
        }
        switch printer.status {
        case .printing:
            return [eta, printer.etaDate.map { WidgetFormat.remaining(until: $0, from: now) }]
                .compactMap { $0 }.joined(separator: " · ")
        case .paused:
            return "\(printer.statusLabel) · \(WidgetFormat.percent(printer.progress))"
        case .complete:
            return "\(snapshot.label("took", "Took")) \(WidgetFormat.duration(TimeInterval(printer.printDuration)))"
        case .offline:
            return snapshot.lastSeen(printer, relativeTo: now)
        case .standby, .startup:
            return "\(snapshot.label("nozzle", "Nozzle")) \(WidgetFormat.temperature(printer.nozzle)) · \(snapshot.label("bed", "Bed")) \(WidgetFormat.temperature(printer.bed))"
        case .cancelled, .error, .shutdown:
            return printer.message ?? printer.statusLabel
        }
    }

    /// Left and right part of the footer of the medium widget
    var pair: (String, String) {
        if outdated {
            return (snapshot.label("outdated", "Outdated"),
                    snapshot.lastSeen(printer, relativeTo: now))
        }
        switch printer.status {
        case .printing:
            return (remaining ?? "", eta ?? "")
        case .paused:
            return (printer.layer.map { "\(snapshot.label("layer", "Layer")) \($0)/\(printer.totalLayers ?? 0)" } ?? "", eta ?? "")
        case .complete:
            return ("\(snapshot.label("took", "Took")) \(WidgetFormat.duration(TimeInterval(printer.printDuration)))",
                    "\(snapshot.label("finished", "Finished")) \(WidgetFormat.time(printer.updatedDate, relativeTo: now))")
        case .offline:
            return ("", snapshot.lastSeen(printer, relativeTo: now))
        case .standby, .startup, .cancelled, .error, .shutdown:
            return ("\(snapshot.label("nozzle", "Nozzle")) \(WidgetFormat.temperature(printer.nozzle)) · \(snapshot.label("bed", "Bed")) \(WidgetFormat.temperature(printer.bed))",
                    printer.hasBeenSeen ? WidgetFormat.time(printer.updatedDate, relativeTo: now) : "")
        }
    }
}

/// The big text of the medium and large widget
private func headline(_ printer: WidgetPrinter) -> String {
    printer.status == .printing ? WidgetFormat.percent(printer.progress) : printer.statusLabel
}

// MARK: - Small

struct SmallProgressView: View {
    let printer: WidgetPrinter
    let snapshot: WidgetSnapshot
    let palette: WidgetPalette
    let now: Date

    var body: some View {
        let footer = ProgressFooter(printer: printer, snapshot: snapshot, now: now)
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                WidgetStatusDot(status: printer.status, palette: palette)
                Text(printer.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            WidgetProgressRing(printer: printer, palette: palette, size: 76, outdated: footer.outdated)
            Spacer(minLength: 0)
            Text(footer.short)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

// MARK: - Medium

struct MediumProgressView: View {
    let printer: WidgetPrinter
    let snapshot: WidgetSnapshot
    let palette: WidgetPalette
    let now: Date

    var body: some View {
        let footer = ProgressFooter(printer: printer, snapshot: snapshot, now: now)
        let (left, right) = footer.pair
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                WidgetThumbnail(printer: printer, palette: palette, size: 92)
                if printer.status.showsJob {
                    VStack(alignment: .leading, spacing: 1) {
                        temperatureLine(snapshot.label("nozzle", "Nozzle"), printer.nozzle)
                        temperatureLine(snapshot.label("bed", "Bed"), printer.bed)
                    }
                }
            }
            if printer.status.showsJob {
                job(footer: footer, left: left, right: right)
            } else {
                idle(footer: footer)
            }
        }
    }

    /// Printer without a job: its state and temperatures
    private func idle(footer: ProgressFooter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                WidgetStatusDot(status: printer.status, palette: palette)
                Text(printer.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }
            Text(printer.statusLabel)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(printer.status == .standby ? palette.text : palette.color(for: printer.status))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 6)
            if printer.status == .offline || printer.status == .shutdown {
                Text(printer.status == .offline ? snapshot.lastSeen(printer, relativeTo: now) : printer.message ?? "")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(2)
                    .padding(.top, 4)
            } else {
                HStack(spacing: 18) {
                    temperatureStat(snapshot.label("nozzle", "Nozzle"), WidgetFormat.temperature(printer.nozzle, target: printer.nozzleTarget))
                    temperatureStat(snapshot.label("bed", "Bed"), WidgetFormat.temperature(printer.bed, target: printer.bedTarget))
                }
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
            if printer.hasBeenSeen && printer.status != .offline {
                Text("\(snapshot.label("updated", "Updated")) \(WidgetFormat.time(printer.updatedDate, relativeTo: now))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func temperatureStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.secondaryText)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.text)
                .lineLimit(1)
        }
    }

    /// The job of the printer: file, progress and when it is done
    private func job(footer: ProgressFooter, left: String, right: String) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    WidgetStatusDot(status: printer.status, palette: palette)
                    Text("\(printer.name) · \(printer.statusLabel)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(1)
                }
                Text(printer.fileTitle ?? " ")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .padding(.top, 4)
                headlineText
                    .monospacedDigit()
                    .foregroundStyle(printer.status == .printing ? palette.text : palette.color(for: printer.status))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 4)
                WidgetProgressBar(progress: printer.status == .standby || printer.status == .offline ? 0 : printer.progress,
                                  color: palette.color(for: printer.status), track: palette.track)
                    .padding(.top, 4)
                    .opacity(footer.outdated ? 0.5 : 1)
                Spacer(minLength: 0)
                HStack {
                    footerLeft(footer: footer, fallback: left).lineLimit(1)
                    Spacer(minLength: 6)
                    footerRight(fallback: right, outdated: footer.outdated).lineLimit(1)
                }
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundColor(palette.secondaryText)
            }
    }

    /// "42" with a smaller "%", like the app's dashboard
    private var headlineText: Text {
        guard printer.status == .printing else {
            return Text(printer.statusLabel).font(.system(size: 26, weight: .heavy, design: .rounded))
        }
        let percent = Int((min(max(printer.progress, 0), 1) * 100).rounded(.down))
        return Text("\(percent)").font(.system(size: 34, weight: .heavy, design: .rounded))
            + Text("%").font(.system(size: 20, weight: .heavy, design: .rounded))
    }

    /// "1h 12m left" with the time in bold
    private func footerLeft(footer: ProgressFooter, fallback: String) -> Text {
        guard !footer.outdated, printer.status == .printing, let eta = printer.etaDate, eta > now else { return Text(fallback) }
        return Text(WidgetFormat.remaining(until: eta, from: now)).bold().foregroundColor(palette.text)
            + Text(" \(snapshot.label("left", "left"))")
    }

    /// "ETA 17:20" with the time in bold
    private func footerRight(fallback: String, outdated: Bool) -> Text {
        guard !outdated, printer.status.isActive, let eta = printer.etaDate else { return Text(fallback) }
        return Text("\(snapshot.label("eta", "ETA")) ")
            + Text(WidgetFormat.time(eta, relativeTo: now)).bold().foregroundColor(palette.text)
    }

    private func temperatureLine(_ label: String, _ value: Double?) -> some View {
        (Text("\(label) ").foregroundColor(palette.secondaryText)
            + Text(WidgetFormat.temperature(value)).foregroundColor(palette.text).bold())
            .font(.system(size: 11))
            .monospacedDigit()
            .lineLimit(1)
    }
}

// MARK: - Large

struct LargeProgressView: View {
    let printer: WidgetPrinter
    let snapshot: WidgetSnapshot
    let palette: WidgetPalette
    let now: Date

    var body: some View {
        let footer = ProgressFooter(printer: printer, snapshot: snapshot, now: now)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                WidgetStatusDot(status: printer.status, palette: palette, size: 9)
                Text(printer.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(palette.text)
                Text(printer.statusLabel)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.color(for: printer.status))
                Spacer(minLength: 0)
                Text(footer.outdated ? snapshot.label("outdated", "Outdated")
                     : printer.hasBeenSeen ? WidgetFormat.time(printer.updatedDate, relativeTo: now) : "")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
            }

            HStack(alignment: .top, spacing: 14) {
                WidgetThumbnail(printer: printer, palette: palette, size: 120, cornerRadius: 18)
                VStack(alignment: .leading, spacing: 6) {
                    Text(headline(printer))
                        .font(.system(size: printer.status == .printing ? 48 : 30, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(printer.status == .printing ? palette.text : palette.color(for: printer.status))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if printer.status.showsJob {
                        Text(printer.fileTitle ?? " ")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.text)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                        WidgetProgressBar(progress: printer.status == .complete ? 1 : printer.progress,
                                          color: palette.color(for: printer.status), track: palette.track, height: 8)
                            .opacity(footer.outdated ? 0.5 : 1)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
                .frame(height: 120)
            }

            if let notice = notice(printer) {
                Text(notice)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.text)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                HStack(alignment: .top) {
                    if !printer.status.showsJob {
                        // No job: what the printer is doing right now
                        stat(snapshot.label("nozzle", "Nozzle"), value: WidgetFormat.temperature(printer.nozzle, target: printer.nozzleTarget))
                        stat(snapshot.label("bed", "Bed"), value: WidgetFormat.temperature(printer.bed, target: printer.bedTarget))
                        stat(snapshot.label("updated", "Updated"), value: printer.hasBeenSeen ? WidgetFormat.time(printer.updatedDate, relativeTo: now) : nil)
                    } else if printer.status == .complete {
                        // How the job went instead of empty countdowns
                        stat(snapshot.label("took", "Took"), value: WidgetFormat.duration(TimeInterval(printer.printDuration)))
                        stat(snapshot.label("finished", "Finished"), value: printer.hasBeenSeen ? WidgetFormat.time(printer.updatedDate, relativeTo: now) : nil)
                        stat(snapshot.label("layer", "Layer"), value: printer.totalLayers.map { "\($0)" })
                    } else {
                        stat(snapshot.label("left", "left").capitalized, value: remainingValue)
                        stat(snapshot.label("eta", "ETA"), value: printer.status.isActive ? printer.etaDate.map { WidgetFormat.time($0, relativeTo: now) } : nil)
                        stat(snapshot.label("layer", "Layer"), value: printer.layer.map { "\($0) / \(printer.totalLayers ?? 0)" })
                    }
                }
            }

            Spacer(minLength: 0)

            if printer.status.showsJob {
                HStack(spacing: 6) {
                    chip(snapshot.label("nozzle", "Nozzle"), WidgetFormat.temperature(printer.nozzle, target: printer.nozzleTarget))
                    chip(snapshot.label("bed", "Bed"), WidgetFormat.temperature(printer.bed, target: printer.bedTarget))
                    Spacer(minLength: 0)
                }
            }
        }
    }

    /// Replaces the stats when they would all be empty: why the printer stopped, or when it was last reached
    private func notice(_ printer: WidgetPrinter) -> String? {
        switch printer.status {
        case .error, .shutdown: return printer.message
        case .offline: return snapshot.lastSeen(printer, relativeTo: now)
        default: return nil
        }
    }

    private var remainingValue: String? {
        guard printer.status == .printing, let eta = printer.etaDate, eta > now else { return nil }
        return WidgetFormat.remaining(until: eta, from: now)
    }

    private func stat(_ label: String, value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.secondaryText)
            Text(value ?? "–")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ label: String, _ value: String) -> some View {
        (Text("\(label) ").foregroundColor(palette.secondaryText) + Text(value).foregroundColor(palette.text).bold())
            .font(.system(size: 12))
            .monospacedDigit()
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(palette.surface, in: Capsule())
    }
}
