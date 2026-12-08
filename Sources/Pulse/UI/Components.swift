import SwiftUI
import AppKit

// MARK: Surfaces

struct CardBackground: ViewModifier {
    var padding: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                // Frosted glass: the moving lines behind a card blur instead of crossing the text.
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.035))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.03)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
            }
    }
}

extension View {
    func card(padding: CGFloat = 20) -> some View { modifier(CardBackground(padding: padding)) }
}

struct CardTitle: View {
    let title: String
    var symbol: String?
    var trailing: String?
    var body: some View {
        HStack(spacing: 8) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text2)
            }
            Text(tr(title)).font(Theme.rounded(14.5, .semibold))
            Spacer(minLength: 8)
            if let trailing {
                Text(tr(trailing)).font(.system(size: 12)).foregroundStyle(Theme.text3).monospacedDigit()
            }
        }
    }
}

struct ScreenHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr(title)).font(Theme.rounded(28, .bold))
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                    .contentTransition(.numericText())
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
                HStack(spacing: 7) {
                    HeartbeatDot(tick: monitor.tick, paused: monitor.isPaused)
                        .frame(width: 7, height: 7)
                    Text(monitor.isPaused ? tr("Paused") : tr("Live"))
                        .font(.system(size: 12, weight: .semibold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(monitor.isPaused ? tr("Resume live updates (⇧⌘P)") : tr("Freeze the numbers (⇧⌘P)"))

            Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1, height: 14)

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
        .padding(.horizontal, 13)
        .frame(height: 30)
        .background(Capsule().fill(Color.white.opacity(0.08)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1)))
    }
}

// MARK: Gauges & charts

struct RingGauge<Center: View>: View {
    let value: Double
    let colors: [Color]
    var lineWidth: CGFloat = 16
    @ViewBuilder var center: Center

    var body: some View {
        ZStack {
            RingLayer(value: value, colors: colors, lineWidth: lineWidth)
            center
        }
    }
}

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
    let colors: [Color]

    var body: some View {
        ZStack {
            SparkShape(values: values, maxValue: maxValue, closed: true)
                .fill(LinearGradient(colors: [(colors.last ?? .white).opacity(0.38), .clear],
                                     startPoint: .top, endPoint: .bottom))
            SparkShape(values: values, maxValue: maxValue, closed: false)
                .stroke(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .shadow(color: (colors.last ?? .white).opacity(0.5), radius: 4)
        }
    }
}

struct MiniBar: View {
    let value: Double
    let colors: [Color]
    var width: CGFloat? = nil
    var height: CGFloat = 5
    /// Off by default: a list of animating bars keeps SwiftUI redrawing the window.
    var animated = false

    var body: some View {
        if let width {
            bar(width)
        } else {
            GeometryReader { g in bar(g.size.width) }.frame(height: height)
        }
    }

    /// The fill slides inside a clipped track (offset, not width): animating it never
    /// triggers a layout pass, so a value change costs almost nothing to draw.
    private func bar(_ w: CGFloat) -> some View {
        let v = min(max(value, 0), 1)
        return Capsule()
            .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
            .frame(width: w, height: height)
            .offset(x: -w * (1 - v))
            .animation(animated ? Theme.tick : nil, value: v)
            .frame(width: w, height: height, alignment: .leading)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .clipShape(Capsule())
    }
}

// MARK: Controls

struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary([Color]), secondary, destructive, destructiveFilled }
    var kind: Kind
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .semibold))
            .padding(.horizontal, compact ? 12 : 18)
            .frame(height: compact ? 26 : 36)
            .foregroundStyle(foreground)
            .background { background }
            .overlay { Capsule().strokeBorder(stroke, lineWidth: 1) }
            .shadow(color: shadow, radius: 10, y: 4)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
            .contentShape(Capsule())
    }

    private var foreground: Color {
        switch kind {
        case .destructive: Color(hex: 0xFF8A9A)
        default: .white
        }
    }

    @ViewBuilder private var background: some View {
        switch kind {
        case .primary(let colors):
            Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
        case .secondary:
            Capsule().fill(Color.white.opacity(0.1))
        case .destructive:
            Capsule().fill(Color(hex: 0xFF4D6D).opacity(0.14))
        case .destructiveFilled:
            Capsule().fill(LinearGradient(colors: [Color(hex: 0xFF7A6B), Color(hex: 0xE0245E)],
                                          startPoint: .leading, endPoint: .trailing))
        }
    }

    private var stroke: Color {
        switch kind {
        case .primary, .destructiveFilled: .white.opacity(0.22)
        case .secondary: .white.opacity(0.12)
        case .destructive: Color(hex: 0xFF4D6D).opacity(0.35)
        }
    }

    private var shadow: Color {
        switch kind {
        case .primary(let colors): (colors.last ?? .clear).opacity(0.45)
        case .destructiveFilled: Color(hex: 0xE0245E).opacity(0.45)
        default: .clear
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static func pill(_ kind: PillButtonStyle.Kind, compact: Bool = false) -> PillButtonStyle {
        PillButtonStyle(kind: kind, compact: compact)
    }
}

struct Chip: View {
    let title: String
    var count: Int?
    let selected: Bool
    let accent: [Color]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(tr(title))
                if let count {
                    Text("\(count)")
                        .font(Theme.rounded(11, .semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.white.opacity(selected ? 0.25 : 0.08)))
                }
            }
            .font(.system(size: 12.5, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .foregroundStyle(selected ? Color.white : Theme.text2)
            .background {
                if selected {
                    Capsule().fill(LinearGradient(colors: accent.map { $0.opacity(0.6) },
                                                  startPoint: .leading, endPoint: .trailing))
                } else {
                    Capsule().fill(Color.white.opacity(0.06))
                }
            }
            .overlay(Capsule().strokeBorder(Color.white.opacity(selected ? 0.24 : 0.08)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.18), value: selected)
    }
}

struct SearchField: View {
    @Binding var text: String
    let prompt: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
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
        .background(Capsule().fill(Color.white.opacity(0.08)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(focus.wrappedValue ? 0.3 : 0.1)))
    }
}

