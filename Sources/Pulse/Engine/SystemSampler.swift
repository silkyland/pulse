import Foundation
import Darwin

final class SystemSampler: @unchecked Sendable {
    private var prevTicks: [[UInt32]] = []
    private var prevNet: (inB: UInt64, outB: UInt64, at: UInt64)?
    let totalMemory: UInt64
    let pageSize: UInt64
    let chip: String
    let model: String
    let pCores: Int
    let eCores: Int
    let bootDate: Date

    init() {
        totalMemory = Sysctl.value("hw.memsize", UInt64(0)) ?? 0
        var ps: vm_size_t = 0
        host_page_size(mach_host_self(), &ps)
        pageSize = UInt64(ps == 0 ? 16_384 : ps)
        chip = Sysctl.string("machdep.cpu.brand_string") ?? "Mac"
        model = Sysctl.string("hw.model") ?? ""
        pCores = Int(Sysctl.value("hw.perflevel0.logicalcpu", Int32(0)) ?? 0)
        eCores = Int(Sysctl.value("hw.perflevel1.logicalcpu", Int32(0)) ?? 0)
        let tv = Sysctl.value("kern.boottime", timeval()) ?? timeval()
        bootDate = Date(timeIntervalSince1970: Double(tv.tv_sec) + Double(tv.tv_usec) / 1e6)
    }

    func sample() -> SystemSnapshot {
        var s = SystemSnapshot()
        s.chip = chip
        s.model = model
        s.pCores = pCores
        s.eCores = eCores
        s.memTotal = totalMemory
        sampleCPU(into: &s)
        sampleMemory(into: &s)
        sampleNetwork(into: &s)
        var loads = [Double](repeating: 0, count: 3)
        getloadavg(&loads, 3)
        s.load = loads
        s.uptime = Date().timeIntervalSince(bootDate)
        s.thermal = ProcessInfo.processInfo.thermalState
        if let lvl = Sysctl.value("kern.memorystatus_vm_pressure_level", Int32(0)) {
            s.pressure = Pressure(rawValue: Int(lvl)) ?? .normal
        }
        if let x = Sysctl.value("vm.swapusage", xsw_usage()) {
            s.swapUsed = x.xsu_used
            s.swapTotal = x.xsu_total
        }
        return s
    }

    private func sampleCPU(into s: inout SystemSnapshot) {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        var ticks: [[UInt32]] = []
        for i in 0..<Int(count) {
            let b = Int(CPU_STATE_MAX) * i
            ticks.append([
                UInt32(bitPattern: info[b + Int(CPU_STATE_USER)]),
                UInt32(bitPattern: info[b + Int(CPU_STATE_SYSTEM)]),
                UInt32(bitPattern: info[b + Int(CPU_STATE_IDLE)]),
                UInt32(bitPattern: info[b + Int(CPU_STATE_NICE)]),
            ])
        }
        defer { prevTicks = ticks }
        guard prevTicks.count == ticks.count else {
            s.cores = Array(repeating: 0, count: ticks.count)
            return
        }
        var tu = 0.0, ts = 0.0, tt = 0.0
        var cores: [Double] = []
        for (c, p) in zip(ticks, prevTicks) {
            let u = Double(c[0] &- p[0]) + Double(c[3] &- p[3])
            let sy = Double(c[1] &- p[1])
            let idle = Double(c[2] &- p[2])
            let total = u + sy + idle
            cores.append(total > 0 ? (u + sy) / total : 0)
            tu += u; ts += sy; tt += total
        }
        s.cores = cores
        if tt > 0 { s.cpuUser = tu / tt; s.cpuSystem = ts / tt }
    }

    private func sampleMemory(into s: inout SystemSnapshot) {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return }
        let pg = pageSize
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        // Same arithmetic Activity Monitor uses: Used = App + Wired + Compressed.
        s.memApp = (internalPages > purgeable ? internalPages - purgeable : 0) * pg
        s.memWired = UInt64(stats.wire_count) * pg
        s.memCompressed = UInt64(stats.compressor_page_count) * pg
        s.memCached = (UInt64(stats.external_page_count) + purgeable) * pg
    }

    private func sampleNetwork(into s: inout SystemSnapshot) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var len = 0
        guard sysctl(&mib, 6, nil, &len, nil, 0) == 0, len > 0 else { return }
        var buf = [UInt8](repeating: 0, count: len)
        guard sysctl(&mib, 6, &buf, &len, nil, 0) == 0 else { return }

        var inB: UInt64 = 0, outB: UInt64 = 0
        buf.withUnsafeBytes { raw in
            var off = 0
            while off + MemoryLayout<if_msghdr>.size <= len {
                let hdr = raw.loadUnaligned(fromByteOffset: off, as: if_msghdr.self)
                if hdr.ifm_msglen == 0 { break }
                if Int32(hdr.ifm_type) == RTM_IFINFO2,
                   off + MemoryLayout<if_msghdr2>.size <= len {
                    let h2 = raw.loadUnaligned(fromByteOffset: off, as: if_msghdr2.self)
                    var nameBuf = [CChar](repeating: 0, count: Int(IF_NAMESIZE) + 1)
                    if if_indextoname(UInt32(h2.ifm_index), &nameBuf) != nil {
                        let name = nameBuf.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
                        // Physical Wi-Fi / Ethernet only, so VPN tunnels aren't counted twice.
                        if name.hasPrefix("en") {
                            inB &+= h2.ifm_data.ifi_ibytes
                            outB &+= h2.ifm_data.ifi_obytes
                        }
                    }
                }
                off += Int(hdr.ifm_msglen)
            }
        }
        let now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        if let p = prevNet, now > p.at {
            let dt = Double(now - p.at) / 1e9
            s.netIn = inB >= p.inB ? Double(inB - p.inB) / dt : 0
            s.netOut = outB >= p.outB ? Double(outB - p.outB) / dt : 0
        }
        prevNet = (inB, outB, now)
        s.netTotalIn = inB
        s.netTotalOut = outB
    }
}
