//
//  PlainScreenSaverCore.swift
//  PlainScreenSaverExtension
//
//  Logic with no view or file-system state, compiled into the extension and
//  into the PlainScreenSaverCore Swift package so `swift test` can cover it.
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Settings read from config.json in the image folder.
struct SaverConfig: Equatable {
    enum Mode: String {
        case random
        case sequential
    }

    var mode: Mode = .random
    /// Seconds between images; 0 shows one image for the whole session.
    var interval: TimeInterval = 0

    static let `default` = SaverConfig()

    /// Parses config.json. Returns nil when the data is not a valid config, so
    /// the caller can log it and fall back to `default`. A missing key takes
    /// its default value.
    static func parse(_ data: Data) -> SaverConfig? {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else { return nil }
        var config = SaverConfig()
        if let raw = dict["mode"] {
            guard let name = raw as? String, let mode = Mode(rawValue: name) else { return nil }
            config.mode = mode
        }
        if let raw = dict["interval"] {
            // JSON booleans also bridge to NSNumber; reject them explicitly.
            guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            let seconds = number.doubleValue
            guard seconds.isFinite, seconds >= 0 else { return nil }
            config.interval = seconds
        }
        return config
    }
}

enum ImageList {
    /// Keeps the file names ImageIO can decode, skipping hidden files, and sorts
    /// them like the Finder does.
    static func filterAndSort(_ names: [String], readableTypes: Set<String> = readableTypeIdentifiers) -> [String] {
        names
            .filter { !$0.hasPrefix(".") && isImageName($0, readableTypes: readableTypes) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func isImageName(_ name: String, readableTypes: Set<String>) -> Bool {
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext) else { return false }
        return readableTypes.contains(type.identifier)
    }

    /// The type identifiers ImageIO can read on this system.
    static let readableTypeIdentifiers: Set<String> = {
        let ids = CGImageSourceCopyTypeIdentifiers() as? [String] ?? []
        return Set(ids)
    }()
}

enum Picker {
    /// A random index in 0..<count that differs from `previous` whenever
    /// there is more than one image.
    static func random<G: RandomNumberGenerator>(count: Int, previous: Int?, using rng: inout G) -> Int? {
        guard count > 0 else { return nil }
        guard count > 1, let previous, (0..<count).contains(previous) else {
            return Int.random(in: 0..<count, using: &rng)
        }
        // Draw from the count - 1 other slots, then step over `previous`.
        let draw = Int.random(in: 0..<(count - 1), using: &rng)
        return draw >= previous ? draw + 1 : draw
    }

    /// The next index in natural order, wrapping to the first.
    static func sequential(count: Int, current: Int?) -> Int? {
        guard count > 0 else { return nil }
        guard let current else { return 0 }
        return (current + 1) % count
    }
}

enum DecodeSize {
    /// Pixel size after applying the EXIF orientation: orientations 5 to 8
    /// rotate by 90 degrees, so width and height swap.
    static func oriented(width: Int, height: Int, orientation: Int) -> (width: Int, height: Int) {
        (5...8).contains(orientation) ? (height, width) : (width, height)
    }

    /// The smallest long side, in pixels, that still covers every screen with
    /// aspect fill. Never larger than the image itself: upscaling is left to
    /// the layer, so decoding past the original only wastes memory.
    static func maxPixelSize(imageWidth: Int, imageHeight: Int, screens: [CGSize]) -> Int {
        let longSide = max(imageWidth, imageHeight)
        guard imageWidth > 0, imageHeight > 0 else { return 0 }
        var needed = 0
        for screen in screens where screen.width > 0 && screen.height > 0 {
            // Aspect fill scales the image until both sides cover the screen.
            let scale = max(screen.width / CGFloat(imageWidth), screen.height / CGFloat(imageHeight))
            needed = max(needed, Int((CGFloat(longSide) * scale).rounded(.up)))
        }
        return needed == 0 ? longSide : min(needed, longSide)
    }
}
