import SwiftUI
import AppKit

// MARK: Surfaces

extension View {
    func surface(_ fill: Color = Theme.card, radius: CGFloat = Theme.cardRadius) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline))
    }

    func card(padding: CGFloat = 20) -> some View { self.padding(padding).glass() }

    /// Liquid Glass on macOS 26, a plain translucent surface before that. Pass `liquid: false`
    /// for long scrolling content with an opaque pinned header, which has to match its body.
    func glass(radius: CGFloat = Theme.cardRadius, liquid: Bool = true) -> some View {
        modifier(GlassSurface(radius: radius, liquid: liquid))
    }
}

/// Drawn behind the content, so switching material never resets the content's state.
private struct GlassSurface: ViewModifier {
    let radius: CGFloat
    let liquid: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    // macOS turns glass light grey in inactive windows, which breaks a dark-only design.
    @Environment(\.appearsActive) private var active

    func body(content: Content) -> some View {
        content.background {
            if #available(macOS 26, *), liquid, active, !opaque {
                // `.clear` keeps the thin background lines visible; `.regular` frosts them away.
                // The tint holds text contrast.
                Color.clear.glassEffect(.clear.tint(Theme.card.opacity(Theme.glassOpacity)),
                                        in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            } else {
                Color.clear.surface(Theme.card.opacity(opaque ? 1 : Theme.glassOpacity), radius: radius)
            }
        }
    }
}

struct CardTitle: View {
    let title: String
    var trailing: String?
    var body: some View {
        HStack(spacing: 8) {
            Text(tr(title)).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text2)
            Spacer(minLength: 8)
            if let trailing {
                Text(tr(trailing)).font(.system(size: 12)).foregroundStyle(Theme.text3).monospacedDigit()
            }
        }
        .frame(height: 20)
    }
}

struct ScreenHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr(title)).font(.system(size: 28, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                    .monospacedDigit()
            }
            Spacer(minLength: 16)
            trailing
            LiveControl()
        }
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

// MARK: Live indicator

