//
//  DateTimeUtils.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 16.09.23.
//

import SwiftUI
import WidgetKit
import Foundation


@available(iOS 16.1, *)
func colorWithRGBA(_ rgba: Int) -> Color{
    return colorWithRGBA(UInt32(rgba))
}

@available(iOS 16.1, *)
func colorWithRGBA(_ rgba: UInt32) -> Color {
    let red = CGFloat((rgba >> 16) & 0xFF) / 255.0
    let green = CGFloat((rgba >> 8) & 0xFF) / 255.0
    let blue = CGFloat(rgba & 0xFF) / 255.0
    let alpha = CGFloat((rgba >> 24) & 0xFF) / 255.0
    
    return Color(UIColor(red: red, green: green, blue: blue, alpha: alpha))
}


/// Secondary text and marks of states without their own color. [dark] is the background.
@available(iOS 16.1, *)
func mutedColor(dark: Bool) -> Color {
    dark ? colorWithRGBA(0xFFA9A9B0) : colorWithRGBA(0xFF65656B)
}

/// The dotted rest of a print that ended early
@available(iOS 16.1, *)
func dotColor(dark: Bool) -> Color {
    dark ? colorWithRGBA(0xFF6E6E73) : colorWithRGBA(0xFFA1A1A8)
}

/// Determines whether a given ETA (Estimated Time of Arrival) should be displayed as a timer.
///
/// This function checks the difference between the current date and the given ETA. If the difference
/// in hours is less than the specified delta, the function returns `true`, indicating that the ETA
/// should be displayed as a timer. Otherwise, it returns `false`.
///
/// - Parameters:
///   - eta: The estimated time of arrival as a `Date` object. This parameter is optional.
///   - delta: The threshold in hours for displaying the ETA as a timer. The default value is `3` hours.
/// - Returns: A `Bool` value indicating whether the ETA should be displayed as a timer.
///
/// The function works as follows:
/// 1. If `eta` is `nil`, the function returns `false`.
/// 2. It calculates the current date and time.
/// 3. It computes the difference in hours between the current date and the ETA.
/// 4. If the time difference is less than the specified `delta`, it returns `true`. Otherwise, it returns `false`.
///
/// - Example:
/// ```swift
/// let eta = Calendar.current.date(byAdding: .hour, value: 2, to: Date())
/// let shouldDisplay = shouldShowAsTimer(eta, delta: 3) // returns true
///
/// let eta2 = Calendar.current.date(byAdding: .hour, value: 5, to: Date())
/// let shouldDisplay2 = shouldShowAsTimer(eta2, delta: 3) // returns false
/// ```
///
/// - Note: The function uses the current calendar and locale settings.
@available(iOS 16.1, *)
func shouldShowAsTimer(_ eta: Date?, delta: Int = 3) -> Bool {
    guard let eta = eta else {
        return false
    }
    
    let currentDate = Date()
    let calendar = Calendar.current
    let timeDifference = calendar.dateComponents([.hour], from: currentDate, to: eta).hour ?? 0
    return timeDifference < delta
}




@available(iOS 16.1, *)
extension PrintActivity {
    
    var printerState: String {
        return self.state.printState ?? "printing"
    }
    
    /// There was no update for a while, so the print might not be at the shown progress anymore
    var isOutdated: Bool {
        self.isStale && (printerState == "printing" || printerState == "paused")
    }

    var outdatedLabel: String {
        self.attributes.stateLabels["stale"] ?? "Not up to date"
    }

    /// Without its folder: the companion sends the path, the app only the name
    var fileName: String {
        ((self.state.file ?? "") as NSString).lastPathComponent
    }
    
    var printProgress: Double {
        return printerState == "complete" ?  1 : self.state.progress ?? 0
    }
    
    var etaInterval: Int {
        return self.state.eta ?? -1
    }
    
    var etaDate: Date? {
        let interval = self.etaInterval
        
        if (interval > 0) {
            return Date(timeIntervalSince1970: TimeInterval(interval))
        }
        
        return nil
    }
    
    var printerColor: Int {
        return self.attributes.colorLight
    }
    
    var printerColorDark: Int {
        return self.attributes.colorDark
    }
    
    var printerName: String {
        return self.attributes.machineName
    }

    /// Opens the app on this activity's printer when the activity is tapped. Handled by the app's DeepLinkService.
    var openPrinterURL: URL? {
        guard let machineUUID = self.attributes.machineUUID,
              let encoded = machineUUID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        return URL(string: "mobileraker://printer/\(encoded)")
    }
    
    var printerStateLabel: String {
        self.attributes.stateLabels[self.printerState] ?? self.printerState.capitalized
    }
    
    var isPrinting: Bool {
        printerState == "printing"
    }

    /// The color of the printer's theme
    func accentColor(dark: Bool) -> Color {
        colorWithRGBA(dark ? printerColorDark : printerColor)
    }

    /// The color of the current state: the theme's while printing. [dark] is the background, not the system setting.
    func stateColor(dark: Bool) -> Color {
        if isOutdated { return mutedColor(dark: dark) }
        switch printerState {
        case "printing": return accentColor(dark: dark)
        case "paused": return dark ? colorWithRGBA(0xFFFFD60A) : colorWithRGBA(0xFF8F5A00)
        case "complete": return dark ? colorWithRGBA(0xFF30D158) : colorWithRGBA(0xFF1B7A35)
        case "error": return dark ? colorWithRGBA(0xFFFF6B62) : colorWithRGBA(0xFFC2271D)
        default: return mutedColor(dark: dark)
        }
    }

    var printStateColor: Color {
        stateColor(dark: true)
    }

    /// SF Symbol for the state, none while printing
    var stateSymbol: String? {
        if isOutdated { return "clock" }
        switch printerState {
        case "printing": return nil
        case "paused": return "pause.fill"
        case "complete": return "checkmark"
        case "error": return "exclamationmark"
        default: return "xmark"
        }
    }

    /// The print isn't running, or what is shown might not be up to date anymore
    var isDesaturated: Bool {
        isOutdated || !["printing", "paused", "complete"].contains(printerState)
    }

    /// Cancelled or failed: shown as what is left on the bed
    var hasEnded: Bool {
        printerState == "error" || printerState == "cancelled"
    }

    /// Printing or paused: it will go on
    var isRunning: Bool {
        printerState == "printing" || printerState == "paused"
    }

    /// The picture of the printed file, or the logo if the app did not store one
    var printImage: Image {
        thumbnail.map { Image(uiImage: $0) } ?? Image("mr_logo")
    }
    
    var remainingLabel: String {
        return self.attributes.remainingLabel
    }
    
    var etaLabel: String {
        return self.attributes.etaLabel
    }
    
    /// Thumbnail of the printed file, if the app stored one for it
    var thumbnail: UIImage? {
        if let image { return image }
        guard let machineUUID = self.attributes.machineUUID, let file = self.state.file,
              let url = LiveActivityThumbnail.url(machineUUID: machineUUID, fileName: file) else {
            return nil
        }
        return UIImage(contentsOfFile: url.path)
    }
}
