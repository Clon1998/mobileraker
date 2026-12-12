/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import AppIntents
import WidgetKit

struct PrinterWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    /// The printer the user picked, nil for "the one that matters most"
    let printerUUID: String?

    var printer: WidgetPrinter? {
        snapshot?.printer(printerUUID) ?? snapshot?.mostRelevantPrinter
    }
}

enum PrinterWidgetTimeline {
    /// Entries for the next hour: the time left and the outdated state change without new data.
    /// When the hour is over, WidgetKit asks again (within its budget); pushes and the app reload it earlier.
    /// The app reloads the timeline whenever the printers change.
    static func timeline(printerUUID: String?) -> Timeline<PrinterWidgetEntry> {
        let snapshot = WidgetSnapshotStore.read()
        let now = Date()
        let active = snapshot?.printers.contains { $0.status.isActive } ?? false
        guard active else {
            return Timeline(entries: [PrinterWidgetEntry(date: now, snapshot: snapshot, printerUUID: printerUUID)], policy: .never)
        }

        // Entries cost no reload budget: the time left counts down by the minute without new data.
        // Starts at the next full minute, so all widgets tick together with the clock.
        let nextMinute = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 60).rounded(.down) * 60 + 60)
        var dates = [now] + (0..<60).map { nextMinute.addingTimeInterval(TimeInterval($0) * 60) }
        for printer in snapshot?.printers ?? [] where printer.status.isActive {
            // Exactly when a print becomes outdated, and when it should be done
            let outdated = printer.updatedDate.addingTimeInterval(WidgetSnapshotStore.outdatedAfter + 1)
            for date in [outdated, printer.etaDate].compactMap({ $0 }) where date > now && date < dates.last! {
                dates.append(date)
            }
        }
        let entries = dates.sorted().map { PrinterWidgetEntry(date: $0, snapshot: snapshot, printerUUID: printerUUID) }
        return Timeline(entries: entries, policy: .atEnd)
    }

    static var placeholder: PrinterWidgetEntry {
        let now = Date()
        let printer = WidgetPrinter(
            uuid: "placeholder", name: "Voron", status: .printing, statusLabel: "Printing",
            updatedAt: Int(now.timeIntervalSince1970), file: "voron_design_cube_v6.gcode", progress: 0.42,
            eta: Int(now.addingTimeInterval(72 * 60).timeIntervalSince1970), printDuration: 3100, layer: 42,
            totalLayers: 150, nozzle: 214.6, nozzleTarget: 215, bed: 60.1, bedTarget: 60)
        let snapshot = WidgetSnapshot(v: WidgetSnapshot.supportedVersion, supporter: true,
                                      writtenAt: Int(now.timeIntervalSince1970), colorLight: 0xFF0B3444,
                                      colorDark: 0xFF2196F3, labels: [:], printers: [printer])
        return PrinterWidgetEntry(date: now, snapshot: snapshot, printerUUID: nil)
    }
}

/// iOS 16: no configuration, shows the printer that matters most
struct StaticPrinterProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrinterWidgetEntry { PrinterWidgetTimeline.placeholder }

    func getSnapshot(in context: Context, completion: @escaping (PrinterWidgetEntry) -> Void) {
        completion(context.isPreview && WidgetSnapshotStore.read() == nil
                   ? PrinterWidgetTimeline.placeholder
                   : PrinterWidgetEntry(date: Date(), snapshot: WidgetSnapshotStore.read(), printerUUID: nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrinterWidgetEntry>) -> Void) {
        completion(PrinterWidgetTimeline.timeline(printerUUID: nil))
    }
}

// MARK: - Configuration (iOS 17+)

@available(iOS 17.0, *)
struct PrinterEntity: AppEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Printer")
    static var defaultQuery = PrinterEntityQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

@available(iOS 17.0, *)
struct PrinterEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [PrinterEntity] {
        allPrinters().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [PrinterEntity] {
        allPrinters()
    }

    private func allPrinters() -> [PrinterEntity] {
        (WidgetSnapshotStore.read()?.printers ?? []).map { PrinterEntity(id: $0.uuid, name: $0.name) }
    }
}

@available(iOS 17.0, *)
struct SelectPrinterIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Printer"
    static var description = IntentDescription("Choose the printer the widget shows.")

    /// Empty: the printer that matters most right now
    @Parameter(title: "Printer")
    var printer: PrinterEntity?
}

@available(iOS 17.0, *)
struct ConfigurablePrinterProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PrinterWidgetEntry { PrinterWidgetTimeline.placeholder }

    func snapshot(for configuration: SelectPrinterIntent, in context: Context) async -> PrinterWidgetEntry {
        let snapshot = WidgetSnapshotStore.read()
        if context.isPreview && snapshot == nil { return PrinterWidgetTimeline.placeholder }
        return PrinterWidgetEntry(date: Date(), snapshot: snapshot, printerUUID: configuration.printer?.id)
    }

    func timeline(for configuration: SelectPrinterIntent, in context: Context) async -> Timeline<PrinterWidgetEntry> {
        PrinterWidgetTimeline.timeline(printerUUID: configuration.printer?.id)
    }
}
