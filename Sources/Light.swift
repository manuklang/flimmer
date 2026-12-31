import Darwin
import Foundation

enum ChannelRole: String, Codable, CaseIterable, Identifiable {
    case dimmer, red, green, blue, white, amber, uv, strobe, pan, panFine, tilt, tiltFine, open, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dimmer: return "Dimmer"
        case .red: return "Rot"
        case .green: return "Grün"
        case .blue: return "Blau"
        case .white: return "Weiß"
        case .amber: return "Amber"
        case .uv: return "UV"
        case .strobe: return "Strobo"
        case .pan: return "Pan"
        case .panFine: return "Pan fein"
        case .tilt: return "Tilt"
        case .tiltFine: return "Tilt fein"
        case .open: return "Immer 255"
        case .off: return "Immer 0"
        }
    }
}

struct FixtureProfile: Identifiable {
    let name: String
    let channels: [ChannelRole]
    var id: String { name }
    static let all: [FixtureProfile] = [
        .init(name: "PAR RGB (3 Kanäle)", channels: [.red, .green, .blue]),
        .init(name: "PAR RGBW (4 Kanäle)", channels: [.red, .green, .blue, .white]),
        .init(name: "PAR Dimmer + RGBW + Strobo (6 Kanäle)", channels: [.dimmer, .red, .green, .blue, .white, .strobe]),
        .init(name: "PAR RGBWA+UV (6 Kanäle)", channels: [.red, .green, .blue, .white, .amber, .uv]),
        .init(name: "Dimmer (1 Kanal)", channels: [.dimmer]),
        .init(name: "Moving Head Wash (10 Kanäle)", channels: [.pan, .panFine, .tilt, .tiltFine, .dimmer, .open, .red, .green, .blue, .white]),
    ]
}

struct Fixture: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var channels: [ChannelRole]
    var universe = 0
    var address = 1
    var group = 0
    var last: Int { address + channels.count - 1 }
    var fits: Bool { address >= 1 && last <= 512 && !channels.isEmpty }
}

struct LightGroup: Codable, Equatable {
    enum Mode: Int, Codable, CaseIterable, Identifiable {
        case color, picture, rainbow, chase, alternate, pulse
        var id: Int { rawValue }
        var title: String { ["Feste Farbe", "Livebild", "Regenbogen", "Lauflicht", "Wechsel", "Puls"][rawValue] }
    }
    enum Motion: Int, Codable, CaseIterable, Identifiable {
        case still, circle, eight, sweep
        var id: Int { rawValue }
        var title: String { ["Still", "Kreis", "Acht", "Schwenk"][rawValue] }
    }
    var mode = Mode.color
    var red = 0.75, green = 0.2, blue = 1.0
    var intensity = 1.0
    var speed = 1.0
    var strobe = 0.0
    var motion = Motion.still
    var pan = 0.5, tilt = 0.5, size = 0.3
}

struct Lighting: Codable, Equatable {
    static let groupCount = 4
    var host = ""           // leer = an alle im Netz (Broadcast)
    var master = 1.0
    var fixtures: [Fixture] = []
    var groups = [LightGroup](repeating: LightGroup(), count: Lighting.groupCount)

    var isValid: Bool {
        groups.count == Self.groupCount && fixtures.allSatisfy { groups.indices.contains($0.group) && (0...32767).contains($0.universe) && (1...512).contains($0.address) && $0.channels.count <= 512 }
    }

    /// Geräte, die sich Kanäle mit einem anderen teilen
    var conflicts: Set<UUID> {
        var result = Set<UUID>()
        for (i, a) in fixtures.enumerated() { for b in fixtures[(i + 1)...] where a.universe == b.universe && a.address <= b.last && b.address <= a.last {
            result.insert(a.id); result.insert(b.id)
        } }
        return result
    }