struct Badge: View {
    let text: String
    var color: Color = .white
    var body: some View {
        Text(tr(text))
            .font(.system(size: 10, weight: .bold))
            .tracking(Theme.track(0.4))
            .textCase(.uppercase)
            .foregroundStyle(color.opacity(0.9))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.12)))
    }
}

struct Notice: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.warn)
                .padding(.top, 1)
            Text(text).font(.system(size: 12)).foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.warn.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.warn.opacity(0.2)))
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
    static let palette: [(UInt32, UInt32)] = [
        (0x8E9BFF, 0x5B5BD6), (0x6FD3FF, 0x2F7BD9), (0x7BE0B8, 0x1F9E8A), (0xFFB86B, 0xE0663A),
        (0xFF8FB1, 0xC2417A), (0xC59BFF, 0x7A4FD6), (0x9AA5B8, 0x566074), (0xF5D46B, 0xC9931F),
    ]

    static func symbol(for p: ProcInfo) -> String {
        if p.pid == 0 { return "cpu.fill" }
        if let path = p.path,
           path.hasPrefix("/bin/") || path.hasPrefix("/usr/bin/") || path.hasPrefix("/opt/homebrew/")
            || path.hasPrefix("/usr/local/") || path.contains("/node_modules/") {
            return "terminal.fill"
        }
        let n = p.name.lowercased()
        if n.hasSuffix("d") || n.contains("agent") || n.contains("daemon") || n.contains("service") || n.contains("helper") {
            return "gearshape.2.fill"
        }
        return "cube.fill"
    }

    static func colors(for seed: String) -> [Color] {
        var h: UInt64 = 5381
        for b in seed.utf8 { h = (h &* 33) &+ UInt64(b) }
        let pair = palette[Int(h % UInt64(palette.count))]
        return [Color(hex: pair.0), Color(hex: pair.1)]
    }
}

struct GlyphIcon: View {
    let seed: String
    let symbol: String
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(LinearGradient(colors: Glyph.colors(for: seed), startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.94))
            }
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5)
            }
            .frame(width: size, height: size)
    }
}

struct ProcessIcon: View {
    let seed: String
    let appPath: String?
    let symbol: String
    var size: CGFloat

    init(_ p: ProcInfo, size: CGFloat = 26) {
        seed = p.name
        appPath = p.appPath
        symbol = Glyph.symbol(for: p)
        self.size = size
    }

    init(group: AppGroup, size: CGFloat = 26) {
        seed = group.name
        appPath = group.id
        symbol = "app.fill"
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
            GlyphIcon(seed: seed, symbol: symbol, size: size * 0.86)
                .frame(width: size, height: size)
        }
    }
}

struct AppLogo: View {
    var size: CGFloat = 30
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: 0xFF6FD8), Color(hex: 0x8F5BFF), Color(hex: 0x3B7BFF)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .white.opacity(0.6), radius: 3)
            }
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.3), lineWidth: 0.5)
            }
            .frame(width: size, height: size)
            .shadow(color: Color(hex: 0x8F5BFF).opacity(0.6), radius: 10, y: 3)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var tint: Color?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(tr(label)).font(.system(size: 12.5)).foregroundStyle(Theme.text2)
            Spacer(minLength: 12)
            if let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(value)
                        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(tint ?? .white)
                }
                .buttonStyle(.plain)
            } else {
                Text(value)
                    .font(.system(size: 12.5, weight: .medium))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 14)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1).padding(.leading, 14)
        }
    }
}
