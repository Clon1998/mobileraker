/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import Foundation

/// Keeps the home widgets fresh while the app is closed: merges what a companion push says about a printer into the
/// widget snapshot. Runs in the notification service extension, which iOS starts for every push.
///
/// Only reads the push. It never changes the notification, Awesome Notifications still handles it as before.
enum WidgetPushUpdate {
    /// What a push can tell about a printer. Only the printer id and progress are sent today; the other fields are
    /// optional keys in the notification's payload, so older companions and the app's tap handling are not affected.
    struct Update: Equatable {
        var printerId: String
        /// 0...1
        var progress: Double?
        var status: WidgetPrinterStatus?
        /// Seconds since epoch
        var eta: Int?
        var file: String?
    }

    /// Reads the update of a push, nil if it is not about a printer
    static func parse(_ userInfo: [AnyHashable: Any]) -> Update? {
        let content = flattened(userInfo)
        guard let printerId = content["content.payload.printerId"], !printerId.isEmpty else { return nil }

        var update = Update(printerId: printerId)
        // Progress notifications carry 0-100, a payload value would be 0-1
        if let percent = content["content.progress"].flatMap(Double.init) {
            update.progress = min(max(percent / 100, 0), 1)
        }
        if let progress = content["content.payload.progress"].flatMap(Double.init) {
            update.progress = min(max(progress, 0), 1)
        }
        update.status = content["content.payload.printState"].flatMap(WidgetPrinterStatus.init(rawValue:))
        update.eta = content["content.payload.eta"].flatMap(Double.init).map { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
        update.file = content["content.payload.file"].flatMap { $0.isEmpty ? nil : $0 }
        return update
    }

    /// Applies the update to the snapshot. Returns nil if nothing visible changed or the printer is unknown
    /// (a printer that is not in the app yet has no name to show).
    static func apply(_ update: Update, to snapshot: WidgetSnapshot, now: Date = Date()) -> WidgetSnapshot? {
        guard snapshot.supporter,
              let index = snapshot.printers.firstIndex(where: { $0.uuid == update.printerId }) else { return nil }
        var printer = snapshot.printers[index]

        // A progress notification is only sent while printing
        let status = update.status ?? (update.progress != nil && printer.status != .paused ? .printing : nil)
        if let status, status != printer.status {
            printer.status = status
            printer.statusLabel = snapshot.labels["state_\(status.rawValue)"] ?? printer.statusLabel
            // The app's message belongs to the previous state
            printer.message = nil
        }
        if let file = update.file, file != printer.file {
            printer.file = file
            printer.layer = nil
            printer.totalLayers = nil
        }
        if let progress = update.progress { printer.progress = progress }
        if printer.status == .complete { printer.progress = 1 }
        if let eta = update.eta { printer.eta = eta }
        if !printer.status.isActive { printer.eta = nil }
        printer.updatedAt = Int(now.timeIntervalSince1970)

        var result = snapshot
        result.printers[index] = printer
        result.writtenAt = Int(now.timeIntervalSince1970)
        return result
    }

    /// Updates the stored snapshot. Returns true if the widgets have to be reloaded.
    @discardableResult
    static func handle(_ userInfo: [AnyHashable: Any], now: Date = Date()) -> Bool {
        guard let update = parse(userInfo),
              let snapshot = WidgetSnapshotStore.read(),
              let updated = apply(update, to: snapshot, now: now),
              let data = try? JSONEncoder().encode(updated) else { return false }
        do {
            try WidgetSnapshotStore.write(data)
            return true
        } catch {
            return false
        }
    }

    /// FCM data as `content.a.b` keys. Version 2 messages are flat already, version 1 has `content` as JSON text.
    private static func flattened(_ userInfo: [AnyHashable: Any]) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in userInfo {
            guard let key = key as? String else { continue }
            if key == "content", let text = value as? String,
               let data = text.data(using: .utf8),
               let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                flatten(object, prefix: "content", into: &result)
            } else if let text = value as? String {
                result[key] = text
            } else if let number = value as? NSNumber {
                result[key] = number.stringValue
            }
        }
        return result
    }

    private static func flatten(_ object: [String: Any], prefix: String, into result: inout [String: String]) {
        for (key, value) in object {
            let path = "\(prefix).\(key)"
            switch value {
            case let nested as [String: Any]: flatten(nested, prefix: path, into: &result)
            case let text as String: result[path] = text
            case let number as NSNumber: result[path] = number.stringValue
            default: break
            }
        }
    }
}
