/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import SwiftUI
import WidgetKit

/// Lock screen (and Apple Watch style) accessories: one number each, monochrome
struct AccessoryProgressView: View {
    let entry: PrinterWidgetEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        if entry.snapshot?.supporter != true {
            locked
        } else if let printer = entry.printer, let snapshot = entry.snapshot {
            switch family {
            case .accessoryCircular: circular(printer)
            case .accessoryRectangular: rectangular(printer, snapshot)
            default: inline(printer)
            }
        } else {
            Image(systemName: "printer.fill")
        }
    }

    private var locked: some View {
        ViewThatFits {
            if family == .accessoryRectangular {
                Label(entry.snapshot?.label("locked_title", "Supporter feature") ?? "Supporter feature", systemImage: "lock.fill")
                    .font(.system(size: 14, weight: .semibold))
            }
            Image(systemName: "lock.fill")
        }
        .widgetBackgroundIfCircular(family)
    }

    private func circular(_ printer: WidgetPrinter) -> some View {
        Group {
            if printer.status == .printing {
                Gauge(value: min(max(printer.progress, 0), 1)) {
                    Image(systemName: "printer.fill")
                } currentValueLabel: {
                    Text("\(Int((printer.progress * 100).rounded(.down)))")
                        .font(.system(.body, design: .rounded).weight(.bold))
                }
                .gaugeStyle(.accessoryCircularCapacity)
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        WidgetStatusSymbol(status: printer.status)
                            .font(.system(size: 18, weight: .bold))
                        Text(printer.name)
                            .font(.system(size: 9, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 6)
                    }
                }
            }
        }
        .widgetLabel(printer.name)
    }

    private func rectangular(_ printer: WidgetPrinter, _ snapshot: WidgetSnapshot) -> some View {
        let outdated = printer.isOutdated(at: entry.date)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if printer.status != .printing {
                    WidgetStatusSymbol(status: printer.status).font(.system(size: 11, weight: .bold))
                }
                Text(title(printer, snapshot))
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(subtitle(printer, snapshot, outdated: outdated))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if printer.status.isActive {
                ProgressView(value: min(max(printer.progress, 0), 1))
                    .tint(.primary)
                    .opacity(outdated ? 0.5 : 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Voron done 17:20", "Voron · Paused"
    private func title(_ printer: WidgetPrinter, _ snapshot: WidgetSnapshot) -> String {
        if printer.status == .printing, let eta = printer.etaDate {
            return "\(printer.name) · \(WidgetFormat.time(eta, relativeTo: entry.date))"
        }
        return "\(printer.name) · \(printer.statusLabel)"
    }

    private func subtitle(_ printer: WidgetPrinter, _ snapshot: WidgetSnapshot, outdated: Bool) -> String {
        if outdated {
            return "\(snapshot.label("outdated", "Outdated")) · \(WidgetFormat.time(printer.updatedDate, relativeTo: entry.date))"
        }
        switch printer.status {
        case .printing:
            var parts = [WidgetFormat.percent(printer.progress)]
            if let eta = printer.etaDate, eta > entry.date { parts.append(WidgetFormat.remaining(until: eta, from: entry.date)) }
            if let layer = printer.layer, let total = printer.totalLayers { parts.append("\(snapshot.label("layer", "Layer")) \(layer)/\(total)") }
            return parts.joined(separator: " · ")
        case .paused:
            return [WidgetFormat.percent(printer.progress), printer.fileTitle].compactMap { $0 }.joined(separator: " · ")
        case .complete:
            return printer.fileTitle ?? ""
        case .offline:
            return snapshot.lastSeen(printer, relativeTo: entry.date)
        case .error, .shutdown, .cancelled:
            return printer.message ?? printer.fileTitle ?? ""
        case .standby, .startup:
            return "\(snapshot.label("nozzle", "Nozzle")) \(WidgetFormat.temperature(printer.nozzle)) · \(snapshot.label("bed", "Bed")) \(WidgetFormat.temperature(printer.bed))"
        }
    }

    /// "Voron 42% · 17:20"
    private func inline(_ printer: WidgetPrinter) -> some View {
        let text: String
        if printer.status == .printing {
            let eta = printer.etaDate.map { " · \(WidgetFormat.time($0, relativeTo: entry.date))" } ?? ""
            text = "\(printer.name) \(WidgetFormat.percent(printer.progress))\(eta)"
        } else {
            text = "\(printer.name) · \(printer.statusLabel)"
        }
        return Label(text, systemImage: printer.status == .printing ? "printer.fill" : WidgetStatusSymbol.name(for: printer.status))
    }
}

private extension View {
    @ViewBuilder
    func widgetBackgroundIfCircular(_ family: WidgetFamily) -> some View {
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                self
            }
        } else {
            self
        }
    }
}
