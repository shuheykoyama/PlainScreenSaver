//
//  PlainSaverView.swift
//  PlainSaverExtension
//
//  Copyright © 2026 Guillaume Louel. Licensed under the MIT License.
//
//  ScreenSaverView for PlainSaver. It draws nothing per frame:
//  SSENeedsAnimationTimer is false in Info.plist, so animateOneFrame() is not
//  called on a timer, and the content is a static layer.
//

import ScreenSaver
import QuartzCore

private let logger = AppexLog.logger("View")

final class PlainSaverView: ScreenSaverView {

    #if DEBUG
    private let diagnostics = ViewDiagnostics()
    #endif

    override init?(frame: NSRect, isPreview: Bool) {
        logger.info("init(frame: \(NSStringFromRect(frame), privacy: .public), isPreview: \(isPreview))")
        super.init(frame: frame, isPreview: isPreview)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    deinit {
        logger.info("deinit")
    }

    // MARK: - Layer Setup

    override func makeBackingLayer() -> CALayer {
        let layer = CALayer()
        // shortcut: a fixed colour stands in for the image, so a working view is
        // told apart from a black failure screen; phase 3 replaces it.
        layer.backgroundColor = NSColor.systemTeal.cgColor
        layer.isOpaque = true
        return layer
    }

    // MARK: - ScreenSaverView Overrides
    //
    // Measured on macOS 27.2: the host calls startAnimation() once per view
    // after sizing its window, but it releases the views at the end of a
    // session without calling stopAnimation(). On macOS 26 the process exits
    // instead. Work started here must therefore also start and stop from
    // viewDidMoveToWindow() (the last call a released view receives, with a
    // nil window) and be idempotent.

    override func startAnimation() {
        logger.info("startAnimation()")
        #if DEBUG
        diagnostics.didStartAnimation(self)
        #endif
        super.startAnimation()
    }

    override func stopAnimation() {
        logger.info("stopAnimation()")
        #if DEBUG
        diagnostics.didStopAnimation(self)
        #endif
        super.stopAnimation()
    }

    override func animateOneFrame() {
        super.animateOneFrame()
        #if DEBUG
        diagnostics.didAnimateFrame()
        #endif
    }

    // MARK: - View Lifecycle

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        logger.info("viewDidMoveToWindow() hasWindow=\(self.window != nil)")
        #if DEBUG
        diagnostics.logGeometry(self, "viewDidMoveToWindow")
        #endif
    }

    override func layout() {
        super.layout()
        #if DEBUG
        diagnostics.logGeometryIfChanged(self, "layout")
        #endif
    }

    // The host attaches the window at zero size and resizes it a few
    // milliseconds later (see remoteViewSizeChanged in the view controller).
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        #if DEBUG
        diagnostics.logGeometry(self, "setFrameSize")
        #endif
    }
}
