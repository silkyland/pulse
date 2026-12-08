import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Module: String, CaseIterable, Identifiable {
    case overview, processes, applications, memory, network
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: tr("Overview")
        case .processes: tr("Processes")
        case .applications: tr("Applications")
        case .memory: tr("Memory")
        case .network: tr("Network")
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.needle.fill"
        case .processes: "cpu.fill"
        case .applications: "square.grid.2x2.fill"
        case .memory: "memorychip.fill"
        case .network: "network"
        }
    }

    var accent: [Color] {
        switch self {
        case .overview: [Color(hex: 0xFF6FD8), Color(hex: 0x8F5BFF)]
        case .processes: [Color(hex: 0x45E3FF), Color(hex: 0x3B7BFF)]
        case .applications: [Color(hex: 0x5CFFC1), Color(hex: 0x13B6A0)]
        case .memory: [Color(hex: 0xFFC15C), Color(hex: 0xFF4D6D)]
        case .network: [Color(hex: 0x6BFFE4), Color(hex: 0x7B61FF)]
        }
    }

    var mesh: [Color] {
        let hex: [UInt32]
        switch self {
        case .overview:
            hex = [0x1A0B3A, 0x2C0F5E, 0x170A35,
                   0x3B1170, 0x6A1C8E, 0x30105F,
                   0x110727, 0x3A0F56, 0x1D0B40]
        case .processes:
            hex = [0x06122B, 0x0B2452, 0x071A3D,
                   0x0B2E6B, 0x1450A6, 0x0A2A60,
                   0x050F24, 0x0C2B5E, 0x06163A]
        case .applications:
            hex = [0x041A17, 0x07302A, 0x05231F,
                   0x0A4038, 0x0F6553, 0x0A3A33,
                   0x03140F, 0x08342C, 0x041C17]
        case .memory:
            hex = [0x1E0A10, 0x3A0F1C, 0x250B14,
                   0x5A1A22, 0x8C3326, 0x4A1420,
                   0x170709, 0x3F1218, 0x1E080D]
        case .network:
            hex = [0x061A2A, 0x0A2B45, 0x0B1638,
                   0x0D3A5C, 0x1D4C8C, 0x231A5E,
                   0x04121F, 0x0A2840, 0x100C2E]
        }
        return hex.map { Color(hex: $0) }
    }
}

enum Theme {
    static let meshPoints: [SIMD2<Float>] = [
        [0, 0], [0.5, 0], [1, 0],
        [0, 0.5], [0.62, 0.42], [1, 0.5],
        [0, 1], [0.45, 1], [1, 1],
    ]
    static let text2 = Color.white.opacity(0.64)
    static let text3 = Color.white.opacity(0.42)
    static let hairline = Color.white.opacity(0.08)
    static let good = Color(hex: 0x4BE3A2)
    static let warn = Color(hex: 0xFFC15C)
    static let bad = Color(hex: 0xFF5A6E)
    static let panel = Color(hex: 0x171324)

    /// Every live-data animation. Short on purpose: it must finish well before the next
    /// reading, or the window never stops redrawing and Pulse itself burns CPU.
    static let tick = Animation.easeOut(duration: 0.35)
    /// Letter-spacing for small caps labels. Thai script must not be letter-spaced:
    /// it splits vowels and tone marks away from their consonants.
    static func track(_ v: CGFloat) -> CGFloat { Localizer.shared.lang == .thai ? 0 : v }

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Calm at low load, warm when busy, hot when pegged.
    static func load(_ fraction: Double) -> [Color] {
        switch fraction {
        case ..<0.5: [Color(hex: 0x45E3FF), Color(hex: 0x3B7BFF)]
        case ..<0.8: [Color(hex: 0xFFD66B), Color(hex: 0xFF9F43)]
        default: [Color(hex: 0xFF8A65), Color(hex: 0xFF4D6D)]
        }
    }
}

struct ModuleBackground: View {
    let module: Module
    var ambient = false

    var body: some View {
        ZStack {
            ForEach(Module.allCases) { m in
                layer(m).opacity(m == module ? 1 : 0)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: module)
        .overlay { if ambient { AmbientBackdrop(module: module) } }
    }

    private func layer(_ m: Module) -> some View {
        ZStack {
            MeshGradient(width: 3, height: 3, points: Theme.meshPoints, colors: m.mesh)
            RadialGradient(colors: [m.accent[1].opacity(0.32), .clear],
                           center: UnitPoint(x: 0.88, y: 0.02), startRadius: 0, endRadius: 560)
            RadialGradient(colors: [m.accent[0].opacity(0.14), .clear],
                           center: UnitPoint(x: 0.22, y: 1.05), startRadius: 0, endRadius: 640)
        }
    }
}
