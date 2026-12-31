import Darwin
import Foundation

struct USBAdapter: Equatable, Codable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case pro, open
        var id: String { rawValue }
        var title: String { self == .pro ? "DMX USB Pro" : "Open DMX (einfach)" }
    }
    var path = ""
    var kind = Kind.pro
    var universe = 0

    /// Serielle USB-Anschlüsse. macOS bringt den Treiber für die üblichen FTDI-Chips mit.
    static func ports() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? []).filter { $0.hasPrefix("cu.usb") }.sorted().map { "/dev/" + $0 }
    }

    /// Paket „Send DMX“ des DMX-USB-Pro-Protokolls: Rahmen, Kennung 6, Länge, Startcode 0, Kanäle
    static func proPacket(_ d: [UInt8]) -> [UInt8] {
        let n = d.count + 1
        return [0x7E, 6, UInt8(n & 255), UInt8(n >> 8), 0] + d + [0xE7]
    }
}

/// Schreibt ein Universum an einen USB-Adapter. Ein hängender Adapter hält nur seinen eigenen Thread auf.
final class USBDMX {
    let adapter: USBAdapter
    private let queue = DispatchQueue(label: "flimmer.usbdmx", qos: .userInteractive)
    private let lock = NSLock()
    private var waiting: [UInt8]?
    private var busy = false
    private var _problem: String?
    // nur auf `queue`
    private var fd: Int32 = -1
    private var retry = 0.0

    init(_ a: USBAdapter) { adapter = a }
    deinit { if fd >= 0 { Darwin.close(fd) } }

    var problem: String? { lock.lock(); defer { lock.unlock() }; return _problem }

    /// Kommen Werte schneller, als der Adapter sie annimmt, zählt nur der neueste Stand
    func send(_ data: [UInt8]) {
        lock.lock()
        waiting = data
        let begin = !busy
        busy = true
        lock.unlock()
        if begin { queue.async { [weak self] in self?.work() } }
    }
    private func work() {
        while true {
            lock.lock()
            guard let d = waiting else { busy = false; lock.unlock(); return }
            waiting = nil
            lock.unlock()
            let p = write(d)
            lock.lock(); _problem = p; lock.unlock()
        }
    }

    /// Lampen aus, Anschluss freigeben. Wartet höchstens eine halbe Sekunde.
    func stop() {
        let done = DispatchSemaphore(value: 0)
        queue.async { [self] in
            if fd >= 0 { for _ in 0..<3 { _ = write([UInt8](repeating: 0, count: 512)) } }
            if fd >= 0 { Darwin.close(fd); fd = -1 }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 0.5)
    }

    private func write(_ d: [UInt8]) -> String? {
        if fd < 0 {
            let now = ProcessInfo.processInfo.systemUptime
            guard now >= retry else { return problem }
            retry = now + 1
            if let e = connect() { return e }
        }
        let ok: Bool
        switch adapter.kind {
        case .pro: ok = put(USBAdapter.proPacket(d))
        case .open:
            // Pause (Break) und Markierung leiten jedes DMX-Paket ein
            _ = tcdrain(fd)
            ok = ioctl(fd, 0x2000_747B) == 0 && { usleep(120); return ioctl(fd, 0x2000_747A) == 0 }() && { usleep(20); return put([0] + d) }()
        }
        if ok { return nil }
        Darwin.close(fd)
        fd = -1
        return "Der USB-Adapter antwortet nicht mehr"
    }

    private func put(_ b: [UInt8]) -> Bool {
        var i = 0
        while i < b.count {
            let n = b[i...].withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
            if n < 0 && errno == EINTR { continue }
            if n <= 0 { return false }
            i += n
        }
        return true
    }

    private func connect() -> String? {
        guard !adapter.path.isEmpty else { return "Kein USB-Adapter gewählt" }
        fd = Darwin.open(adapter.path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { return errno == EBUSY ? "Ein anderes Programm benutzt den USB-Adapter" : "USB-Adapter nicht gefunden" }
        func give(_ s: String) -> String { Darwin.close(fd); fd = -1; return s }
        guard ioctl(fd, 0x2000_740D) == 0 else { return give("Ein anderes Programm benutzt den USB-Adapter") }     // nur für uns
        _ = fcntl(fd, F_SETFL, 0)
        var t = termios()
        guard tcgetattr(fd, &t) == 0 else { return give("Das ist kein serieller Anschluss") }
        cfmakeraw(&t)
        t.c_cflag |= tcflag_t(CLOCAL | CREAD | CS8 | CSTOPB)
        t.c_cflag &= ~(tcflag_t(PARENB) | 0x30000)     // keine Parität, keine Flusskontrolle
        cfsetspeed(&t, speed_t(B115200))
        guard tcsetattr(fd, TCSANOW, &t) == 0 else { return give("Der USB-Adapter lässt sich nicht einstellen") }
        if adapter.kind == .open {
            var speed: speed_t = 250_000
            guard ioctl(fd, 0x8008_5402, &speed) == 0 else { return give("Der USB-Adapter unterstützt die DMX-Geschwindigkeit nicht") }
        }
        return nil
    }
}
