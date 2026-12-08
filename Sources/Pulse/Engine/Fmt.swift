import Foundation

enum Fmt {
    private static let memoryFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .memory
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return f
    }()
    private static let rateFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .decimal
        f.allowedUnits = [.useKB, .useMB, .useGB]
        return f
    }()
    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    static func bytes(_ b: UInt64) -> String {
        b == 0 ? "0 KB" : memoryFormatter.string(fromByteCount: Int64(clamping: b))
    }

    static func rate(_ bps: Double) -> String {
        bps < 1 ? "0 KB/s" : rateFormatter.string(fromByteCount: Int64(bps)) + "/s"
    }

    static func percent(_ v: Double) -> String {
        v < 10 ? String(format: "%.1f%%", v) : String(format: "%.0f%%", v)
    }

    static func duration(_ t: TimeInterval) -> String {
        let total = Int(t)
        let d = total / 86_400, h = (total % 86_400) / 3600, m = (total % 3600) / 60
        if d > 0 { return tr("{1}d {2}h", d, h) }
        if h > 0 { return tr("{1}h {2}m", h, m) }
        return tr("{1}m", max(m, 1))
    }

    static func relative(_ date: Date?) -> String {
        guard let date else { return "—" }
        relativeFormatter.locale = Localizer.shared.locale
        return relativeFormatter.localizedString(for: date, relativeTo: Date())
    }
}
