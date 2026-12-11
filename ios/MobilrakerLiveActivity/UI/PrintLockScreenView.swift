//
//  OperationLockScreenView.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 22.07.24.
//


import WidgetKit
import SwiftUI

@available(iOS 16.1, *)
struct PrintLockScreenView: View {
    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        if #available(iOS 18.0, *) {
            AdaptiveLockScreenView(activity: activity, style: style)
        } else {
            MediumPrintLockScreenView(activity: activity, style: style)
        }
    }
}

/// The lock screen and the banner of devices without a Dynamic Island
@available(iOS 16.1, *)
struct MediumPrintLockScreenView: View {
    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        switch style {
        case .toolpath: StandardPrintLockScreenView(activity: activity)
        case .spool: SpoolPrintLockScreenView(activity: activity)
        case .minimal: MinimalPrintLockScreenView(activity: activity)
        }
    }
}

/// Apple Watch and CarPlay
@available(iOS 16.1, *)
struct SmallStyledPrintLockScreenView: View {
    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        switch style {
        case .toolpath: SmallPrintLockScreenView(activity: activity)
        case .spool: SmallSpoolPrintLockScreenView(activity: activity)
        case .minimal: SmallMinimalPrintLockScreenView(activity: activity)
        }
    }
}

@available(iOS 18.0, *)
struct AdaptiveLockScreenView: View {
    @Environment(\.activityFamily) var activityFamily

    let activity: PrintActivity
    let style: LiveActivityStyle

    var body: some View {
        switch activityFamily {
        case .small:
            SmallStyledPrintLockScreenView(activity: activity, style: style)
        case .medium:
            MediumPrintLockScreenView(activity: activity, style: style)
        @unknown default:
            MediumPrintLockScreenView(activity: activity, style: style)
        }
    }
}
