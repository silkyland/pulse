import SwiftUI
import AppKit
import QuartzCore

// Everything that moves continuously lives here, in Core Animation. CA animations run in
// macOS's render server, so they cost Pulse almost no CPU per frame — unlike SwiftUI
// animations, which re-run the whole window's layout on every frame.

private extension Color {
    var cg: CGColor { NSColor(self).usingColorSpace(.sRGB)?.cgColor ?? NSColor(self).cgColor }
}

// MARK: - Ambient lines & particles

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
    private let lineGradient = CAGradientLayer()
    private let lineMask = CAShapeLayer()
    private let dotGradient = CAGradientLayer()
    private let dotMask = CAShapeLayer()
    private let emitter = CAEmitterLayer()
    private var module: Module?
    private var builtFor: CGSize = .zero
    private var running = true
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        lineMask.fillColor = nil
        lineMask.strokeColor = NSColor.white.cgColor
        lineMask.lineWidth = 1.1
        lineMask.lineJoin = .round
        lineGradient.mask = lineMask
        lineGradient.opacity = 0.3
        lineGradient.startPoint = CGPoint(x: 0, y: 0)
        lineGradient.endPoint = CGPoint(x: 1, y: 1)

        dotMask.fillColor = nil
        dotMask.strokeColor = NSColor.white.cgColor
        dotMask.lineWidth = 2.8
        dotMask.lineCap = .round
        dotMask.lineDashPattern = [0.1, 86]
        dotGradient.mask = dotMask
        dotGradient.opacity = 0.75
        dotGradient.startPoint = CGPoint(x: 0, y: 0)
        dotGradient.endPoint = CGPoint(x: 1, y: 1)

        stage.addSublayer(lineGradient)
        stage.addSublayer(dotGradient)
        host.addSublayer(stage)
        host.addSublayer(emitter)
        // Lines live around the hero and fade out before they reach the edges or the sidebar.
        spotlight.type = .radial
        spotlight.colors = [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0.55).cgColor, NSColor.clear.cgColor]
        spotlight.locations = [0, 0.55, 1]
        host.mask = spotlight
        fadeMask.colors = [NSColor.clear.cgColor, NSColor.white.cgColor]
        fade.mask = fadeMask
        fade.addSublayer(host)
        layer?.addSublayer(fade)
        configureEmitter()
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
        recolor(animated: animated)
    }

    override func layout() {
        super.layout()
        guard bounds.size != builtFor, bounds.width > 0 else { return }
        builtFor = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [fade, fadeMask, host, spotlight, stage, lineGradient, lineMask, dotGradient, dotMask, emitter] { l.frame = bounds }
        let (c, s) = hero
        let w = max(bounds.width, 1), h = max(bounds.height, 1)
        spotlight.startPoint = CGPoint(x: c.x / w, y: c.y / h)
        spotlight.endPoint = CGPoint(x: (c.x + s * 1.55) / w, y: (c.y + s * 1.55) / h)
        fadeMask.startPoint = CGPoint(x: 236 / w, y: 0.5)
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
            emitter.birthRate = reduceMotion ? 0 : 1
        } else {
            let t = host.convertTime(CACurrentMediaTime(), from: nil)
            host.speed = 0
            host.timeOffset = t
            emitter.birthRate = 0
        }
    }

    // MARK: Geometry

    private var hero: (c: CGPoint, s: CGFloat) {
        let sidebar: CGFloat = 236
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

        for shape in [lineMask, dotMask] {
            let from = shape.presentation()?.path ?? shape.path
            shape.removeAnimation(forKey: "morph")
            shape.removeAnimation(forKey: "breathe")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            shape.path = base
            CATransaction.commit()

            var settle: CFTimeInterval = 0
            if animated, !reduceMotion, let from {
                let spring = CASpringAnimation(keyPath: "path")
                spring.fromValue = from
                spring.toValue = base
                spring.mass = 1
                spring.stiffness = 60
                spring.damping = 13
                spring.duration = spring.settlingDuration
                shape.add(spring, forKey: "morph")
                settle = spring.duration
            }
            if !reduceMotion {
                let breathe = CABasicAnimation(keyPath: "path")
                breathe.fromValue = base
                breathe.toValue = alt
                breathe.duration = 7
                breathe.autoreverses = true
                breathe.repeatCount = .infinity
                breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                breathe.beginTime = shape.convertTime(CACurrentMediaTime(), from: nil) + settle
                shape.add(breathe, forKey: "breathe")
            }
        }

        if !reduceMotion, dotMask.animation(forKey: "flow") == nil {
            let flow = CABasicAnimation(keyPath: "lineDashPhase")
            flow.fromValue = 0
            flow.toValue = -86.1
            flow.duration = 3.2
            flow.repeatCount = .infinity
            dotMask.add(flow, forKey: "flow")
        }
        dotGradient.isHidden = reduceMotion

        let (c, s) = hero
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitter.emitterPosition = c
        switch m {
        case .overview:
            emitter.emitterShape = .circle
            emitter.emitterMode = .outline
            emitter.emitterSize = CGSize(width: s * 1.5, height: s * 1.5)
        case .processes:
            emitter.emitterShape = .line
            emitter.emitterMode = .outline
            emitter.emitterSize = CGSize(width: s * 3.4, height: 0)
        case .applications:
            emitter.emitterShape = .rectangle
            emitter.emitterMode = .outline
            emitter.emitterSize = CGSize(width: s * 1.75, height: s * 1.75)
        case .memory:
            emitter.emitterShape = .rectangle
            emitter.emitterMode = .volume
            emitter.emitterSize = CGSize(width: s * 1.9, height: s * 0.9)
        case .network:
            emitter.emitterShape = .circle
            emitter.emitterMode = .volume
            emitter.emitterSize = CGSize(width: s * 1.7, height: s * 1.7)
        }
        if reduceMotion { emitter.birthRate = 0 }
        CATransaction.commit()
    }

    private func recolor(animated: Bool) {
        guard let m = module else { return }
        let a0 = m.accent[0].cg, a1 = m.accent[1].cg
        let lineColors: [CGColor] = [a0, NSColor.white.withAlphaComponent(0.75).cgColor, a1]
        let dotColors: [CGColor] = [NSColor.white.cgColor, a0, a1]
        for (g, colors) in [(lineGradient, lineColors), (dotGradient, dotColors)] {
            if animated {
                let fade = CABasicAnimation(keyPath: "colors")
                fade.fromValue = g.presentation()?.colors ?? g.colors
                fade.toValue = colors
                fade.duration = 0.9
                fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                g.add(fade, forKey: "colors")
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            g.colors = colors
            CATransaction.commit()
        }
        emitter.setValue(a0, forKeyPath: "emitterCells.mote.color")
        emitter.setValue(NSColor.white.cgColor, forKeyPath: "emitterCells.spark.color")
    }

    // MARK: Particles

    private func configureEmitter() {
        let mote = CAEmitterCell()
        mote.name = "mote"
        mote.contents = Self.softDot
        mote.birthRate = 9
        mote.lifetime = 9
        mote.lifetimeRange = 4
        mote.velocity = 9
        mote.velocityRange = 8
        mote.yAcceleration = -2
        mote.emissionRange = .pi * 2
        mote.scale = 0.16
        mote.scaleRange = 0.1
        mote.scaleSpeed = -0.01
        mote.alphaRange = 0.4
        mote.alphaSpeed = -0.08
        mote.color = NSColor.white.cgColor

        let spark = CAEmitterCell()
        spark.name = "spark"
        spark.contents = Self.softDot
        spark.birthRate = 4
        spark.lifetime = 5
        spark.lifetimeRange = 2
        spark.velocity = 16
        spark.velocityRange = 10
        spark.emissionRange = .pi * 2
        spark.scale = 0.06
        spark.scaleRange = 0.03
        spark.alphaSpeed = -0.16
        spark.color = NSColor.white.cgColor

        emitter.emitterCells = [mote, spark]
        emitter.renderMode = .additive
        emitter.birthRate = reduceMotion ? 0 : 1
    }

    private static let softDot: CGImage? = {
        let size = 64
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let colors = [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0.35).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.3, 1]) else { return nil }
        let c = CGPoint(x: size / 2, y: size / 2)
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: CGFloat(size) / 2, options: [])
        return ctx.makeImage()
    }()
}

