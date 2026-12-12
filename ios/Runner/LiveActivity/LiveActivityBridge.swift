/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import ActivityKit
import Flutter
import Foundation
import UIKit

/// Native bridge for the print live activities (replaces the live_activities plugin).
///
/// Activities are identified by `attributes.machineUUID`, so the app can always find the activity of a machine
/// again from `Activity.activities` — even after it was killed — instead of having to remember activity ids.
///
/// Observers are attached at app launch, independent of the Dart side. Push tokens are cached and replayed
/// to Dart as soon as it starts listening, so a token update can not get lost while the engine is not ready.
final class LiveActivityBridge: LiveActivityEventsStreamHandler, LiveActivityHostApi {
    static let shared = LiveActivityBridge()

    /// Without an update for this long, the activity is marked as outdated. Same as in the backend
    private static let staleAfter: TimeInterval = 45 * 60

    private var sink: PigeonEventSink<LiveActivityEvent>?
    private var observedActivityIds = Set<String>()
    private var pushTokens: [String: String] = [:]
    private var pushToStartToken: String?
    private var observingActivityUpdates = false

    /// Attaches the Dart API once the Flutter engine exists.
    func register(with messenger: FlutterBinaryMessenger) {
        LiveActivityHostApiSetup.setUp(binaryMessenger: messenger, api: self)
        LiveActivityEventsStreamHandler.register(with: messenger, streamHandler: self)
    }

    // MARK: - LiveActivityEventsStreamHandler

