import AppKit
import QuartzCore

/// One speed setting controls the whole interaction. A saved zero still means Instant.
struct Motion {
    static let standard = 212
    let factor: Double

    let spring: Spring

    init(milliseconds: Int, reduce: Bool, spring: Spring = .natural) {
        self.spring = spring
        factor = reduce ? 0 : Double(max(0, min(milliseconds, 320))) / Double(Self.standard)
    }

    static var current: Motion { ClipPreferences.load().motion }

    var opening: Double { 0.212 * factor }
    var closing: Double { 0.115 * factor }
    var highlight: Double { 0.174 * factor }
    var preview: Double { 0.295 * factor }
    var search: Double { 0.185 * factor }
    var detail: Double { 0.125 * factor }

    // Scale about the actual caret near the top or bottom edge. The model layer
    // remains at its final size so keyboard input works from the first frame.
    func present(_ view: NSView, at pivot: CGPoint, closing isExit: Bool = false) {
        guard let layer = view.layer else { return }
        layer.removeAnimation(forKey: "clip.presentation")
        let duration = isExit ? closing : opening
        guard duration > 0 else { return }
        let center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        let direction: CGFloat = pivot.y > center.y ? 1 : -1
        func transform(_ scale: CGFloat, _ shift: CGFloat) -> NSValue {
            var t = CATransform3DMakeScale(scale, scale, 1)
            t.m41 = (pivot.x - center.x) * (1 - scale)
            t.m42 = (pivot.y - center.y) * (1 - scale) + direction * shift
            return NSValue(caTransform3D: t)
        }
        let shape = CAKeyframeAnimation(keyPath: "transform")
        let opacity = CABasicAnimation(keyPath: "opacity")
        if isExit {
            shape.values = [transform(1, 0), transform(0.964, 5)]
            shape.timingFunctions = [CAMediaTimingFunction(name: .easeIn)]
            opacity.fromValue = 1
            opacity.toValue = 0
        } else {
            shape.values = [transform(0.944, 6), transform(spring.peak, spring == .soft ? 0 : -0.65), transform(1, 0)]
            shape.keyTimes = [0, 0.72, 1]
            shape.timingFunctions = [CAMediaTimingFunction(controlPoints: 0.22, 0.78, 0.28, 1),
                                     CAMediaTimingFunction(name: .easeInEaseOut)]
            opacity.fromValue = 0.15
            opacity.toValue = 1
        }
        shape.duration = duration
        opacity.duration = isExit ? duration : duration * 0.50
        let group = CAAnimationGroup()
        group.animations = [shape, opacity]
        group.duration = duration
        if isExit {
            group.fillMode = .forwards
            group.isRemovedOnCompletion = false
        }
        layer.add(group, forKey: "clip.presentation")
    }

    func reveal(_ view: NSView, searchField: Bool = false) {
        guard let layer = view.layer else { return }
        layer.removeAnimation(forKey: "clip.reveal")
        guard factor > 0 else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.3
        fade.toValue = 1
        let movement = CABasicAnimation(keyPath: "transform")
        if searchField {
            var t = CATransform3DMakeScale(0.88, 1, 1)
            t.m41 = -view.bounds.width * 0.06
            movement.fromValue = NSValue(caTransform3D: t)
        } else {
            movement.fromValue = NSValue(caTransform3D: CATransform3DMakeTranslation(0, 2, 0))
        }
        movement.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        let group = CAAnimationGroup()
        group.duration = searchField ? search : detail
        fade.duration = group.duration
        movement.duration = group.duration
        group.animations = [fade, movement]
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(group, forKey: "clip.reveal")
    }
}

/// Interpolate live layout rather than scaling glyphs. The display link only
/// runs during a transition and can be interrupted at the current frame.
final class LayoutMotion: NSObject {
    private var link: CADisplayLink?
    private var watchdog: Timer?
    private var lastFrame: CFTimeInterval = 0
    private var update: ((CGFloat) -> Void)?
    private var start: CFTimeInterval = 0
    private var duration: TimeInterval = 0
    var active: Bool { link != nil }

    func stop() {
        watchdog?.invalidate()
        watchdog = nil
        link?.invalidate()
        link = nil
        update = nil
    }

    func run(in view: NSView, for seconds: Double, update: @escaping (CGFloat) -> Void) {
        stop()
        guard seconds > 0, view.window?.isVisible == true else { update(1); return }
        self.update = update
        start = CACurrentMediaTime()
        duration = seconds
        let driver = view.displayLink(target: self, selector: #selector(step(_:)))
        link = driver
        driver.add(to: .main, forMode: .common)
        // A newly ordered or occluded panel can miss display callbacks. Keep
        // layout moving in that interval and always deliver the final frame.
        lastFrame = start
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self, self.watchdog === timer else { timer.invalidate(); return }
            let now = CACurrentMediaTime()
            if now - self.lastFrame > 0.032 || now - self.start >= self.duration {
                self.render(at: now)
            }
        }
        watchdog = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func step(_ driver: CADisplayLink) {
        guard driver === link else { return }
        lastFrame = CACurrentMediaTime()
        render(at: lastFrame)
    }

    private func render(at time: CFTimeInterval) {
        let t = min(1, max(0, (time - start) / duration))
        let render = update
        if t >= 1 { stop() }
        render?(1 - pow(1 - t, 4))
    }
}

/// The real panel gives up keyboard focus immediately. Only an inert, in-memory
/// copy of our own view is visible for the short exit animation.
final class ExitPanel: NSPanel {
    private let picture = NSImageView()
    private var cleanup: Timer?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        isReleasedWhenClosed = false
        isRestorable = false
        hasShadow = true
        ignoresMouseEvents = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let root = NSView()
        root.wantsLayer = true
        contentView = root
        picture.wantsLayer = true
        picture.imageScaling = .scaleAxesIndependently
        picture.layer?.cornerRadius = 17
        picture.layer?.cornerCurve = .continuous
        picture.layer?.masksToBounds = true
        root.addSubview(picture)
    }

    func finish() {
        cleanup?.invalidate()
        cleanup = nil
        orderOut(nil)
        picture.layer?.removeAllAnimations()
        picture.image = nil
    }

    func play(_ view: NSView, pivot: CGPoint, motion: Motion) {
        guard motion.closing > 0, let host = view.window,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        finish()
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmap)
        setFrame(host.frame, display: false)
        level = host.level
        picture.frame = view.bounds
        picture.image = image
        motion.present(picture, at: pivot, closing: true)
        orderFrontRegardless()
        let timer = Timer(timeInterval: motion.closing, repeats: false) { [weak self] _ in self?.finish() }
        cleanup = timer
        RunLoop.main.add(timer, forMode: .common)
    }
}
