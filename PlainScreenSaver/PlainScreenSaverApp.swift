//
//  PlainScreenSaverApp.swift
//  PlainScreenSaver
//
//  Copyright © 2026 Guillaume Louel. Licensed under the MIT License.
//  Modifications copyright © 2026 shuheykoyama. Licensed under the MIT License.
//
//  Host application for the screensaver extension. The host app exists so the
//  .appex can be bundled and registered with pluginkit; macOS does not load
//  appex bundles that aren't embedded inside an application.
//

import SwiftUI

@main
struct PlainScreenSaverApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