    override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<LiveActivityEvent>) {
        self.sink = sink
        // Replay the current tokens, Dart might have missed them
        if let token = currentPushToStartToken() {
            sink.success(LiveActivityPushToStartTokenEvent(token: token))
        }
        guard #available(iOS 16.2, *) else { return }
        for activity in Activity<LiveActivitiesAppAttributes>.activities {
            guard let token = pushTokens[activity.id] ?? activity.pushToken.map(hexString) else { continue }
            sink.success(LiveActivityTokenEvent(activityId: activity.id, machineUUID: activity.attributes.machineUUID, token: token))
        }
    }

    override func onCancel(withArguments arguments: Any?) {
        sink = nil
    }

    // MARK: - LiveActivityHostApi

    func areActivitiesEnabled() throws -> Bool {
        guard #available(iOS 16.2, *) else { return false }
        return ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func getActivities() throws -> [LiveActivityInfoMessage] {
        guard #available(iOS 16.2, *) else { return [] }
        return Activity<LiveActivitiesAppAttributes>.activities.map { activity in
            LiveActivityInfoMessage(
                activityId: activity.id,
                machineUUID: activity.attributes.machineUUID,
                state: stateMessage(activity.activityState),
                pushToken: pushTokens[activity.id] ?? activity.pushToken.map(hexString)
            )
        }
    }

    func getPushToStartToken() throws -> String? {
        currentPushToStartToken()
    }

    func setThumbnail(machineUUID: String, fileName: String, image: FlutterStandardTypedData,
                      completion: @escaping (Result<Void, Error>) -> Void) {
        let data = image.data
        DispatchQueue.global(qos: .utility).async {
            let result = Result<Void, Error> {
                guard let directory = LiveActivityThumbnail.directory(machineUUID: machineUUID),
                      let url = LiveActivityThumbnail.url(machineUUID: machineUUID, fileName: fileName) else {
                    throw PigeonError(code: "NO_APP_GROUP", message: "App Group container is not available", details: nil)
                }
                guard let source = UIImage(data: data), let png = self.downscaled(self.trimmed(source)).pngData() else {
                    throw PigeonError(code: "INVALID_IMAGE", message: "Could not decode thumbnail", details: nil)
                }

                // Only keep the thumbnail of the current file
                try? FileManager.default.removeItem(at: directory)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try png.write(to: url, options: .atomic)
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    func setStyle(style: String) throws {
        guard let style = LiveActivityStyle(rawValue: style) else {
            throw PigeonError(code: "UNKNOWN_STYLE", message: "Unknown live activity style \(style)", details: nil)
        }
        guard LiveActivityStyle.save(style), #available(iOS 16.2, *) else { return }
        // The widget only renders again on an update
        for activity in Activity<LiveActivitiesAppAttributes>.activities
        where activity.activityState == .active || activity.activityState == .stale {
            Task { await activity.update(activity.content) }
        }
    }

    func createOrUpdate(attributes: LiveActivityAttributesMessage, content: LiveActivityContentMessage,
                        completion: @escaping (Result<String, Error>) -> Void) {
        guard #available(iOS 16.2, *) else {
            completion(.failure(PigeonError(code: "UNSUPPORTED", message: "Live activities require iOS 16.2", details: nil)))
            return
        }

        let newAttributes = LiveActivitiesAppAttributes(
            machineUUID: attributes.machineUUID,
            machineName: attributes.machineName,
            colorLight: Int(attributes.colorLight),
            colorDark: Int(attributes.colorDark),
            etaLabel: attributes.etaLabel,
            remainingLabel: attributes.remainingLabel,
            stateLabels: attributes.stateLabels
        )
        let activityContent = ActivityContent(state: contentState(content), staleDate: Date().addingTimeInterval(Self.staleAfter))

        Task { @MainActor in
            var running = self.runningActivities(of: attributes.machineUUID)

            // Static data (name, color, labels) can only be set on creation -> recreate if it changed.
            // iOS only allows that in the foreground, until then an outdated activity is better than none
            if let first = running.first, first.attributes != newAttributes,
               UIApplication.shared.applicationState == .active {
                for activity in running {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
                running = []
            }

            if let activity = running.first {
                // Should never be more than one, but older versions created duplicates
                for duplicate in running.dropFirst() {
                    await duplicate.end(nil, dismissalPolicy: .immediate)
                }
                await activity.update(activityContent)
                completion(.success(activity.id))
                return
            }

            do {
                let activity = try Activity.request(attributes: newAttributes, content: activityContent, pushType: .token)
                self.observe(activity)
                await self.dismissReplacedActivities()
                completion(.success(activity.id))
            } catch {
                completion(.failure(PigeonError(code: "LIVE_ACTIVITY_ERROR", message: "Could not start live activity",
                                                details: error.localizedDescription)))
            }
        }
    }

    func end(machineUUID: String, finalContent: LiveActivityContentMessage?, dismissImmediately: Bool,
             completion: @escaping (Result<Void, Error>) -> Void) {
        guard #available(iOS 16.2, *) else {
            completion(.success(()))
            return
        }

        let content = finalContent.map { ActivityContent(state: contentState($0), staleDate: nil) }
        Task { @MainActor in
            for activity in self.runningActivities(of: machineUUID) {
                await activity.end(content, dismissalPolicy: dismissImmediately ? .immediate : .default)
            }
            completion(.success(()))
        }
    }

    func endAllExcept(machineUUIDs: [String], completion: @escaping (Result<Void, Error>) -> Void) {
        guard #available(iOS 16.2, *) else {
            completion(.success(()))
            return
        }

        let keep = Set(machineUUIDs)
        Task { @MainActor in
            for activity in Activity<LiveActivitiesAppAttributes>.activities
            where !keep.contains(activity.attributes.machineUUID ?? "") {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            completion(.success(()))
        }
    }

    // MARK: - Observing

    /// Call from `application(_:didFinishLaunchingWithOptions:)`. Independent of the Flutter engine, which is only
    /// created with a UI scene and therefore might not exist when the app is launched in the background.
    func startObserving() {
        guard #available(iOS 16.2, *) else { return }

        for activity in Activity<LiveActivitiesAppAttributes>.activities {
            observe(activity)
        }
        Task { @MainActor in await self.dismissReplacedActivities() }

        // Also catches activities that were started via push-to-start, the app is launched in the background for them
        if #available(iOS 17.2, *), !observingActivityUpdates {
            observingActivityUpdates = true
            Task { @MainActor in
                for await activity in Activity<LiveActivitiesAppAttributes>.activityUpdates {
                    self.observe(activity)
                    await self.dismissReplacedActivities()
                }
            }
            Task { @MainActor in
                for await data in Activity<LiveActivitiesAppAttributes>.pushToStartTokenUpdates {
                    let token = self.hexString(data)
                    self.pushToStartToken = token
                    self.sink?.success(LiveActivityPushToStartTokenEvent(token: token))
                }
            }
        }
    }

    @available(iOS 16.2, *)
    private func observe(_ activity: Activity<LiveActivitiesAppAttributes>) {
        guard observedActivityIds.insert(activity.id).inserted else { return }
        let machineUUID = activity.attributes.machineUUID

        if let token = activity.pushToken {
            pushTokens[activity.id] = hexString(token)
            LiveActivityTokenUploader.upload(token: hexString(token), machineUUID: machineUUID)
        }

        Task { @MainActor in
            for await data in activity.pushTokenUpdates {
                let token = self.hexString(data)
                self.pushTokens[activity.id] = token
                LiveActivityTokenUploader.upload(token: token, machineUUID: machineUUID)
                self.sink?.success(LiveActivityTokenEvent(activityId: activity.id, machineUUID: machineUUID, token: token))
            }
        }

        Task { @MainActor in
            for await state in activity.activityStateUpdates {
                self.sink?.success(LiveActivityStateEvent(activityId: activity.id, machineUUID: machineUUID,
                                                          state: self.stateMessage(state)))
                if state == .ended || state == .dismissed {
                    self.pushTokens.removeValue(forKey: activity.id)
                    self.observedActivityIds.remove(activity.id)
                    break
                }
            }
        }
    }

    /// Removes the ended activities (complete, cancelled, error) of printers that have a running one again,
    /// otherwise the old print stays on the lock screen next to the new one until iOS dismisses it after hours
    @available(iOS 16.2, *)
    @MainActor
    private func dismissReplacedActivities() async {
        let activities = Activity<LiveActivitiesAppAttributes>.activities
        let printing = Set(activities.compactMap { activity in
            activity.activityState == .active || activity.activityState == .stale ? activity.attributes.machineUUID : nil
        })
        for activity in activities where activity.activityState == .ended {
            guard let machineUUID = activity.attributes.machineUUID, printing.contains(machineUUID) else { continue }
            NSLog("[LiveActivity] Dismissing ended activity %@ of %@, a new one is running", activity.id, machineUUID)
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    // MARK: - Helpers

    private func currentPushToStartToken() -> String? {
        guard #available(iOS 17.2, *) else { return nil }
        return pushToStartToken ?? Activity<LiveActivitiesAppAttributes>.pushToStartToken.map(hexString)
    }

    @available(iOS 16.2, *)
    private func runningActivities(of machineUUID: String) -> [Activity<LiveActivitiesAppAttributes>] {
        Activity<LiveActivitiesAppAttributes>.activities.filter {
            $0.attributes.machineUUID == machineUUID && ($0.activityState == .active || $0.activityState == .stale)
        }
    }

    /// Without its transparent border: slicers often leave a lot of it, the activity shows the object as large as possible
    private func trimmed(_ image: UIImage) -> UIImage {
        guard let cgImage = image.cgImage else { return image }
        let width = cgImage.width, height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return image }

        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 8 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        // Fully transparent, or nothing to trim
        guard maxX >= minX, maxX - minX + 1 < width || maxY - minY + 1 < height else { return image }

        let crop = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        guard let cropped = cgImage.cropping(to: crop) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }

    private func downscaled(_ image: UIImage) -> UIImage {
        let maxSize = LiveActivityThumbnail.maxPixelSize
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let factor = min(1, maxSize / max(pixelWidth, pixelHeight))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let size = CGSize(width: (pixelWidth * factor).rounded(), height: (pixelHeight * factor).rounded())
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private func contentState(_ content: LiveActivityContentMessage) -> LiveActivitiesAppAttributes.ContentState {
        LiveActivitiesAppAttributes.ContentState(
            progress: content.progress,
            eta: content.eta.map { Int($0) },
            printState: content.printState,
            file: content.file
        )
    }

    @available(iOS 16.2, *)
    private func stateMessage(_ state: ActivityState) -> LiveActivityStateMessage {
        switch state {
        case .active: return .active
        case .stale: return .stale
        case .ended: return .ended
        case .dismissed: return .dismissed
        @unknown default: return .active
        }
    }

    private func hexString(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}

/// Hands the update token of an activity to the backend, which passes it on to the companion. Native, since the app is
/// launched in the background without a Flutter engine when an activity was started via push.
///
/// Only active if `MobilerakerPushURL` is set in the Info.plist.
enum LiveActivityTokenUploader {
    private static let maxAttempts = 3

    static func upload(token: String, machineUUID: String?) {
        guard let machineUUID,
              let base = Bundle.main.object(forInfoDictionaryKey: "MobilerakerPushURL") as? String,
              let url = URL(string: base)?.appendingPathComponent("app/v1/live-activity-token"),
              let body = try? JSONSerialization.data(withJSONObject: ["machineUUID": machineUUID, "token": token])
        else { return }

        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        Task { @MainActor in
            // Keeps the app running until the token is uploaded
            var backgroundTask = UIBackgroundTaskIdentifier.invalid
            let endBackgroundTask = {
                guard backgroundTask != .invalid else { return }
                UIApplication.shared.endBackgroundTask(backgroundTask)
                backgroundTask = .invalid
            }
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "LiveActivityToken") { endBackgroundTask() }
            defer { endBackgroundTask() }

            for attempt in 1...maxAttempts {
                do {
                    let (_, response) = try await URLSession.shared.data(for: request)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    NSLog("[LiveActivity] Uploaded token of %@, status %d", machineUUID, status)
                    if (200..<500).contains(status) { return }
                } catch {
                    NSLog("[LiveActivity] Upload of token failed (attempt %d): %@", attempt, error.localizedDescription)
                }
                if attempt < maxAttempts { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            }
        }
    }
}
