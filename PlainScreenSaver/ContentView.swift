//
//  ContentView.swift
//  PlainScreenSaver
//
//  Copyright © 2026 Guillaume Louel. Licensed under the MIT License.
//  Modifications copyright © 2026 shuheykoyama. Licensed under the MIT License.
//
//  Main view for the host application. The host only carries the extension;
//  scripts/install.sh registers it, so there is nothing to do here.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        Text("PlainScreenSaver is chosen in System Settings > Wallpaper > Screen Saver.")
            .padding(40)
    }
}