struct LiveControl: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        @Bindable var monitor = monitor
        HStack(spacing: 10) {
            Button {
                monitor.isPaused.toggle()
            } label: {
                HStack(spacing: 8) {
                    HeartbeatDot(tick: monitor.tick, paused: monitor.isPaused)
                        .frame(width: 7, height: 7)
                    Text(monitor.isPaused ? tr("Paused") : tr("Live"))
                        .font(.system(size: 12, weight: .medium))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(monitor.isPaused ? tr("Resume live updates (⇧⌘P)") : tr("Freeze the numbers (⇧⌘P)"))

            Rectangle().fill(Theme.hairline).frame(width: 1, height: 16)

            Menu {
                Picker(tr("Update every"), selection: $monitor.interval) {
                    Text(tr("1 second")).tag(1.0)
                    Text(tr("2 seconds")).tag(2.0)
                    Text(tr("5 seconds")).tag(5.0)
                }
                .pickerStyle(.inline)
            } label: {
                Text(tr("{1}s", Int(monitor.interval))).font(.system(size: 12, weight: .medium)).monospacedDigit()
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(tr("How often Pulse takes a reading"))
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
        .glass(radius: Theme.controlRadius)
    }
}

// MARK: Charts

struct SparkShape: Shape {
    var values: [Double]
    var maxValue: Double
    var closed: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1, maxValue > 0 else { return path }
        let step = rect.width / CGFloat(values.count - 1)
        let pts = values.enumerated().map { i, v in
            CGPoint(x: CGFloat(i) * step,
                    y: rect.maxY - CGFloat(min(v / maxValue, 1)) * (rect.height - 2) - 1)
        }
        path.move(to: pts[0])
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i]
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            path.addQuadCurve(to: mid, control: a)
            if i == pts.count - 1 { path.addQuadCurve(to: b, control: b) }
        }
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

struct Sparkline: View {
    let values: [Double]
    let maxValue: Double
    var color: Color = Theme.ink
    var filled = true

    var body: some View {
        ZStack {
            if filled {
                SparkShape(values: values, maxValue: maxValue, closed: true).fill(color.opacity(0.12))
            }
            SparkShape(values: values, maxValue: maxValue, closed: false)
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}

/// The strip chart. The grid is the paper: it feeds left together with the trace, one step
/// per reading, and the pen rests at the right edge on the newest value.
struct StripRecorder: View {
    /// Fractions of 1, oldest first.
    let total: [Double]
    let system: [Double]
    /// Readings taken so far. Drives the paper feed and hides history that never happened.
    let tick: Int

    private static let gutter: CGFloat = 52
    private static let inset: CGFloat = 8
    private static let minor = 5, major = 15

    var body: some View {
        Canvas { ctx, size in
            let n = total.count
            guard n > 1, system.count == n else { return }
            let w = size.width - Self.gutter, top = Self.inset, h = size.height - 2 * Self.inset
            func x(_ i: Int) -> CGFloat { w * CGFloat(i) / CGFloat(n - 1) }
            func y(_ v: Double) -> CGFloat { top + h * (1 - CGFloat(min(max(v, 0), 1))) }

            var fine = Path(), bold = Path()
            for step in 0...10 {
                let ly = y(Double(step) / 10)
                let line = Path { $0.move(to: CGPoint(x: 0, y: ly)); $0.addLine(to: CGPoint(x: w, y: ly)) }
                if step % 5 == 0 { bold.addPath(line) } else { fine.addPath(line) }
            }
            for i in 0..<n {
                let reading = tick + i - (n - 1) + Self.major * n
                guard reading % Self.minor == 0 else { continue }
                let line = Path { $0.move(to: CGPoint(x: x(i), y: top)); $0.addLine(to: CGPoint(x: x(i), y: top + h)) }
                if reading % Self.major == 0 { bold.addPath(line) } else { fine.addPath(line) }
            }
            ctx.stroke(fine, with: .color(Theme.text.opacity(0.045)), lineWidth: 1)
            ctx.stroke(bold, with: .color(Theme.text.opacity(0.11)), lineWidth: 1)

            for v in [0.0, 0.5, 1.0] {
                ctx.draw(Text(verbatim: "\(Int(v * 100))%").font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text3),
                         at: CGPoint(x: size.width, y: y(v)), anchor: .trailing)
            }

            // The very first reading has nothing to compare with and is always 0.
            let first = min(max(0, n - tick + 1), n - 1)
            func trace(_ values: [Double]) -> Path {
                Path { p in
                    for i in first..<n {
                        let pt = CGPoint(x: x(i), y: y(values[i]))
                        if i == first { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
            }
            var area = trace(total)
            area.addLine(to: CGPoint(x: x(n - 1), y: y(0)))
            area.addLine(to: CGPoint(x: x(first), y: y(0)))
            area.closeSubpath()
            ctx.fill(area, with: .color(Theme.ink.opacity(0.1)))
            ctx.stroke(trace(system), with: .color(Theme.bar), style: StrokeStyle(lineWidth: 1.25, lineJoin: .round))
            ctx.stroke(trace(total), with: .color(Theme.ink), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

            let pen = CGPoint(x: x(n - 1), y: y(total[n - 1]))
            ctx.fill(Path(ellipseIn: CGRect(x: pen.x - 7, y: pen.y - 7, width: 14, height: 14)), with: .color(Theme.card))
            ctx.fill(Path(ellipseIn: CGRect(x: pen.x - 4, y: pen.y - 4, width: 8, height: 8)), with: .color(Theme.ink))
        }
        .accessibilityElement()
        .accessibilityLabel(tr("Processor load"))
        .accessibilityValue(Fmt.percent((total.last ?? 0) * 100))
    }
}

struct MemorySegment: Identifiable {
    let id: String
    let bytes: UInt64
    let color: Color
    let explain: String

    static func all(_ s: SystemSnapshot) -> [MemorySegment] {
        [
            .init(id: "App Memory", bytes: s.memApp, color: Theme.ink, explain: "In use by your apps right now"),
            .init(id: "Wired", bytes: s.memWired, color: Color(hex: 0xC9C9CE), explain: "Reserved by macOS — can't be freed"),
            .init(id: "Compressed", bytes: s.memCompressed, color: Color(hex: 0x8B8B92), explain: "Squeezed to make room for more"),
            .init(id: "Cached Files", bytes: s.memCached, color: Color(hex: 0x55555B), explain: "Recent files, handed back instantly when needed"),
            .init(id: "Free", bytes: s.memFree, color: Color(hex: 0x2E2E32), explain: "Not in use"),
        ]
    }
}

struct MemoryBar: View {
    let sys: SystemSnapshot
    var height: CGFloat = 8
    var radius: CGFloat = 4

    var body: some View {
        let segments = MemorySegment.all(sys)
        let total = max(Double(segments.reduce(0) { $0 + $1.bytes }), 1)
        GeometryReader { g in
            let room = g.size.width - 2 * CGFloat(segments.count - 1)
            HStack(spacing: 2) {
                ForEach(segments) { s in
                    Rectangle().fill(s.color).frame(width: max(room * Double(s.bytes) / total, 0))
                }
            }
        }
        .frame(height: height)
        .background(Theme.track)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct MiniBar: View {
    let value: Double
    var color: Color = Theme.bar
    var width: CGFloat? = nil
    var height: CGFloat = 4

    var body: some View {
        if let width {
            bar(width)
        } else {
            GeometryReader { g in bar(g.size.width) }.frame(height: height)
        }
    }

    private func bar(_ w: CGFloat) -> some View {
        let v = min(max(value, 0), 1)
        return Rectangle()
            .fill(Theme.track)
            .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: w * v) }
            .frame(width: w, height: height)
            .clipShape(RoundedRectangle(cornerRadius: height / 2))
    }
}

// MARK: Controls

struct ControlButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive, destructiveFilled }
    var kind: Kind
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 6 : Theme.controlRadius, style: .continuous)
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .medium))
            .padding(.horizontal, compact ? 12 : 16)
            .frame(height: compact ? 24 : 36)
            .foregroundStyle(foreground)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(kind == .primary || kind == .destructiveFilled ? .clear : Theme.hairline))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Theme.ease, value: configuration.isPressed)
            .contentShape(shape)
    }

    private var foreground: Color {
        switch kind {
        case .primary: Theme.page
        case .secondary: Theme.text
        case .destructive: Theme.bad
        case .destructiveFilled: .white
        }
    }

    private var fill: Color {
        switch kind {
        case .primary: Theme.text
        case .secondary, .destructive: Theme.raised
        case .destructiveFilled: Theme.badFill
        }
    }
}

