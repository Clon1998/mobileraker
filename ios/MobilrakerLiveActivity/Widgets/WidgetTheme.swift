/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import SwiftUI
import UIKit
import WidgetKit

/// Colors of the home widgets. Derived from the app's theme, so they look like Mobileraker and follow custom themes:
/// dark widgets sit on a deep shade of the theme's primary color, light ones on white with the primary as accent.
struct WidgetPalette {
    let dark: Bool
    /// Progress and highlights of a running print
    let accent: Color
    let background: Color
    /// Tiles and chips on the background
    let surface: Color
    let track: Color
    let text: Color
    let secondaryText: Color

    init(snapshot: WidgetSnapshot?, dark: Bool) {
        self.dark = dark
        let light = UIColor(argb: snapshot?.colorLight ?? 0xFF0B3444)
        let darkAccent = UIColor(argb: snapshot?.colorDark ?? 0xFF2196F3)
        accent = Color(dark ? darkAccent : light)
        if dark {
            let base = light.deepShade
            background = Color(base)
            surface = Color(base.mixed(with: .white, amount: 0.08))
            track = Color.white.opacity(0.16)
            text = .white
            secondaryText = Color.white.opacity(0.64)
        } else {
            background = .white
            surface = Color(UIColor.white.mixed(with: light, amount: 0.07))
            track = Color(UIColor.white.mixed(with: light, amount: 0.13))
            text = Color(UIColor(argb: 0xFF12202A))
            secondaryText = Color(UIColor(argb: 0xFF5E6E79))
        }
    }

    func color(for status: WidgetPrinterStatus) -> Color {
        switch status {
        case .printing: accent
        case .paused: Color(UIColor(argb: dark ? 0xFFF29A1F : 0xFFD87A00))
        case .complete: Color(UIColor(argb: dark ? 0xFF3DBA6A : 0xFF1F8A47))
        case .error, .shutdown: Color(UIColor(argb: dark ? 0xFFE5483B : 0xFFC62828))
        case .cancelled, .standby, .startup, .offline: secondaryText
        }
    }
}

extension UIColor {
    convenience init(argb: Int) {
        let value = UInt32(truncatingIfNeeded: argb)
        self.init(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255, alpha: CGFloat((value >> 24) & 0xFF) / 255)
    }

    /// A dark, slightly desaturated shade that keeps the hue, e.g. the navy of Mobileraker's theme
    var deepShade: UIColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return UIColor(hue: hue, saturation: min(saturation, 0.7), brightness: min(brightness, 0.24), alpha: 1)
    }

    func mixed(with other: UIColor, amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: 1)
    }
}

/// Texts and formats shared by the widgets
enum WidgetFormat {
    private static let durationFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    private static let dayTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE jj:mm")
        return formatter
    }()

    static func duration(_ seconds: TimeInterval) -> String {
        // Below a minute the formatter would return "0m"
        durationFormatter.string(from: max(seconds, 60)) ?? ""
    }

    static func remaining(until eta: Date, from now: Date) -> String {
        duration(eta.timeIntervalSince(now))
    }

    /// The time, with the weekday if it is not today
    static func time(_ date: Date, relativeTo now: Date = Date()) -> String {
        Calendar.current.isDate(date, inSameDayAs: now) ? timeFormatter.string(from: date) : dayTimeFormatter.string(from: date)
    }

    static func percent(_ progress: Double) -> String {
        "\(Int((min(max(progress, 0), 1) * 100).rounded(.down)))%"
    }

    static func temperature(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded()))°" } ?? "–"
    }

    /// A target of 0 means the heater is off
    static func temperature(_ value: Double?, target: Double?) -> String {
        guard let target, target > 0 else { return temperature(value) }
        return "\(temperature(value)) / \(Int(target.rounded()))°"
    }
}

/// Opens the app on the printer
func printerURL(_ uuid: String) -> URL? {
    var components = URLComponents()
    components.scheme = "mobileraker"
    components.host = "widget"
    components.queryItems = [URLQueryItem(name: "machine", value: uuid)]
    return components.url
}

extension View {
    /// The widget's background, iOS 17 needs it as container background (removed in StandBy and tinted modes)
    @ViewBuilder
    func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { color }
        } else {
            background(color)
        }
    }

}

extension WidgetSnapshot {
    /// When the app last had data of the printer. A printer it never reached has no time.
    func lastSeen(_ printer: WidgetPrinter, relativeTo now: Date) -> String {
        guard printer.hasBeenSeen else { return label("open_app", "Open Mobileraker to refresh") }
        return "\(label("last_seen", "Last seen")) \(WidgetFormat.time(printer.updatedDate, relativeTo: now))"
    }
}