    /// Erste freie Stelle für `count` Kanäle, notfalls im nächsten Universum
    func freeAddress(count: Int, from universe: Int) -> (universe: Int, address: Int) {
        for u in universe..<(universe + 256) {
            let used = fixtures.filter { $0.universe == u }.sorted { $0.address < $1.address }
            var a = 1
            for f in used { if a + count - 1 < f.address { break }; a = max(a, f.last + 1) }
            if a + count - 1 <= 512 { return (u, a) }
        }
        return (universe, 1)
    }
}

/// Rechnet Gruppen in Farben und DMX-Werte um. Reine Funktionen ohne Netzwerk.
enum Light {
    static func hsv(_ h: Double, _ s: Double, _ v: Double) -> SIMD3<Double> {
        func f(_ n: Double) -> Double { let k = (n + h * 6).truncatingRemainder(dividingBy: 6); return v - v * s * max(0, min(k, 4 - k, 1)) }
        return SIMD3(f(5), f(3), f(1))
    }

    /// index/count: Platz des Geräts in seiner Gruppe. picture: Farben des Livebilds von links nach rechts.
    static func color(_ g: LightGroup, index i: Int, count n: Int, time t: Double, beat: Double, picture: [SIMD3<Double>]) -> SIMD3<Double> {
        let base = SIMD3(g.red, g.green, g.blue)
        let step = Int((beat * max(g.speed, 0.01)).rounded(.down))
        switch g.mode {
        case .color: return base
        case .picture:
            guard !picture.isEmpty else { return .zero }
            return picture[min(picture.count - 1, Int((Double(i) + 0.5) / Double(max(1, n)) * Double(picture.count)))]
        case .rainbow: return hsv((t * g.speed * 0.12 + Double(i) / Double(max(1, n))).truncatingRemainder(dividingBy: 1), 1, 1)
        case .chase: return step % max(1, n) == i ? base : .zero
        case .alternate: return (step + i) % 2 == 0 ? base : .zero
        case .pulse:
            let p = (beat * max(g.speed, 0.01)).truncatingRemainder(dividingBy: 1)
            return base * ((1 - p) * (1 - p))
        }
    }

    static func aim(_ g: LightGroup, index i: Int, count n: Int, time t: Double) -> (pan: Double, tilt: Double) {
        let a = t * g.speed * 1.2 + Double(i) / Double(max(1, n)) * 2 * .pi, r = g.size / 2
        var p = g.pan, q = g.tilt
        switch g.motion {
        case .still: break
        case .circle: p += r * cos(a); q += r * sin(a)
        case .eight: p += r * sin(a); q += r * sin(2 * a) / 2
        case .sweep: p += r * sin(a)
        }
        return (min(1, max(0, p)), min(1, max(0, q)))
    }

    struct Result { var universes: [Int: [UInt8]] = [:]; var colors: [UUID: SIMD3<Double>] = [:] }

