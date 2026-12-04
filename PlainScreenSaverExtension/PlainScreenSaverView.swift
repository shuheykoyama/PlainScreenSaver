//
//  PlainScreenSaverView.swift
//  PlainScreenSaverExtension
//
//  Copyright © 2026 Guillaume Louel. Licensed under the MIT License.
//  Modifications copyright © 2026 shuheykoyama. Licensed under the MIT License.
//
//  ScreenSaverView for PlainScreenSaver. It draws nothing per frame:
//  SSENeedsAnimationTimer is false in Info.plist, so animateOneFrame() is not
//  called on a timer. The image sits in its own sublayer, filled by the
//  shared SlideShow.
//

import IOSurface
import ScreenSaver
import QuartzCore

private let logger = AppexLog.logger("View")

final class PlainScreenSaverView: ScreenSaverView {

    /// Holds the image. Kept apart from the backing layer, whose contents AppKit owns.
    private let imageLayer: CALayer = {
        let layer = CALayer()
        layer.contentsGravity = .resizeAspectFill
        layer.masksToBounds = true
        layer.backgroundColor = NSColor.black.cgColor
        return layer
    }()

    /// True while this view is registered with the SlideShow.
    private var isShowing = false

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
        if isShowing {
            // Released without leaving its window: let the SlideShow notice once the weak entry is gone.
            DispatchQueue.main.async { SlideShow.shared.endSessionIfEmpty() }
        }
    }

    // MARK: - Layer Setup

    override func makeBackingLayer() -> CALayer {
        let layer = CALayer()
        layer.backgroundColor = NSColor.black.cgColor
        layer.isOpaque = true
        return layer
    }

    /// Shows `image`, or black when it is nil.
    func display(_ image: IOSurface?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contents = image
        CATransaction.commit()
    }

    // MARK: - Start and Stop
    //
    // Measured on macOS 27.2: the host calls startAnimation() once per view
    // after sizing its window, but it releases the views at the end of a
    // session without calling stopAnimation(). On macOS 26 the process exits
    // instead. So start from whichever call first finds a window and a
    // non-zero size, and stop from stopAnimation() or a nil window; both
    // paths are idempotent.

    private func startIfReady() {
        guard !isShowing, let window, bounds.width > 0, bounds.height > 0, let layer else { return }
        isShowing = true
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.frame = layer.bounds
        imageLayer.contentsScale = window.backingScaleFactor
        layer.addSublayer(imageLayer)
        CATransaction.commit()
        SlideShow.shared.add(self)
    }

    private func stop() {
        guard isShowing else { return }
        SlideShow.shared.remove(self)
        detach()
    }

    /// Drops the image and the sublayer without telling the SlideShow; it
    /// calls this itself when the screensaver stops.
    func detach() {
        isShowing = false
        display(nil)
        imageLayer.removeFromSuperlayer()
    }

    // MARK: - ScreenSaverView Overrides

    override func startAnimation() {
        logger.info("startAnimation()")
        #if DEBUG
        diagnostics.didStartAnimation(self)
        #endif
        super.startAnimation()
        startIfReady()
    }

    override func stopAnimation() {
        logger.info("stopAnimation()")
        #if DEBUG
        diagnostics.didStopAnimation(self)
        #endif
        stop()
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
        if window == nil {
            stop()
        } else {
            startIfReady()
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let window {
            imageLayer.contentsScale = window.backingScaleFactor
        }
    }

    override func layout() {
        super.layout()
        if let layer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            imageLayer.frame = layer.bounds
            CATransaction.commit()
        }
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
        startIfReady()
        needsLayout = true
    }
}
