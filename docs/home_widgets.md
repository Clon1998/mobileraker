# Home screen widgets (Phase 1)

Supporter feature. Design: the "Mobileraker home screen widgets" canvas (Widgets page).

## What is in Phase 1

| Widget | iOS | Android |
|---|---|---|
| Print progress (one printer) | small, medium, large; picker for the printer (iOS 17+, iOS 16 shows the printer that matters most) | resizable 2×2 → 4×2+, picker for the printer when it's added |
| Lock screen | circular, rectangular, inline (same widget as Print progress) | – (Android has no lock screen widgets) |
| StandBy | uses the small widgets, nothing extra | – |
| Printer fleet | small (summary), medium (list), large (list with thumbnails) | resizable 4×2 → 4×4 list |

Non-supporters can add the widgets, but they show a "Supporter feature" hint instead of data.
Tapping a widget opens the app on that printer (`mobileraker://widget?machine=<uuid>` on iOS, an intent extra on Android).

## How the data flows

```
printer/klippy/connection providers ──► HomeWidgetService (mobileraker_pro)
                                         │ snapshot JSON, only when something visible changed (≤ 1 write / 10 s,
                                         │ state or file changes right away, final write when the app leaves the foreground)
                                         ▼
                              HomeWidgetHostApi (Pigeon, pigeons/home_widget_api.dart in mobileraker_pro)
                     iOS: App Group file HomeWidgets/snapshot.json + WidgetCenter reload
                     Android: SharedPreferences + Glance update
```

- Code: Dart in `mobileraker_pro/lib/home_widgets/`. The native widgets have to live in the app's
  `ios/MobilrakerLiveActivity/Widgets` (same extension as the Live Activity) and
  `android/app/src/main/kotlin/com/mobileraker/widget`, since an OS extension can't come from a Dart package.
- Thumbnails: iOS shares the Live Activity's thumbnail store (App Group), so a file is only downloaded once.
- On start, the service restores the last snapshot from the native side, so printers that are not connected yet keep their last known state.
- Labels come from the app's translations (`home_widgets.*` in en/de), colors from the active theme (primary light/dark),
  so custom themes carry over.

## Freshness: what the widgets can and can't know

Widgets can't open websockets or poll Moonraker. Phase 1 only uses data the **app** already has, so:

- While the app is open (or alive in the background on Android), widgets update within ~10 s.
- When the app is closed, the widgets show the last snapshot. Time left and finish time keep counting down from the stored ETA.
  After **15 min** without an update, an active print shows **"Outdated · <time>"** instead of pretending to be live.
- The Live Activity keeps working as before. It's updated by the companion via APNs, but those pushes go to ActivityKit and
  never reach the widget extension, so the widgets can't reuse them.

## Updates while the app is closed (built)

- **iOS: from the companion's existing pushes.** Every push is sent with `mutable-content`, so iOS runs
  `MobilerakerNotificationExtention` for it. `NotificationService` first merges the push into the widget snapshot
  (`ios/Shared/WidgetPushUpdate.swift`) and reloads the widgets, then calls Awesome Notifications as before. The merge
  only reads the push and never throws, so notifications are not affected. The extension has the
  `group.mobileraker.liveactivity` App Group for this. **Enable that App Group for the extension's App ID in the Apple
  developer portal before a release** (automatic signing handles debug builds).
- What a push carries today: `content.payload.printerId`, and `content.progress` (0–100) on progress notifications.
  A progress push marks the printer as printing (unless paused), updates the progress and resets "Outdated".
