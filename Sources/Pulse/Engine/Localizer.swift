import Foundation
import Observation

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en", thai = "th"
    var id: String { rawValue }
    var label: String { self == .thai ? "ไทย" : "EN" }
}

/// Live language switching: every `tr()` call reads `lang`, so any SwiftUI body that
/// translates text re-renders the moment the language changes — no restart.
@Observable
final class Localizer: @unchecked Sendable {
    static let shared = Localizer()
    private static let key = "PulseLanguage"

    var lang: AppLanguage {
        didSet { UserDefaults.standard.set(lang.rawValue, forKey: Self.key) }
    }

    private init() {
        if let saved = UserDefaults.standard.string(forKey: Self.key), let l = AppLanguage(rawValue: saved) {
            lang = l
        } else {
            // First launch follows the Mac's preferred language.
            lang = (Locale.preferredLanguages.first ?? "").hasPrefix("th") ? .thai : .english
        }
    }

    var locale: Locale { Locale(identifier: lang == .thai ? "th_TH" : "en_US") }
}

/// Translate an English template. `{1}`, `{2}` … are filled in order, so a Thai sentence
/// can put them wherever Thai grammar wants. Unknown keys fall back to the English text.
func tr(_ key: String, _ args: Any...) -> String {
    var s = Localizer.shared.lang == .thai ? (Thai.table[key] ?? key) : key
    for (i, a) in args.enumerated() {
        s = s.replacingOccurrences(of: "{\(i + 1)}", with: "\(a)")
    }
    return s
}

