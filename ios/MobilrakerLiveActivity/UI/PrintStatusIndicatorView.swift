//
//  DynamicIslandTrailing.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 02.06.24.
//

import SwiftUI
import WidgetKit
import Foundation


@available(iOS 16.1, *)
struct PrintStatusIndicatorView: View {
    let activity: PrintActivity
    let widthHeight: Double;
    let progressLineWidth: Double;
    
    var body: some View {
        
        switch(activity.printerState) {
        case "complete":
            createStatusImage(systemName: "checkmark.circle")
        case "paused":
            createStatusImage(systemName: "pause.circle")
        case "error":
            createStatusImage(systemName: "exclamationmark.triangle")
        case "cancelled":
            createStatusImage(systemName: "xmark.circle")
        default:
            CircularProgressView(progress: activity.printProgress, widthHeight: widthHeight, lineWidth: progressLineWidth, color_int: UInt32(activity.printerColorDark))
        }
    }
    
    @ViewBuilder
    private func createStatusImage(systemName: String) -> some View {
        Image(systemName: systemName)
            .resizable()
            .frame(width: widthHeight, height: widthHeight)
            .foregroundColor(colorWithRGBA(activity.printerColorDark))
    }
}
