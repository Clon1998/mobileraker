//
//  NotificationService.swift
//  MobilerakerNotificationExtention
//
//  Created by Patrick Schmidt on 05.01.24.
//

import UserNotifications
import WidgetKit
import awesome_notifications_fcm

@available(iOS 10.0, *)
class NotificationService: DartAwesomeServiceExtension {

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        // Home widgets learn about the printer from the push too. Only reads the push and never throws, so the
        // notification is delivered by Awesome Notifications exactly as before.
        if WidgetPushUpdate.handle(request.content.userInfo), #available(iOS 14.0, *) {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.progressKind)
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.fleetKind)
        }
        super.didReceive(request, withContentHandler: contentHandler)
    }
}