// MARK: - Ring gauge arc

struct RingLayer: NSViewRepresentable {
    let value: Double
    let colors: [Color]
    let lineWidth: CGFloat

    func makeNSView(context: Context) -> RingView { RingView() }
    func updateNSView(_ view: RingView, context: Context) {
        view.configure(colors: colors.map(\.cg), lineWidth: lineWidth)
        view.set(value)
    }
}

final class RingView: NSView {
    private let track = CAShapeLayer()
    private let glow = CALayer()
    private let gradient = CAGradientLayer()
    private let arc = CAShapeLayer()
    private var lineWidth: CGFloat = 16
    private var value: CGFloat = -1
    private var colors: [CGColor] = []

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        track.fillColor = nil
        track.strokeColor = NSColor.white.withAlphaComponent(0.07).cgColor
        arc.fillColor = nil
        arc.strokeColor = NSColor.white.cgColor
        arc.lineCap = .round
        arc.strokeEnd = 0
        gradient.type = .conic
        gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        gradient.endPoint = CGPoint(x: 0.5, y: 0)
        gradient.mask = arc
        glow.addSublayer(gradient)
        glow.shadowOpacity = 0.6
        glow.shadowRadius = 12
        glow.shadowOffset = .zero
        layer?.addSublayer(track)
        layer?.addSublayer(glow)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(colors new: [CGColor], lineWidth lw: CGFloat) {
        if new != colors {
            colors = new
            gradient.colors = new
            glow.shadowColor = new.last
        }
        if lw != lineWidth {
            lineWidth = lw
            needsLayout = true
        }
    }

