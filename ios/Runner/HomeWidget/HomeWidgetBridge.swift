/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import Flutter
import Foundation
import UIKit
import WidgetKit

/// Native side of `HomeWidgetService`: stores the snapshot the widgets render and opens the printer of a tapped widget.
final class HomeWidgetBridge: NSObject, HomeWidgetHostApi, FlutterSceneLifeCycleDelegate {
    static let shared = HomeWidgetBridge()

    /// Widgets open `mobileraker://widget?machine=<uuid>`
    private static let urlHost = "widget"

    /// Tapped before Dart was ready, it asks for it once it is
    private var launchMachine: String?
    private var flutterApi: HomeWidgetFlutterApi?

    func register(with messenger: FlutterBinaryMessenger) {
        HomeWidgetHostApiSetup.setUp(binaryMessenger: messenger, api: self)
        flutterApi = HomeWidgetFlutterApi(binaryMessenger: messenger)
    }

    // MARK: - HomeWidgetHostApi

    func setSnapshot(json: String) throws {
        guard let data = json.data(using: .utf8) else { return }
        // Reloading costs the widgets' daily budget, only do it if something changed
        if WidgetSnapshotStore.readData() == data { return }
        try WidgetSnapshotStore.write(data)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.progressKind)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.fleetKind)
    }

    func getSnapshot() throws -> String? {
        WidgetSnapshotStore.readData().flatMap { String(data: $0, encoding: .utf8) }
    }

    func hasThumbnail(machineUUID: String, fileName: String) throws -> Bool {
        guard let url = LiveActivityThumbnail.url(machineUUID: machineUUID, fileName: fileName) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    func setThumbnail(machineUUID: String, fileName: String, image: FlutterStandardTypedData,
                      completion: @escaping (Result<Void, Error>) -> Void) {
        // Shared with the live activity: both show the thumbnail of the current file
        LiveActivityBridge.shared.setThumbnail(machineUUID: machineUUID, fileName: fileName, image: image, completion: completion)
    }

    func takeLaunchMachine() throws -> String? {
        defer { launchMachine = nil }
        return launchMachine
    }

    // MARK: - FlutterSceneLifeCycleDelegate

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions?) -> Bool {
        handle(connectionOptions?.urlContexts ?? [])
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
        handle(URLContexts)
    }

    private func handle(_ contexts: Set<UIOpenURLContext>) -> Bool {
        for context in contexts {
            guard let components = URLComponents(url: context.url, resolvingAgainstBaseURL: false),
                  components.scheme == "mobileraker", components.host == Self.urlHost else { continue }
            guard let machine = components.queryItems?.first(where: { $0.name == "machine" })?.value else { return true }
            launchMachine = machine
            // Dart might not listen yet (cold start), then it takes the machine on startup
            flutterApi?.openMachine(machineUUID: machine) { [weak self] result in
                if case .success = result { self?.launchMachine = nil }
            }
            return true
        }
        return false
    }
}