enum Thai {
    static let table: [String: String] = [
        // Navigation & chrome
        "Overview": "ภาพรวม",
        "Processes": "โปรเซส",
        "Applications": "แอปพลิเคชัน",
        "Memory": "หน่วยความจำ",
        "Network": "เครือข่าย",
        "Process Manager": "ตัวจัดการโปรเซส",
        "Language": "ภาษา",
        "Paused": "หยุดอยู่",
        "Live": "สด",
        "Resume live updates (⇧⌘P)": "อัปเดตสดต่อ (⇧⌘P)",
        "Freeze the numbers (⇧⌘P)": "หยุดตัวเลขไว้ก่อน (⇧⌘P)",
        "Update every": "อัปเดตทุก",
        "1 second": "1 วินาที",
        "2 seconds": "2 วินาที",
        "5 seconds": "5 วินาที",
        "{1}s": "{1} วิ",
        "How often Pulse takes a reading": "ความถี่ที่ Pulse อ่านค่า",
        "Cancel": "ยกเลิก",
        "Continue": "ดำเนินการต่อ",
        "Close": "ปิดแผง",
        "Close (Esc)": "ปิดแผง (Esc)",
        "Details": "รายละเอียด",

        // Commands
        "Process": "โปรเซส",
        "Find Process": "ค้นหาโปรเซส",
        "Quit Process": "ปิดโปรเซส",
        "Force Quit Process…": "บังคับปิดโปรเซส…",
        "Resume Live Updates": "อัปเดตสดต่อ",
        "Pause Live Updates": "หยุดอัปเดตสด",

        // Overview — health
        "Healthy": "ปกติดี",
        "Busy": "ทำงานหนัก",
        "Struggling": "มีปัญหา",
        "Taking the first reading…": "กำลังอ่านค่าครั้งแรก…",
        "Looking at every process on your Mac.": "กำลังดูทุกโปรเซสบน Mac ของคุณ",
        "Quitting {1} would free about {2}.": "ถ้าปิด {1} จะได้หน่วยความจำคืนประมาณ {2}",
        "Quit an app you aren't using.": "ลองปิดแอปที่ไม่ได้ใช้",
        "Your Mac is running out of memory": "หน่วยความจำของ Mac ใกล้หมดแล้ว",
        "Apps may freeze or show the spinning wheel. {1}": "แอปอาจค้างหรือขึ้นวงล้อหมุน {1}",
        "Your Mac is running hot": "Mac ของคุณร้อนเกินไป",
        "macOS is slowing the processor down to cool off, so things may feel sluggish.":
            "macOS กำลังลดความเร็วโปรเซสเซอร์เพื่อระบายความร้อน เครื่องจึงอาจรู้สึกอืด",
        "Memory is getting tight": "หน่วยความจำเริ่มตึง",
        "macOS is compressing memory to keep up. You may notice short pauses when switching apps.":
            "macOS กำลังบีบอัดหน่วยความจำเพื่อให้ทัน อาจสะดุดสั้น ๆ ตอนสลับแอป",
        "Your processor is working hard": "โปรเซสเซอร์กำลังทำงานหนัก",
        "{1} is the busiest right now, at {2} of one core.": "ตอนนี้ {1} ใช้มากที่สุด ประมาณ {2} ของหนึ่งคอร์",
        "Your Mac is running smoothly": "Mac ของคุณทำงานลื่นไหลดี",
        "{1} processes · up {2} since the last restart": "{1} โปรเซส · เปิดเครื่องมาแล้ว {2}",

        // Overview — cards
        "Processor": "โปรเซสเซอร์",
        "User {1} · System {2}": "ผู้ใช้ {1} · ระบบ {2}",
        "{1} of {2}": "{1} จาก {2}",
        "This Mac": "Mac เครื่องนี้",
        "Chip": "ชิป",
        "Cores": "คอร์",
        "{1} performance · {2} efficiency": "ประสิทธิภาพสูง {1} · ประหยัดไฟ {2}",
        "Up for": "เปิดมาแล้ว",
        "Load average": "โหลดเฉลี่ย",
        "Swap used": "Swap ที่ใช้",
        "Temperature": "อุณหภูมิ",
        "Normal": "ปกติ",
        "Warm": "อุ่น",
        "Hot — slowing down": "ร้อน — กำลังลดความเร็ว",
        "Very hot": "ร้อนมาก",
        "Processor load": "โหลดโปรเซสเซอร์",
        "User": "ผู้ใช้",
        "System": "ระบบ",
        "{1} · all cores combined": "{1} · รวมทุกคอร์",
        "Last {1} min": "{1} นาทีล่าสุด",
        "Last {1}s": "{1} วินาทีล่าสุด",
        "Wi-Fi & Ethernet": "Wi‑Fi และสาย LAN",
        "Download": "ดาวน์โหลด",
        "Upload": "อัปโหลด",
        "Busiest right now": "ใช้งานหนักที่สุดตอนนี้",
        "CPU": "CPU",
        "App": "แอป",
        "Quit": "ปิด",
        "Show {1} in Processes": "ดู {1} ในหน้าโปรเซส",
        "{1} cores": "{1} คอร์",
        "Each bar is one core. Short bursts are normal; bars pinned at the top mean something is busy.":
            "แต่ละแท่งคือหนึ่งคอร์ พุ่งขึ้นแป๊บเดียวเป็นเรื่องปกติ แต่ถ้าค้างอยู่บนสุดแปลว่ามีอะไรทำงานหนักอยู่",

        // Processes
        "{1} shown · CPU {2} · {3}": "แสดง {1} รายการ · CPU {2} · {3}",
        "Name, PID or bundle": "ชื่อ, PID หรือ bundle",
        "All": "ทั้งหมด",
        "Mine": "ของฉัน",
        "In Apps": "อยู่ในแอป",
        "Reading processes…": "กำลังอ่านโปรเซส…",
        "Nothing matches “{1}”": "ไม่พบ “{1}”",
        "Try a shorter name, or switch the filter to All.": "ลองพิมพ์ชื่อให้สั้นลง หรือเปลี่ยนตัวกรองเป็น “ทั้งหมด”",
        "Name": "ชื่อ",
        "PID": "PID",
        "Threads": "เธรด",
        "Zombie": "ซอมบี้",
        "Quit {1}": "ปิด {1}",
        "Force Quit {1}…": "บังคับปิด {1}…",
        "Resume": "ทำงานต่อ",
        "Pause": "หยุดชั่วคราว",
        "Pause…": "หยุดชั่วคราว…",
        "Show Details": "ดูรายละเอียด",
        "Reveal in Finder": "แสดงใน Finder",
        "Copy PID": "คัดลอก PID",
        "Copy Path": "คัดลอกพาธ",

        // Applications
        "{1} apps · helper processes are counted with the app they belong to":
            "{1} แอป · โปรเซสผู้ช่วยนับรวมกับแอปที่เป็นเจ้าของ",
        "Open Apps": "แอปที่เปิดอยู่",
        "Background": "เบื้องหลัง",
        "Sort by": "เรียงตาม",
        "1 process": "1 โปรเซส",
        "{1} processes": "{1} โปรเซส",
        "Stop": "หยุด",
        "Stop {1}": "หยุด {1}",
        "Force Quit": "บังคับปิด",

        // Inspector
        "This process has ended": "โปรเซสนี้จบการทำงานแล้ว",
        "PID {1} is no longer running.": "PID {1} ไม่ได้ทำงานอยู่แล้ว",
        "Memory (resident)": "หน่วยความจำ (resident)",
        "Started by": "เริ่มโดย",
        "Running since": "ทำงานตั้งแต่",
        "Disk read": "อ่านดิสก์",
        "Disk written": "เขียนดิสก์",
        "Power draw": "กินไฟ",
        "Bundle ID": "Bundle ID",
        "{1} runs as {2}. macOS shows only basic details for it, and stopping it will ask for your Mac password.":
            "{1} ทำงานในนามของ {2} macOS จึงให้ดูได้แค่ข้อมูลพื้นฐาน และการหยุดจะต้องใส่รหัสผ่าน Mac ของคุณ",
        "Quit App": "ปิดแอป",
        "Reveal": "แสดงไฟล์",
        "This app has quit": "แอปนี้ปิดไปแล้ว",
        "WHAT IT'S RUNNING": "โปรเซสที่กำลังทำงาน",

        // Memory
        "{1} used of {2} · {3} cached": "ใช้ไป {1} จาก {2} · แคช {3}",
        "App Memory": "หน่วยความจำแอป",
        "In use by your apps right now": "แอปต่าง ๆ กำลังใช้อยู่ตอนนี้",
        "Wired": "ระบบจองไว้",
        "Reserved by macOS — can't be freed": "macOS จองไว้ — คืนไม่ได้",
        "Compressed": "บีบอัด",
        "Squeezed to make room for more": "ถูกบีบให้เล็กลงเพื่อเปิดที่ให้แอปอื่น",
        "Cached Files": "ไฟล์แคช",
        "Recent files, handed back instantly when needed": "ไฟล์ที่เพิ่งใช้ คืนให้ได้ทันทีเมื่อต้องการ",
        "Free": "ว่าง",
        "Not in use": "ไม่ได้ใช้",
        "used of {1}": "ใช้ไปจาก {1}",
        "Memory pressure": "แรงกดดันหน่วยความจำ",
        "Comfortable": "สบาย ๆ",
        "Your Mac has enough memory for what you're doing. A high “used” number is normal — macOS keeps memory busy on purpose so apps open faster.":
            "Mac ของคุณมีหน่วยความจำพอสำหรับงานที่ทำอยู่ ตัวเลข “ใช้ไป” สูงเป็นเรื่องปกติ — macOS ตั้งใจใช้หน่วยความจำให้เต็มเพื่อให้แอปเปิดเร็วขึ้น",
        "Getting tight": "เริ่มตึง",
        "macOS has started squeezing memory to keep up. Everything still works, but quitting an app you don't need keeps things snappy.":
            "macOS เริ่มบีบอัดหน่วยความจำเพื่อให้ทัน ทุกอย่างยังใช้ได้ แต่ถ้าปิดแอปที่ไม่ได้ใช้ เครื่องจะลื่นขึ้น",
        "Out of memory": "หน่วยความจำไม่พอ",
        "Your Mac is moving memory to disk. Expect freezes until you quit something heavy from the list below.":
            "Mac กำลังย้ายข้อมูลจากหน่วยความจำไปไว้บนดิสก์ อาจค้างเป็นพัก ๆ จนกว่าจะปิดแอปหนัก ๆ ในรายการด้านล่าง",
        "Swap": "Swap",
        "of {1}": "จาก {1}",
        "Memory parked on disk when RAM ran short. A little is normal; several GB that keep growing mean you need to close apps.":
            "หน่วยความจำที่ถูกย้ายไปพักบนดิสก์ตอน RAM ไม่พอ มีบ้างเป็นเรื่องปกติ แต่ถ้าหลาย GB และเพิ่มขึ้นเรื่อย ๆ แปลว่าควรปิดแอปบ้าง",
        "Using the most memory": "ใช้หน่วยความจำมากที่สุด",
        "apps include their helpers": "แอปนับรวมโปรเซสผู้ช่วยแล้ว",
        "App · {1} processes": "แอป · {1} โปรเซส",
        "Process · {1}": "โปรเซส · {1}",

        // Menu bar
        "BUSIEST": "ใช้งานหนักสุด",
        "Open Pulse": "เปิด Pulse",
        "Quit Pulse": "ออกจาก Pulse",

        // Network
        "Active Now": "กำลังรับส่ง",
        "Connected": "มีการเชื่อมต่อ",
        "{1} apps and services have open connections": "{1} แอปและบริการกำลังเชื่อมต่ออยู่",
        "Listening for network activity…": "กำลังฟังการใช้งานเครือข่าย…",
        "Who's using the network": "ใครกำลังใช้เครือข่าย",
        "Nothing is sending or receiving right now.": "ตอนนี้ไม่มีอะไรรับส่งข้อมูล",
        "No connections.": "ไม่มีการเชื่อมต่อ",
        "Reading connections…": "กำลังอ่านการเชื่อมต่อ…",
        "Since the last restart": "ตั้งแต่เปิดเครื่องครั้งล่าสุด",
        "Downloaded": "ดาวน์โหลดไปแล้ว",
        "Uploaded": "อัปโหลดไปแล้ว",
        "Right now": "ตอนนี้",
        "Open connections": "การเชื่อมต่อที่เปิดอยู่",
        "To your local network": "ภายในเครือข่ายเดียวกัน",
        "Waiting for connections": "รอรับการเชื่อมต่อ",
        "App or service": "แอปหรือบริการ",
        "Connections": "การเชื่อมต่อ",
        "Down": "รับ",
        "Up": "ส่ง",
        "Total": "รวม",
        "NETWORK": "เครือข่าย",
        "No open connections right now.": "ตอนนี้ไม่มีการเชื่อมต่อ",
        "+ {1} more": "+ อีก {1} รายการ",
        "Waiting for connections on port {1}": "รอรับการเชื่อมต่อที่พอร์ต {1}",
        "Local network": "เครือข่ายภายใน",
        "{1} away": "หน่วง {1}",
        "Established": "เชื่อมต่อแล้ว",
        "Listen": "รอรับ",
        "SynSent": "กำลังเชื่อมต่อ",
        "SynReceived": "กำลังเชื่อมต่อ",
        "CloseWait": "กำลังปิด",
        "TimeWait": "กำลังปิด",
        "FinWait1": "กำลังปิด",
        "FinWait2": "กำลังปิด",
        "Closing": "กำลังปิด",
        "LastAck": "กำลังปิด",
        "Closed": "ปิดแล้ว",
        "Secure web (HTTPS)": "เว็บแบบปลอดภัย (HTTPS)",
        "Web (HTTP)": "เว็บ (HTTP)",
        "Mail (IMAP)": "อีเมล (IMAP)",
        "Mail (SMTP)": "อีเมล (SMTP)",
        "Private DNS": "DNS แบบส่วนตัว",
        "Time sync": "ตั้งเวลา",
        "Calls (FaceTime / STUN)": "การโทร (FaceTime / STUN)",

        // Actions & confirmations
        "kernel_task is macOS itself — it can't be stopped.": "kernel_task คือตัว macOS เอง — หยุดไม่ได้",
        "Quit {1}?": "ปิด {1} ไหม?",
        "Force Quit Anyway": "บังคับปิดเลย",
        "Quit Anyway": "ปิดเลย",
        "Force quit {1}?": "บังคับปิด {1} ไหม?",
        "It closes instantly, with no chance to save. Anything unsaved in {1} will be lost.":
            "จะปิดทันทีโดยไม่มีโอกาสบันทึก งานที่ยังไม่ได้บันทึกใน {1} จะหายไป",
        "{1} was force quit": "บังคับปิด {1} แล้ว",
        "Asked {1} to quit": "ส่งคำขอให้ {1} ปิดแล้ว",
        "{1} is running again": "{1} กลับมาทำงานแล้ว",
        "Pause {1}?": "หยุด {1} ชั่วคราวไหม?",
        "{1} freezes until you resume it — its windows stop responding and network connections may drop. Nothing is lost.":
            "{1} จะค้างไว้จนกว่าคุณจะสั่งให้ทำงานต่อ หน้าต่างจะไม่ตอบสนองและการเชื่อมต่ออาจหลุด แต่ข้อมูลไม่หาย",
        "{1} is paused": "หยุด {1} ชั่วคราวแล้ว",
        "{1} belongs to {2}": "{1} เป็นของ {2}",
        "macOS only lets an administrator stop processes owned by {1}. You'll be asked for your Mac password next.":
            "macOS ให้เฉพาะผู้ดูแลระบบหยุดโปรเซสของ {1} ได้ ขั้นต่อไปจะถามรหัสผ่าน Mac ของคุณ",
        "Done — {1} was signalled": "เรียบร้อย — ส่งคำสั่งถึง {1} แล้ว",
        "All {1} of its processes close instantly, with no chance to save.":
            "ทั้ง {1} โปรเซสของแอปนี้จะปิดทันทีโดยไม่มีโอกาสบันทึก",
        "{1} didn't accept the request to quit": "{1} ไม่ยอมปิดตามคำขอ",
        "{1} was stopped": "หยุด {1} แล้ว",
        "the system": "ระบบ",
        "The app": "แอป",
        "That process has already ended.": "โปรเซสนั้นจบการทำงานไปแล้ว",
        "Cancelled — nothing was stopped.": "ยกเลิกแล้ว — ไม่ได้หยุดอะไร",
        "macOS refused the request.": "macOS ปฏิเสธคำขอ",
        "launchd starts everything on your Mac. Stopping it restarts the Mac at once — unsaved work in every app is lost.":
            "launchd เป็นตัวเริ่มทุกอย่างบน Mac ถ้าหยุดมัน เครื่องจะรีสตาร์ททันที — งานที่ยังไม่บันทึกในทุกแอปจะหายหมด",
        "WindowServer draws everything on screen. Quitting it logs you out immediately and closes every app without saving.":
            "WindowServer วาดทุกอย่างบนหน้าจอ ถ้าปิดจะออกจากระบบทันทีและปิดทุกแอปโดยไม่บันทึก",
        "loginwindow holds your login session. Quitting it logs you out immediately, without saving.":
            "loginwindow ดูแลเซสชันล็อกอินของคุณ ถ้าปิดจะออกจากระบบทันทีโดยไม่บันทึก",
        "This is macOS itself.": "นี่คือตัว macOS เอง",

        // Durations
        "{1}d {2}h": "{1} วัน {2} ชม.",
        "{1}h {2}m": "{1} ชม. {2} นาที",
        "{1}m": "{1} นาที",
    ]
}