    static func compute(_ l: Lighting, time: Double, beat: Double, picture: [SIMD3<Double>], dark: Bool = false) -> Result {
        var out = Result()
        let members = Dictionary(grouping: l.fixtures, by: \.group)
        for (gi, list) in members where l.groups.indices.contains(gi) {
            let g = l.groups[gi]
            for (i, f) in list.enumerated() {
                let level = dark ? 0 : l.master * g.intensity
                let hardware = f.channels.contains(.strobe)
                let gate = g.strobe > 0 && !hardware && (beat * (g.strobe < 0.5 ? 2 : 4)).truncatingRemainder(dividingBy: 1) >= 0.5 ? 0.0 : 1.0
                let c = color(g, index: i, count: list.count, time: time, beat: beat, picture: picture)
                out.colors[f.id] = c * (level * gate)
                guard f.fits else { continue }
                let hasDimmer = f.channels.contains(.dimmer)
                let hasColor = f.channels.contains(.red)
                // Ohne Farbkanäle folgt der Dimmer der Helligkeit der Farbe
                let dim = level * gate * (hasColor ? 1 : max(c.x, c.y, c.z))
                var rgb = c * (hasDimmer && level > 0 ? 1 : level * gate)
                var white = 0.0
                if f.channels.contains(.white) { white = min(rgb.x, rgb.y, rgb.z); rgb -= SIMD3(repeating: white) }
                let (pan, tilt) = aim(g, index: i, count: list.count, time: time)
                func byte(_ v: Double) -> UInt8 { UInt8(min(255, max(0, (v * 255).rounded()))) }
                func word(_ v: Double) -> Int { Int((v * 65535).rounded()) }
                var u = out.universes[f.universe] ?? [UInt8](repeating: 0, count: 512)
                for (k, role) in f.channels.enumerated() {
                    let v: UInt8
                    switch role {
                    case .dimmer: v = byte(dim)
                    case .red: v = byte(rgb.x)
                    case .green: v = byte(rgb.y)
                    case .blue: v = byte(rgb.z)
                    case .white: v = byte(white)
                    case .amber: v = byte(min(rgb.x, rgb.y * 2) * 0.6)
                    case .uv: v = byte(max(0, rgb.z - max(rgb.x, rgb.y)) * 0.5)
                    case .strobe: v = byte(dark ? 0 : g.strobe)
                    case .pan: v = UInt8(word(pan) >> 8)
                    case .panFine: v = UInt8(word(pan) & 255)
                    case .tilt: v = UInt8(word(tilt) >> 8)
                    case .tiltFine: v = UInt8(word(tilt) & 255)
                    case .open: v = 255
                    case .off: v = 0
                    }
                    u[f.address - 1 + k] = v
                }
                out.universes[f.universe] = u
            }
        }
        return out
    }

    /// Mittelt 16×9 BGRA-Pixel zu 16 kräftigen Farben von links nach rechts
    static func columns(_ px: [UInt8], width w: Int = 16, height h: Int = 9) -> [SIMD3<Double>] {
        guard px.count >= w * h * 4 else { return [] }
        return (0..<w).map { x in
            var sum = SIMD3<Double>.zero, weight = 0.001
            for y in 0..<h {
                let i = (y * w + x) * 4
                let c = SIMD3(Double(px[i + 2]), Double(px[i + 1]), Double(px[i])) / 255
                let k = max(c.x, c.y, c.z)
                sum += c * k; weight += k
            }
            // Mittelwerte sind blass: Grauanteil abziehen, Helligkeit behalten
            let c = sum / weight, top = max(c.x, c.y, c.z), low = min(c.x, c.y, c.z) * 0.85
            return top - low > 0.02 ? (c - SIMD3(repeating: low)) * (top / (top - low)) : c
        }
    }
}

/// Art-Net über UDP
final class ArtNet {
    static let port: UInt16 = 6454
    private let fd: Int32
    private var sequence: UInt8 = 0

    init() {
        fd = socket(AF_INET, SOCK_DGRAM, 0)
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
    }
    deinit { close(fd) }

    static func packet(universe: Int, sequence: UInt8, data: [UInt8]) -> [UInt8] {
        Array("Art-Net\0".utf8) + [0x00, 0x50, 0, 14, sequence, 0, UInt8(universe & 255), UInt8(universe >> 8 & 127), UInt8(data.count >> 8), UInt8(data.count & 255)] + data
    }

    /// Leere Adresse = Broadcast. nil bei ungültiger Adresse.
    static func address(_ host: String) -> in_addr? {
        var a = in_addr()
        let h = host.trimmingCharacters(in: .whitespaces)
        return inet_pton(AF_INET, h.isEmpty ? "255.255.255.255" : h, &a) == 1 ? a : nil
    }