extension ButtonStyle where Self == ControlButtonStyle {
    static func control(_ kind: ControlButtonStyle.Kind, compact: Bool = false) -> ControlButtonStyle {
        ControlButtonStyle(kind: kind, compact: compact)
    }
}

/// One choice out of a few: filters, sort orders, the language.
struct Segmented<Value: Hashable>: View {
    struct Option { let value: Value; let title: String; var count: Int? }
    let options: [Option]
    @Binding var selection: Value
    var stretch = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { o in
                let on = selection == o.value
                Button { selection = o.value } label: {
                    HStack(spacing: 6) {
                        Text(o.title).foregroundStyle(on ? Theme.text : Theme.text2)
                        if let count = o.count {
                            Text(verbatim: "\(count)").monospacedDigit().foregroundStyle(Theme.text3)
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: stretch ? .infinity : nil)
                    .frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(on ? Theme.raised : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .surface(radius: Theme.controlRadius)
        .fixedSize(horizontal: !stretch, vertical: true)
        .animation(Theme.ease, value: selection)
    }
}

struct SearchField: View {
    @Binding var text: String
    let prompt: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Theme.text3)
            TextField(tr(prompt), text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused(focus)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.text3)
                }
                .buttonStyle(.plain)
            } else {
                Text(tr("⌘F")).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text3)
            }
        }
        .padding(.horizontal, 12)
        .frame(width: 260, height: 32)
        .glass(radius: Theme.controlRadius)
        .overlay {
            if focus.wrappedValue {
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).strokeBorder(Theme.ink)
            }
        }
    }
}

struct Badge: View {
    let text: String
    var color: Color = Theme.text2
    var body: some View {
        Text(tr(text))
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.raised))
    }
}

struct Notice: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(Theme.warn)
                .padding(.top, 2)
            Text(text).font(.system(size: 12)).foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface()
    }
}

// MARK: Icons

@MainActor
final class IconStore {
    static let shared = IconStore()
    private var cache: [String: NSImage] = [:]