- Optional keys the merge already reads, for the companion/backend to add to the notification's `payload` (Awesome
  passes it through unchanged on tap, so older apps ignore them):
  - `printState`: `printing|paused|complete|cancelled|error|standby` (labels come from the app's `state_*` texts in the snapshot)
  - `eta`: epoch seconds
  - `progress`: 0–1, for pushes that are not progress notifications
  - `file`: file name
- `xcrun simctl push` does **not** run service extensions. This path can only be tested with a real push on a device.
- **Time left counts down without updates.** iOS: the timeline has one entry per minute for the next hour, plus entries at
  the ETA and the "outdated" time (entries cost no reload budget). Android: a RemoteViews `Chronometer` counts down in
  the medium/large widget; the small one shows the absolute ETA. One inexact alarm redraws at the next ETA/outdated time.
- **Android pushes (not built):** the backend sends notification + data messages. In the background Android displays
  those itself, and app code never runs. Widgets would need a data-only message (backend change), handled natively
  before or alongside Awesome.

## Extra data channels that would be needed (not built, for discussion)

1. **Widget refresh while the app is closed**
   - **iOS 26: WidgetKit push** (APNs push type `widgets`). The companion/backend would send a small payload like the Live Activity one,
     and the extension would merge it into the snapshot. Needs: the push token from `WidgetPushHandler` synced to the machine
     (like the LA token), and the backend sending a widget push alongside the LA update.
   - **Android: FCM data message** handled natively (a `FirebaseMessagingService` or the awesome_notifications_fcm silent handler,
     which is empty today), then the snapshot is updated and Glance redrawn. The companion already sends progress notifications, so the
     payload exists; it would only need to be delivered as data, or duplicated as data.
   - Without one of these, "Outdated" is the honest state after 15 min.
2. **Camera snapshot / temperatures while closed** (Phase 2): the extension would need the printer's connection settings and credentials
   in the shared keychain / App Group to fetch them itself, within the reload budget.
3. **Interactive widgets** (Phase 2): the same credentials are needed for App Intents / Glance actions to call Moonraker.

## Why the iOS widgets live in the Live Activity extension

A Live Activity is a WidgetKit widget too. One Widget Extension can host both in its `WidgetBundle`, and that's what Apple recommends.
A second extension would need its own target, bundle id, provisioning profile and App Group entitlement, plus target membership for all
shared files, and it would add nothing at runtime. The home widgets have their own folder (`MobilrakerLiveActivity/Widgets`), and only
one line in `PrintingLiveActivity.swift` registers them. If the name is confusing, rename the target instead of splitting it.

## Pitfalls found while testing

- **Glance intents + Flutter deep linking:** Glance gives every widget's activity intent a `glance-action:` URI. Flutter's deep linking
  passes it to go_router, which shows "Page not found". `HomeWidgetBridge.stripWidgetRoute` removes it in `MainActivity` before Flutter reads it.
- **Glance after an app update:** widgets keep Glance's loading spinner until something redraws them. `HomeWidgetRefreshReceiver`
  redraws on `MY_PACKAGE_REPLACED`, time, timezone and locale changes.
- **Force-stopped app (Android):** the system doesn't deliver widget broadcasts until the app is opened again. That's expected behavior for the OS.
- **Printers never reached:** `updatedAt` is 0, and both platforms show "Open Mobileraker to refresh" instead of a 1970 date.
- **Text concatenation on iOS 16:** `Text + Text` needs `.foregroundColor`, because `.foregroundStyle` on `Text` is iOS 17+.

## Testing without adding widgets

The SwiftUI views can be rendered headlessly into PNGs: compile the widget sources plus a small `ImageRenderer` main for the simulator SDK
and run it with `xcrun simctl spawn booted`. That's handy for checking every state in light and dark at once.
Thumbnails don't show there, because the process has no App Group access.

## Open points / ideas

- The Android printer picker is a plain dialog activity (no Compose UI deps added). It could be restyled later.
- iOS 16 has no printer picker (AppIntent configuration needs iOS 17). Showing the most relevant printer is the fallback.
- Small widget styles from the design (spool, finish time) are not built yet; only the ring is.
- The Android widget picker shows only the app icon as a preview. Add `android:previewImage` (PNG screenshots), or `previewLayout` on Android 12+.
- Non-supporters still see the widgets in the picker (iOS can't hide them). On Android, the receivers could be disabled through `PackageManager`
  until the user is a supporter. The locked view is kept for now, since it also works as an upsell.