    /// Liefert einen Fehlertext oder nil
    func send(_ universes: [Int: [UInt8]], host: String, port: UInt16 = ArtNet.port) -> String? {
        guard fd >= 0 else { return "Netzwerk nicht verfügbar" }
        guard let ip = Self.address(host) else { return "Ungültige IP-Adresse" }
        sequence = sequence == 255 ? 1 : sequence + 1
        var to = sockaddr_in()
        to.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        to.sin_family = sa_family_t(AF_INET)
        to.sin_port = port.bigEndian
        to.sin_addr = ip
        var problem: String?
        for (u, data) in universes {
            let p = Self.packet(universe: u, sequence: sequence, data: data)
            let n = withUnsafePointer(to: &to) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, p, p.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
            if n != p.count && errno != EAGAIN { problem = "Senden fehlgeschlagen: \(String(cString: strerror(errno)))" }
        }
        return problem
    }
}

/// Rechnet und sendet 40-mal je Sekunde auf eigenem Thread, unabhängig vom Bild
final class LightEngine {
    struct Input { var lighting: Lighting; var beat: Double; var picture: [SIMD3<Double>] }
    private let work = DispatchQueue(label: "flimmer.dmx", qos: .userInteractive)
    private let lock = NSLock()
    private let net = ArtNet()
    private let input: () -> Input?
    private var timer: DispatchSourceTimer?
    private var target: (host: String, universes: Set<Int>)?     // nur auf `work`
    private var serial: USBDMX?                                  // nur auf `work`
    // durch `lock` geschützt
    private var _sending = false, _dark = false, _usb: USBAdapter?
    private var _colors: [UUID: SIMD3<Double>] = [:]
    private var _problem: String?

    init(input: @escaping () -> Input?) { self.input = input }

    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }
    var colors: [UUID: SIMD3<Double>] { locked { _colors } }
    var problem: String? { locked { _problem } }
    /// Mit `usb` gehen die Werte an den Adapter, sonst als Art-Net ins Netz
    func set(sending: Bool, dark: Bool, usb: USBAdapter? = nil) { locked { _sending = sending; _dark = dark; _usb = usb } }

    func start() {
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: work)
        t.schedule(deadline: .now(), repeating: .milliseconds(25), leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
    }

    private func tick() {
        let (sending, dark, usb) = locked { (_sending, _dark, _usb) }
        guard let i = input() else { return }
        let r = Light.compute(i.lighting, time: ProcessInfo.processInfo.systemUptime, beat: i.beat, picture: i.picture, dark: dark)
        locked { _colors = r.colors }
        guard sending else { release(); return }
        if let usb {
            releaseNet()
            if serial?.adapter != usb { serial?.stop(); serial = USBDMX(usb) }
            serial!.send(r.universes[usb.universe] ?? [UInt8](repeating: 0, count: 512))
            let p = serial!.problem
            locked { _problem = p }
            return
        }
        releaseSerial()
        let host = i.lighting.host
        // Nach Umpatchen oder neuer Adresse nichts Leuchtendes zurücklassen
        if let old = target {
            let gone = old.host != host ? old.universes : old.universes.subtracting(r.universes.keys)
            if !gone.isEmpty { zero(gone, old.host) }
        }
        let p = net.send(r.universes, host: host)
        locked { _problem = p }
        target = (host, Set(r.universes.keys))
    }
    private func zero(_ universes: Set<Int>, _ host: String) {
        for _ in 0..<3 { _ = net.send(Dictionary(uniqueKeysWithValues: universes.map { ($0, [UInt8](repeating: 0, count: 512)) }), host: host) }
    }
    private func release() { releaseNet(); releaseSerial() }
    private func releaseSerial() {
        if let s = serial { s.stop(); serial = nil; locked { _problem = nil } }
    }
    private func releaseNet() {
        if let t = target { zero(t.universes, t.host); target = nil; locked { _problem = nil } }
    }
    /// Lampen aus und anhalten; wartet, bis die Pakete draußen sind
    func stop() { work.sync { timer?.cancel(); timer = nil; release() } }
}
