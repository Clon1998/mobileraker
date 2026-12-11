//
//  PrintJobEndView.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 22.07.24.
//

import SwiftUI
import WidgetKit

/// Either shows an ETA (Timestamp) or a Remaining  (Timer) time
@available(iOS 16.1, *)
struct PrintJobEtaView: View {
    let etaDate: Date?
    
    var delta: Int = 3

    var body: some View {
        if let eta = etaDate {
            if shouldShowAsTimer(eta, delta: delta) {
                DateTimerView(date: eta)
            } else {
                DateDisplayView(date: eta)
            }
        } else {
            Text("--")
        }

    }
}


@available(iOS 16.1, *)
#Preview {
    PrintJobEtaView(etaDate: Date.now)
}