    func set(_ v: Double) {
        let nv = CGFloat(min(max(v, 0), 1))
        guard abs(nv - value) > 0.0005 else { return }
        let from = arc.presentation()?.strokeEnd ?? arc.strokeEnd
        value = nv
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arc.strokeEnd = max(nv, 0.004)
        CATransaction.commit()
        let anim = CABasicAnimation(keyPath: "strokeEnd")
        anim.fromValue = from
        anim.toValue = arc.strokeEnd
        anim.duration = 0.8
        anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
        arc.add(anim, forKey: "end")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let b = bounds
        let r = min(b.width, b.height) / 2 - lineWidth / 2
        let c = CGPoint(x: b.midX, y: b.midY)
        let p = CGMutablePath()
        // Twelve o'clock, clockwise on screen.
        p.addArc(center: c, radius: r, startAngle: -.pi / 2, endAngle: 3 * .pi / 2, clockwise: false)
        for l in [track, arc] {
            l.frame = b
            l.path = p
            l.lineWidth = lineWidth
        }
        glow.frame = b
        gradient.frame = b
        CATransaction.commit()
    }
}

// MARK: - Live heartbeat dot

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
        dot.shadowOffset = .zero
        dot.shadowRadius = 4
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
        let green = NSColor(srgbRed: 0x4B / 255, green: 0xE3 / 255, blue: 0xA2 / 255, alpha: 1).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dot.backgroundColor = paused ? NSColor.white.withAlphaComponent(0.4).cgColor : green
        dot.shadowColor = green
        dot.shadowOpacity = paused ? 0 : 0.9
        CATransaction.commit()
        guard tick != lastTick else { return }
        lastTick = tick
        guard !paused, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let beat = CAKeyframeAnimation(keyPath: "transform.scale")
        beat.values = [1, 1.8, 1]
        beat.keyTimes = [0, 0.25, 1]
        beat.duration = 0.55
        beat.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        dot.add(beat, forKey: "beat")
    }
}
