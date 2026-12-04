//
//  SlideShow.swift
//  PlainScreenSaverExtension
//
//  One slide show shared by every view in the process: the folder is read
//  once per session, each image is decoded once at the largest size any
//  screen needs and copied into an IOSurface, and the same surface goes to
//  all views. Everything is released when the last view leaves. Main thread
//  only, except decoding.
//

import AppKit
import ImageIO
import IOSurface

private let logger = AppexLog.logger("SlideShow")

final class SlideShow {
    static let shared = SlideShow()

    private let views = NSHashTable<PlainScreenSaverView>.weakObjects()
    private let decodeQueue = DispatchQueue(label: "com.shuheykoyama.PlainScreenSaver.decode", qos: .userInitiated)

    // Session state, reset by endSession().
    private var files: [URL] = []
    private var config = SaverConfig.default
    private var index: Int?
    private var image: IOSurface?
    private var timer: DispatchSourceTimer?
    /// Bumped on every new image request and at session end, so a decode that
    /// finishes late cannot overwrite a newer image or outlive the session.
    private var generation = 0

    private init() {
        // Measured on macOS 26: after an unlock the host sometimes leaves the
        // process alive without detaching or stopping its views, so nothing
        // above ever runs. The system-wide stop notification still arrives.
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screensaver.didstop"), object: nil, queue: .main
        ) { [weak self] _ in
            self?.stopAll()
        }
    }

    /// Detaches every view and ends the session. A view that the host starts
    /// again later registers afresh through its usual start path.
    private func stopAll() {
        let attached = views.allObjects
        views.removeAllObjects()
        attached.forEach { $0.detach() }
        endSessionIfEmpty()
        logger.notice("screensaver did stop: detached \(attached.count) views")
    }

    // MARK: - Views

    func add(_ view: PlainScreenSaverView) {
        views.add(view)
        if views.allObjects.count == 1 {
            startSession()
        } else {
            // Later screens join with whatever is already on screen.
            view.display(image)
        }
    }

    func remove(_ view: PlainScreenSaverView) {
        views.remove(view)
        endSessionIfEmpty()
    }

    /// For views released without remove(): their weak entries are gone by now.
    func endSessionIfEmpty() {
        if views.allObjects.isEmpty, timer != nil || image != nil || !files.isEmpty {
            endSession()
        }
    }

    // MARK: - Session

    private func startSession() {
        let folder = Self.imageFolder()
        config = Self.loadConfig(in: folder)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        files = ImageList.filterAndSort(names).map { folder.appendingPathComponent($0) }
        logger.notice("session start: \(self.files.count) images, mode=\(self.config.mode.rawValue, privacy: .public) interval=\(self.config.interval)")

        showNext()
        if config.interval > 0, files.count > 1 {
            let timer = DispatchSource.makeTimerSource(queue: .main)
            // A wide leeway lets the system batch the wake-up with other work.
            let leeway = DispatchTimeInterval.milliseconds(Int(max(1, config.interval * 0.1) * 1000))
            timer.schedule(deadline: .now() + config.interval, repeating: config.interval, leeway: leeway)
            timer.setEventHandler { [weak self] in self?.showNext() }
            timer.resume()
            self.timer = timer
        }
    }

    private func endSession() {
        timer?.cancel()
        timer = nil
        generation += 1
        files = []
        index = nil
        image = nil
        logger.notice("session end")
    }

    private func showNext() {
        switch config.mode {
        case .random:
            var rng = SystemRandomNumberGenerator()
            index = Picker.random(count: files.count, previous: index, using: &rng)
        case .sequential:
            index = Picker.sequential(count: files.count, current: index)
        }
        guard let index else {
            logger.notice("no images; showing black")
            broadcast(nil)
            return
        }

        generation += 1
        let requested = generation
        let url = files[index]
        let screens = Self.screenPixelSizes()
        decodeQueue.async { [weak self] in
            // Drop the CGImage as soon as its pixels are in the surface.
            let decoded = autoreleasepool { Self.decode(url, screens: screens).flatMap(Self.makeSurface) }
            DispatchQueue.main.async {
                guard let self, requested == self.generation else { return }
                if let decoded {
                    logger.notice("showing \(url.lastPathComponent, privacy: .public) decoded \(decoded.width)x\(decoded.height)")
                } else {
                    logger.error("cannot decode \(url.lastPathComponent, privacy: .public); showing black")
                }
                self.broadcast(decoded)
            }
        }
    }

    private func broadcast(_ newImage: IOSurface?) {
        image = newImage
        for view in views.allObjects {
            view.display(newImage)
        }
    }

    // MARK: - Helpers

    /// ~/Pictures/PlainScreenSaver under the real home: NSHomeDirectory() and the
    /// pictures directory API both point into the sandbox container.
    private static func imageFolder() -> URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Pictures/PlainScreenSaver", isDirectory: true)
    }

    private static func loadConfig(in folder: URL) -> SaverConfig {
        let url = folder.appendingPathComponent("config.json")
        guard let data = try? Data(contentsOf: url) else { return .default }
        guard let config = SaverConfig.parse(data) else {
            logger.error("config.json is invalid; using the defaults")
            return .default
        }
        return config
    }

    private static func screenPixelSizes() -> [CGSize] {
        NSScreen.screens.map { screen in
            let scale = screen.backingScaleFactor
            return CGSize(width: screen.frame.width * scale, height: screen.frame.height * scale)
        }
    }

    /// Decodes straight to the size the screens need, with the EXIF
    /// orientation applied, instead of loading the full image first.
    private static func decode(_ url: URL, screens: [CGSize]) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let orientation = props[kCGImagePropertyOrientation] as? Int ?? 1
        let size = DecodeSize.oriented(width: width, height: height, orientation: orientation)
        let maxPixel = DecodeSize.maxPixelSize(imageWidth: size.width, imageHeight: size.height, screens: screens)
        guard maxPixel > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Copies the pixels into a BGRA IOSurface. Core Animation shows a surface
    /// as is, whereas it keeps its own copy of a CGImage, so this halves the
    /// memory held while an image is on screen (measured with footprint).
    private static func makeSurface(_ image: CGImage) -> IOSurface? {
        // BGRA needs an RGB colour space; anything else is converted to sRGB.
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let surface = IOSurface(properties: [
            .width: image.width,
            .height: image.height,
            .pixelFormat: 0x4247_5241, // 'BGRA'
            .bytesPerElement: 4,
        ]) else { return nil }
        surface.lock(options: [], seed: nil)
        defer { surface.unlock(options: [], seed: nil) }
        guard let context = CGContext(
            data: surface.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: surface.bytesPerRow, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        // Tag the pixels so they are colour-matched like the original image.
        if let plist = space.copyPropertyList() {
            IOSurfaceSetValue(surface, kIOSurfaceColorSpace, plist)
        }
        return surface
    }
}