    func icon(forApp path: String) -> NSImage {
        if let i = cache[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        i.size = NSSize(width: 128, height: 128)
        cache[path] = i
        return i
    }
}

enum Glyph {
    static func symbol(for p: ProcInfo) -> String {
        if p.pid == 0 { return "cpu" }
        if let path = p.path,
           path.hasPrefix("/bin/") || path.hasPrefix("/usr/bin/") || path.hasPrefix("/opt/homebrew/")
            || path.hasPrefix("/usr/local/") || path.contains("/node_modules/") {
            return "terminal"
        }
        let n = p.name.lowercased()
        if n.hasSuffix("d") || n.contains("agent") || n.contains("daemon") || n.contains("service") || n.contains("helper") {
            return "gearshape"
        }
        return "cube"
    }
}

/// Stand-in for processes without an app icon. Neutral, so real app icons carry the colour.
struct GlyphIcon: View {
    let symbol: String
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
            .fill(Theme.raised)
            .overlay { Image(systemName: symbol).font(.system(size: size * 0.46)).foregroundStyle(Theme.text2) }
            .frame(width: size, height: size)
    }
}

struct ProcessIcon: View {
    let appPath: String?
    let symbol: String
    var size: CGFloat

    init(_ p: ProcInfo, size: CGFloat = 26) {
        appPath = p.appPath
        symbol = Glyph.symbol(for: p)
        self.size = size
    }

    init(group: AppGroup, size: CGFloat = 26) {
        appPath = group.id
        symbol = "app"
        self.size = size
    }

    var body: some View {
        if let appPath {
            Image(nsImage: IconStore.shared.icon(forApp: appPath))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            GlyphIcon(symbol: symbol, size: size * 0.86)
                .frame(width: size, height: size)
        }
    }
}

/// The logo's geometry, in the coordinates of Resources/logo/pulse-mark.svg: a P drawn as one
/// recorder trace, with the pen resting where the line ends.
enum PulseMark {
    static let bounds = CGRect(x: 285, y: 284, width: 454, height: 456)
    static let lineWidth: CGFloat = 80
    static let pen = CGRect(x: 511, y: 505, width: 130, height: 130)

    static let trace: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 325, y: 700))
        p.addArc(tangent1End: CGPoint(x: 421, y: 700), tangent2End: CGPoint(x: 421, y: 324), radius: 31)
        p.addArc(tangent1End: CGPoint(x: 421, y: 324), tangent2End: CGPoint(x: 576, y: 324), radius: 49)
        p.addLine(to: CGPoint(x: 576, y: 324))
        p.addArc(center: CGPoint(x: 576, y: 447), radius: 123, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
        return p
    }()

    /// One-colour version for the menu bar. A gap around the pen keeps it readable without colour.
    @MainActor static let menuBarImage: NSImage = {
        let side: CGFloat = 15
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.scaleBy(x: side / bounds.height, y: side / bounds.height)
            ctx.translateBy(x: -bounds.minX, y: -bounds.minY)
            ctx.addPath(trace)
            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.round)
            ctx.strokePath()
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: pen.insetBy(dx: -28, dy: -28))
            ctx.setBlendMode(.normal)
            ctx.fillEllipse(in: pen)
            return true
        }
        image.isTemplate = true
        return image
    }()
}

struct AppLogo: View {
    var size: CGFloat = 24
    var body: some View {
        Canvas { ctx, canvas in
            let b = PulseMark.bounds
            ctx.scaleBy(x: canvas.height / b.height, y: canvas.height / b.height)
            ctx.translateBy(x: -b.minX, y: -b.minY)
            ctx.stroke(Path(PulseMark.trace), with: .color(Theme.text),
                       style: StrokeStyle(lineWidth: PulseMark.lineWidth, lineCap: .round, lineJoin: .round))
            ctx.fill(Path(ellipseIn: PulseMark.pen), with: .color(Theme.ink))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var tint: Color?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(tr(label)).font(.system(size: 13)).foregroundStyle(Theme.text2)
            Spacer(minLength: 12)
            if let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(value)
                        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .medium))
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(tint ?? Theme.text)
                }
                .buttonStyle(.plain)
            } else {
                Text(value)
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }
}
