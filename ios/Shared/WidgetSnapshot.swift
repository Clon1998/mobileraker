/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import Foundation

/// What the home screen widgets show, written by the app (`HomeWidgetService` in Dart) into the App Group.
/// Widgets can not connect to a printer, they only render the last snapshot.
/// Keys must match `HomeWidgetPrinter` in Dart and `WidgetSnapshot` on Android.
struct WidgetSnapshot: Codable, Equatable {
    static let supportedVersion = 1

    var v: Int
    /// Widgets are a supporter feature, everyone else gets a hint
    var supporter: Bool
    /// Seconds since epoch
    var writtenAt: Int
    /// Primary colors of the app's theme
    var colorLight: Int
    var colorDark: Int
    /// Texts in the app's language
    var labels: [String: String]
    /// In the order of the app
    var printers: [WidgetPrinter]

    func label(_ key: String, _ fallback: String) -> String {
        labels[key] ?? fallback
    }

    func printer(_ uuid: String?) -> WidgetPrinter? {
        guard let uuid else { return nil }
        return printers.first { $0.uuid == uuid }
    }

    /// The printer a widget without a configured printer shows: the one that matters most right now
    var mostRelevantPrinter: WidgetPrinter? {
        printers.min { $0.status.attentionRank < $1.status.attentionRank }
    }

    /// Printers by what needs attention first, then in the app's order
    var printersByAttention: [WidgetPrinter] {
        printers.enumerated()
            .sorted { ($0.element.status.attentionRank, $0.offset) < ($1.element.status.attentionRank, $1.offset) }
            .map(\.element)
    }
}

/// Mirrors `HomeWidgetStatus` in Dart
enum WidgetPrinterStatus: String, Codable {
    case printing, paused, complete, cancelled, error, standby, startup, shutdown, offline

    /// Lower needs more attention
    var attentionRank: Int {
        switch self {
        case .error, .shutdown: 0
        case .paused: 1
        case .printing: 2
        case .complete, .cancelled: 3
        case .standby, .startup: 4
        case .offline: 5
        }
    }

    var isActive: Bool { self == .printing || self == .paused }

    /// The job ended, the widget shows how it ended
    var hasEnded: Bool { self == .complete || self == .cancelled || self == .error }

    /// Whether the widgets show the job (file, thumbnail, progress). Idle printers keep the file of their last job,
    /// showing it would look like it is still being printed.
    var showsJob: Bool { isActive || hasEnded }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = WidgetPrinterStatus(rawValue: raw) ?? .offline
    }
}

struct WidgetPrinter: Codable, Equatable, Identifiable {
    var uuid: String
    var name: String
    var status: WidgetPrinterStatus
    var statusLabel: String
    /// Seconds since epoch, when the app last received data of the printer
    var updatedAt: Int
    var message: String?
    var file: String?
    var progress: Double
    /// Seconds since epoch
    var eta: Int?
    var printDuration: Int
    var layer: Int?
    var totalLayers: Int?
    var nozzle: Double?
    var nozzleTarget: Double?
    var bed: Double?
    var bedTarget: Double?

    var id: String { uuid }

    var updatedDate: Date { Date(timeIntervalSince1970: TimeInterval(updatedAt)) }

    /// False for a printer the app never reached
    var hasBeenSeen: Bool { updatedAt > 0 }

    var etaDate: Date? { eta.map { Date(timeIntervalSince1970: TimeInterval($0)) } }

    /// The file without its folder and extension
    var fileTitle: String? {
        guard let file else { return nil }
        let name = (file as NSString).lastPathComponent
        return name.lowercased().hasSuffix(".gcode") ? String(name.dropLast(6)) : name
    }

    /// The data is too old to be trusted: an active print that was not updated for a while
    func isOutdated(at date: Date) -> Bool {
        status.isActive && date.timeIntervalSince(updatedDate) > WidgetSnapshotStore.outdatedAfter
    }
}

/// Reads and writes the snapshot in the shared App Group container
enum WidgetSnapshotStore {
    /// Kinds of the widgets, to reload them
    static let progressKind = "PrintProgressWidget"
    static let fleetKind = "PrinterFleetWidget"

    /// Without an update for this long, an active print is shown as outdated
    static let outdatedAfter: TimeInterval = 15 * 60

    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: LiveActivityThumbnail.appGroupId)?
            .appendingPathComponent("HomeWidgets", isDirectory: true)
            .appendingPathComponent("snapshot.json")
    }

    static func readData() -> Data? {
        guard let url else { return nil }
        return try? Data(contentsOf: url)
    }

    static func read() -> WidgetSnapshot? {
        guard let data = readData(),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
              snapshot.v == WidgetSnapshot.supportedVersion else { return nil }
        return snapshot
    }

    static func write(_ data: Data) throws {
        guard let url else {
            throw CocoaError(.fileNoSuchFile)
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
