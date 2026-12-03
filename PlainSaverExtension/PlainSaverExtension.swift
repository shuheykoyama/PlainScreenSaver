//
//  PlainSaverExtension.swift
//  PlainSaverExtension
//
//  Copyright © 2026 Guillaume Louel. Licensed under the MIT License.
//
//  Principal class for the screensaver extension. Specified as
//  NSExtensionPrincipalClass in Info.plist as
//  `$(PRODUCT_MODULE_NAME).PlainSaverExtension`.
//
//  Following Apple's own screensavers (e.g. Arabesque.appex), this class stays
//  minimal: it implements only init() and lets the framework drive the lifecycle.
//

import Foundation
import ImageIO
import ScreenSaver

private let logger = AppexLog.logger("Extension")

@objc(PlainSaverExtension)
class PlainSaverExtension: ScreenSaverExtension {

    @objc override init() {
        logger.info("PlainSaverExtension.init() PID=\(ProcessInfo.processInfo.processIdentifier, privacy: .public)")
        super.init()
        // When several copies of the extension are registered with pluginkit
        // (an old build in /Applications and a new one in DerivedData), the
        // system may load the one you did not expect. This path tells which.
        logger.info("loaded from \(Bundle(for: type(of: self)).bundlePath, privacy: .public)")
        #if DEBUG
        AppexDiagnostics.runOnce()
        #endif
        Self.probeImageFolder()
    }

    // shortcut: phase 2 probe that only logs whether the sandbox can read the
    // image folder; phase 3 replaces it with the real loader.
    private static func probeImageFolder() {
        // NSHomeDirectory() is the sandbox container, so take the real home from the user database.
        guard let pw = getpwuid(getuid()) else {
            logger.error("probe: getpwuid failed")
            return
        }
        let home = String(cString: pw.pointee.pw_dir)
        let folder = URL(fileURLWithPath: home).appendingPathComponent("Pictures/PlainSaver")
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first?.path ?? "nil"
        logger.notice("probe: home=\(home, privacy: .public) picturesDirectory=\(pictures, privacy: .public)")
        do {
            let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            logger.notice("probe: listed \(names.count) entries in \(folder.path, privacy: .public)")
            // Listing alone does not prove file reads, so open one image and read its size.
            guard let first = names.sorted().first(where: { !$0.hasPrefix(".") }) else { return }
            let url = folder.appendingPathComponent(first)
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
                let w = props[kCGImagePropertyPixelWidth] ?? "?"
                let h = props[kCGImagePropertyPixelHeight] ?? "?"
                logger.notice("probe: read \(first, privacy: .public) \(String(describing: w), privacy: .public)x\(String(describing: h), privacy: .public)")
            } else {
                logger.error("probe: could not read \(first, privacy: .public)")
            }
        } catch {
            logger.error("probe: cannot list \(folder.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    deinit {
        logger.info("PlainSaverExtension.deinit")
    }
}
