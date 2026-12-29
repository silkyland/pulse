import SwiftUI
import AppKit
import QuartzCore

// MARK: - Background lines

/// One drawing per screen: orbits, waves, frames, platters, a globe. Single-weight hairlines
/// in the text colour, so they read as engraving on the housing and never compete with data.

struct AmbientBackdrop: NSViewRepresentable {
    let module: Module
    func makeNSView(context: Context) -> AmbientView { AmbientView() }
    func updateNSView(_ view: AmbientView, context: Context) { view.show(module) }
}

/// The unit-space drawings each screen morphs into. Every family returns the same number of
/// lines and points, which is what lets Core Animation morph one into another.
enum AmbientShapes {
    static let lines = 9
    static let samples = 160

    static func point(_ m: Module, line i: Int, t: Double, phase ph: Double) -> CGPoint {
        let fi = Double(i)
        let a = 2 * Double.pi * t
        switch m {
        case .overview:                       // atom orbits
            let r = 0.40 + 0.075 * fi
            let rot = (fi * 21 + ph * 12) * .pi / 180
            let x = r * cos(a), y = r * (0.33 + 0.028 * fi) * sin(a)
            return CGPoint(x: x * cos(rot) - y * sin(rot), y: x * sin(rot) + y * cos(rot))
        case .processes:                      // signal waves
            let x = -1.75 + 3.5 * t
            let env = exp(-x * x / 1.1)
            let y = (fi - 4) * 0.085 + env * (0.2 + 0.03 * Double(i % 3))
                * sin(2 * .pi * (t * 3 + fi * 0.07 + ph * 0.3))
            return CGPoint(x: x, y: y)
        case .applications:                   // nested squircles
            let r = 0.2 + 0.088 * fi
            let n = 4.6
            let c = cos(a), s = sin(a)
            let x = r * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
            let y = r * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
            let rot = (fi * 4 - 16 + ph * 6) * .pi / 180
            return CGPoint(x: x * cos(rot) - y * sin(rot), y: x * sin(rot) + y * cos(rot))
        case .memory:                         // stacked platters
            let y0 = (fi - 4) * 0.105 + ph * 0.025 * sin(fi * 1.7)
            let rx = 0.98 - abs(fi - 4) * 0.055
            return CGPoint(x: rx * cos(a), y: y0 + 0.12 * sin(a))
        case .network:                        // a globe that turns
            let R = 0.82
            if i < 5 {
                let lambda = -1.25 + 0.62 * fi + ph * 0.45
                return CGPoint(x: R * sin(lambda) * cos(a), y: R * sin(a))
            }
            let lat = [-0.95, -0.35, 0.35, 0.95][i - 5]
            return CGPoint(x: R * cos(lat) * cos(a), y: R * sin(lat) + R * cos(lat) * sin(a) * 0.16)
        }
    }
}

final class AmbientView: NSView {
    private let fade = CALayer()
    private let fadeMask = CAGradientLayer()
    private let host = CALayer()
    private let spotlight = CAGradientLayer()
    private let stage = CALayer()
    private let lines = CAShapeLayer()
    private let signals = CAShapeLayer()
    private var module: Module?
    private var builtFor: CGSize = .zero
    private var running = true
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        lines.fillColor = nil
        lines.strokeColor = NSColor(Theme.text.opacity(0.17)).cgColor
        lines.lineWidth = 1
        lines.lineJoin = .round

        signals.fillColor = nil
        signals.strokeColor = NSColor(Theme.ink.opacity(0.8)).cgColor
        signals.lineWidth = 2.5
        signals.lineCap = .round
        signals.lineDashPattern = [0.1, 172]

