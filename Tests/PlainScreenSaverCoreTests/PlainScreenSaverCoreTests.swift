import CoreGraphics
import Foundation
import XCTest
@testable import PlainScreenSaverCore

final class ConfigTests: XCTestCase {
    private func parse(_ json: String) -> SaverConfig? {
        SaverConfig.parse(Data(json.utf8))
    }

    func testFullConfig() {
        XCTAssertEqual(parse(#"{"mode":"sequential","interval":30}"#), SaverConfig(mode: .sequential, interval: 30))
    }

    func testMissingKeysTakeDefaults() {
        XCTAssertEqual(parse("{}"), .default)
        XCTAssertEqual(parse(#"{"mode":"sequential"}"#), SaverConfig(mode: .sequential, interval: 0))
        XCTAssertEqual(parse(#"{"interval":2.5}"#), SaverConfig(mode: .random, interval: 2.5))
    }

    func testInvalidConfigs() {
        XCTAssertNil(parse("not json"))
        XCTAssertNil(parse("[]"))
        XCTAssertNil(parse(#"{"mode":"shuffle"}"#))
        XCTAssertNil(parse(#"{"mode":1}"#))
        XCTAssertNil(parse(#"{"interval":-1}"#))
        XCTAssertNil(parse(#"{"interval":"10"}"#))
        XCTAssertNil(parse(#"{"interval":true}"#))
    }
}

final class ImageListTests: XCTestCase {
    func testFiltersHiddenAndNonImagesAndSortsNaturally() {
        let names = ["img10.png", ".hidden.png", "config.json", "img2.JPG", "notes.txt", "img1.heic", "noext", "a.jpeg"]
        XCTAssertEqual(ImageList.filterAndSort(names), ["a.jpeg", "img1.heic", "img2.JPG", "img10.png"])
    }

    func testEmpty() {
        XCTAssertEqual(ImageList.filterAndSort([]), [])
    }
}

final class PickerTests: XCTestCase {
    func testRandomAvoidsPrevious() {
        var rng = SystemRandomNumberGenerator()
        for count in 2...5 {
            for previous in 0..<count {
                for _ in 0..<200 {
                    let index = Picker.random(count: count, previous: previous, using: &rng)!
                    XCTAssertTrue((0..<count).contains(index))
                    XCTAssertNotEqual(index, previous)
                }
            }
        }
    }

    func testRandomReachesEveryOtherIndex() {
        var rng = SystemRandomNumberGenerator()
        var seen = Set<Int>()
        for _ in 0..<500 { seen.insert(Picker.random(count: 4, previous: 1, using: &rng)!) }
        XCTAssertEqual(seen, [0, 2, 3])
    }

    func testRandomEdgeCases() {
        var rng = SystemRandomNumberGenerator()
        XCTAssertNil(Picker.random(count: 0, previous: nil, using: &rng))
        XCTAssertEqual(Picker.random(count: 1, previous: 0, using: &rng), 0)
        XCTAssertNotNil(Picker.random(count: 3, previous: nil, using: &rng))
    }

    func testSequential() {
        XCTAssertNil(Picker.sequential(count: 0, current: nil))
        XCTAssertEqual(Picker.sequential(count: 3, current: nil), 0)
        XCTAssertEqual(Picker.sequential(count: 3, current: 0), 1)
        XCTAssertEqual(Picker.sequential(count: 3, current: 2), 0)
    }
}

final class DecodeSizeTests: XCTestCase {
    func testOrientationSwapsForRotatedImages() {
        for o in [1, 2, 3, 4] { XCTAssertTrue(DecodeSize.oriented(width: 400, height: 300, orientation: o) == (400, 300)) }
        for o in [5, 6, 7, 8] { XCTAssertTrue(DecodeSize.oriented(width: 400, height: 300, orientation: o) == (300, 400)) }
    }

    func testCoversWidestAndTallestScreen() {
        let screens = [CGSize(width: 4096, height: 2560), CGSize(width: 1920, height: 1080)]
        // 8000x4000 (2:1) must reach 2560 px high on the 16:10 screen: 4000 * 0.64 = 2560 -> long side 5120.
        XCTAssertEqual(DecodeSize.maxPixelSize(imageWidth: 8000, imageHeight: 4000, screens: screens), 5120)
        // Portrait 5000x10000 must be 4096 px wide: scale 0.8192 -> long side 8192.
        XCTAssertEqual(DecodeSize.maxPixelSize(imageWidth: 5000, imageHeight: 10000, screens: screens), 8192)
    }

    func testNeverUpscales() {
        let screens = [CGSize(width: 4096, height: 2560)]
        XCTAssertEqual(DecodeSize.maxPixelSize(imageWidth: 1536, imageHeight: 1024, screens: screens), 1536)
    }

    func testDegenerateInputs() {
        XCTAssertEqual(DecodeSize.maxPixelSize(imageWidth: 0, imageHeight: 100, screens: [CGSize(width: 10, height: 10)]), 0)
        XCTAssertEqual(DecodeSize.maxPixelSize(imageWidth: 800, imageHeight: 600, screens: []), 800)
    }
}
