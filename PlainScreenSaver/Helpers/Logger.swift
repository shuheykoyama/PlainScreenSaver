//
//  Logger.swift
//  PlainScreenSaver
//
//  Copyright © 2026 Guillaume Louel. Licensed under the MIT License.
//  Modifications copyright © 2026 shuheykoyama. Licensed under the MIT License.
//

import Foundation
import os.log

/// Logging configuration shared between the host app and the screensaver extension.
///
/// Open Console.app and filter by:
///   subsystem ENDSWITH ".PlainScreenSaver"
/// to see logs from the host app and the appex extension at the same time. Every
/// log entry's category and PID make it clear which process the line came from.
enum AppexLog {
    /// The host app's bundle ID. The extension's ID is the host's plus
    /// ".Extension", so both processes log under the same subsystem whatever
    /// prefix Local.xcconfig sets.
    static let subsystem: String = {
        let id = Bundle.main.bundleIdentifier ?? "PlainScreenSaver"
        return id.hasSuffix(".Extension") ? String(id.dropLast(".Extension".count)) : id
    }()

    static func logger(_ category: String) -> Logger {
        Logger(subsystem: subsystem, category: category)
    }
}