        stage.addSublayer(lines)
        stage.addSublayer(signals)
        host.addSublayer(stage)
        // Lines live around the hero and fade out before they reach the edges or the sidebar.
        spotlight.type = .radial
        spotlight.colors = [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0.55).cgColor, NSColor.clear.cgColor]
        spotlight.locations = [0, 0.55, 1]
        host.mask = spotlight
        fadeMask.colors = [NSColor.clear.cgColor, NSColor.white.cgColor]
        fade.mask = fadeMask
        fade.addSublayer(host)
        layer?.addSublayer(fade)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    deinit { NotificationCenter.default.removeObserver(self) }

    // MARK: Lifecycle

    func show(_ m: Module) {
        guard m != module else { return }
        let animated = module != nil
        module = m
        rebuild(animated: animated)
    }

    override func layout() {
        super.layout()
        guard bounds.size != builtFor, bounds.width > 0 else { return }
        builtFor = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [fade, fadeMask, host, spotlight, stage, lines, signals] { l.frame = bounds }
        let (c, s) = hero
        let w = max(bounds.width, 1), h = max(bounds.height, 1)
        spotlight.startPoint = CGPoint(x: c.x / w, y: c.y / h)
        spotlight.endPoint = CGPoint(x: (c.x + s * 1.55) / w, y: (c.y + s * 1.55) / h)
        fadeMask.startPoint = CGPoint(x: 240 / w, y: 0.5)
        fadeMask.endPoint = CGPoint(x: 340 / w, y: 0.5)
        CATransaction.commit()
        rebuild(animated: false)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: window)
        occlusionChanged()
    }

    /// Nothing moves while the window can't be seen.
    @objc private func occlusionChanged() {
        setRunning(window?.occlusionState.contains(.visible) ?? false)
    }

    private func setRunning(_ on: Bool) {
        guard running != on else { return }
        running = on
        if on {
            let paused = host.timeOffset
            host.speed = 1
            host.timeOffset = 0
            host.beginTime = 0
            host.beginTime = host.convertTime(CACurrentMediaTime(), from: nil) - paused
        } else {
            let t = host.convertTime(CACurrentMediaTime(), from: nil)
            host.speed = 0
            host.timeOffset = t
        }
    }

    // MARK: Geometry

    private var hero: (c: CGPoint, s: CGFloat) {
        let sidebar: CGFloat = 240
        let w = max(bounds.width - sidebar, 1)
        return (CGPoint(x: sidebar + w * 0.68, y: bounds.height * 0.3), min(w, bounds.height) * 0.44)
    }

    private func path(_ m: Module, phase: Double) -> CGPath {
        let (c, s) = hero
        let p = CGMutablePath()
        let n = AmbientShapes.samples
        for i in 0..<AmbientShapes.lines {
            for k in 0..<n {
                let u = AmbientShapes.point(m, line: i, t: Double(k) / Double(n - 1), phase: phase)
                let pt = CGPoint(x: c.x + u.x * s, y: c.y - u.y * s)
                if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
        return p
    }

    private func rebuild(animated: Bool) {
        guard let m = module, bounds.width > 0 else { return }
        let base = path(m, phase: 0)
        let alt = path(m, phase: 1)

        for shape in [lines, signals] {
            let from = shape.presentation()?.path ?? shape.path
            shape.removeAnimation(forKey: "morph")
            shape.removeAnimation(forKey: "breathe")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            shape.path = base
            CATransaction.commit()

            var settle: CFTimeInterval = 0
            if animated, !reduceMotion, let from {
                let morph = CABasicAnimation(keyPath: "path")
                morph.fromValue = from
                morph.toValue = base
                morph.duration = 0.5
                morph.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
                shape.add(morph, forKey: "morph")
                settle = morph.duration
            }
            if !reduceMotion {
                let breathe = CABasicAnimation(keyPath: "path")
                breathe.fromValue = base
                breathe.toValue = alt
                breathe.duration = 12
                breathe.autoreverses = true
                breathe.repeatCount = .infinity
                breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                breathe.beginTime = shape.convertTime(CACurrentMediaTime(), from: nil) + settle
                shape.add(breathe, forKey: "breathe")
            }
        }

        if !reduceMotion, signals.animation(forKey: "flow") == nil {
            let flow = CABasicAnimation(keyPath: "lineDashPhase")
            flow.fromValue = 0
            flow.toValue = -172.1
            flow.duration = 9
            flow.repeatCount = .infinity
            signals.add(flow, forKey: "flow")
        }
        signals.isHidden = reduceMotion
    }
}

// MARK: - Live heartbeat dot

/// Beats once per reading, so it only moves when new data arrives. Core Animation runs it
/// in the render server, which keeps the window from redrawing.
struct HeartbeatDot: NSViewRepresentable {
    let tick: Int
    let paused: Bool
    func makeNSView(context: Context) -> HeartbeatView { HeartbeatView() }
    func updateNSView(_ view: HeartbeatView, context: Context) { view.update(tick: tick, paused: paused) }
}

final class HeartbeatView: NSView {
    private let dot = CALayer()
    private var lastTick = -1

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        dot.cornerRadius = 3.5
        layer?.addSublayer(dot)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var intrinsicContentSize: NSSize { NSSize(width: 7, height: 7) }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dot.frame = bounds
        CATransaction.commit()
    }

    func update(tick: Int, paused: Bool) {
        let green = NSColor(Theme.good).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dot.backgroundColor = paused ? NSColor.white.withAlphaComponent(0.4).cgColor : green
        CATransaction.commit()
        guard tick != lastTick else { return }
        lastTick = tick
        guard !paused, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let beat = CAKeyframeAnimation(keyPath: "transform.scale")
        beat.values = [1, 1.4, 1]
        beat.keyTimes = [0, 0.25, 1]
        beat.duration = 0.55
        beat.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        dot.add(beat, forKey: "beat")
    }
}
