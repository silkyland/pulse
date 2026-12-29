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
        case .overview: "gauge.with.needle"
        case .processes: "cpu"
        case .applications: "square.grid.2x2"
        case .memory: "memorychip"
        case .network: "network"
        }
    }
}

/// Pulse looks like a strip-chart recorder: graphite housing, one ink, and colour only
/// where a reading needs attention.
enum Theme {
    // Surfaces, deepest to highest. Depth comes from these steps, not from shadows.
    static let sidebar = Color(hex: 0x0F0F10)
    static let page = Color(hex: 0x141415)
    static let card = Color(hex: 0x19191B)
    /// How much of the card covers the background lines. Lower shows more of them.
    static let glassOpacity = 0.55
    static let raised = Color(hex: 0x27272A)
    static let hairline = text.opacity(0.08)
    static let track = text.opacity(0.08)

    static let text = Color(hex: 0xEDEDED)
    static let text2 = Color(hex: 0xA1A1A6)
    static let text3 = Color(hex: 0x85858B)

    /// The recorder's ink. Used for the live trace and the one series that matters.
    static let ink = Color(hex: 0x74B6E8)
    static let bar = Color(hex: 0x7C7C83)

    static let good = Color(hex: 0x4CC38A)
    static let warn = Color(hex: 0xE2A336)
    static let bad = Color(hex: 0xF0686C)
    static let badFill = Color(hex: 0xC4373C)

    static let cardRadius: CGFloat = 14
    static let controlRadius: CGFloat = 8
    static let ease = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.16)

    /// Neutral until something is close to its limit.
    static func load(_ fraction: Double) -> Color { fraction < 0.8 ? bar : warn }
}
