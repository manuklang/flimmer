import AVFoundation
import CoreMedia
import Foundation
import Network
import QuartzCore
import Security
import VideoToolbox

// MARK: AMF0

indirect enum AMF: Equatable {
    case number(Double), bool(Bool), string(String), object([String: AMF]), null

    var data: [UInt8] {
        func text(_ s: String) -> [UInt8] { let b = Array(s.utf8.prefix(65535)); return [UInt8(b.count >> 8), UInt8(b.count & 255)] + b }
        switch self {
        case .number(let n): return [0] + withUnsafeBytes(of: n.bitPattern.bigEndian) { Array($0) }
        case .bool(let b): return [1, b ? 1 : 0]
        case .string(let s): return [2] + text(s)
        case .object(let o): return [3] + o.sorted { $0.key < $1.key }.flatMap { text($0.key) + $0.value.data } + [0, 0, 9]
        case .null: return [5]
        }
    }

    /// Liest alle Werte; bricht bei Unlesbarem ab und liefert, was bis dahin da war
    static func decode(_ b: [UInt8]) -> [AMF] {
        var i = 0, out: [AMF] = []
        func text() -> String? {
            guard i + 2 <= b.count else { return nil }
            let n = Int(b[i]) << 8 | Int(b[i + 1])
            guard i + 2 + n <= b.count else { return nil }
            defer { i += 2 + n }
            return String(decoding: b[(i + 2)..<(i + 2 + n)], as: UTF8.self)
        }
        func fields(_ depth: Int) -> AMF? {
            var o: [String: AMF] = [:]
            while let k = text() {
                if k.isEmpty { if i < b.count, b[i] == 9 { i += 1 }; return .object(o) }
                guard let v = value(depth + 1) else { return nil }
                o[k] = v
            }
            return nil
        }
        func value(_ depth: Int) -> AMF? {
            guard i < b.count, depth < 16 else { return nil }
            let type = b[i]
            i += 1
            switch type {
            case 0:
                guard i + 8 <= b.count else { return nil }
                defer { i += 8 }
                return .number(Double(bitPattern: b[i..<(i + 8)].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }))
            case 1:
                guard i < b.count else { return nil }
                defer { i += 1 }
                return .bool(b[i] != 0)
            case 2: return text().map { .string($0) }
            case 3: return fields(depth)
            case 5, 6: return .null
            case 8: i += 4; return fields(depth)
            default: return nil
            }
        }
        while let v = value(0) { out.append(v) }
        return out
    }
}

// MARK: Verbindung

struct StreamAddress: Equatable {
    var host: String, port: UInt16, app: String, secure: Bool
    var url: String { "\(secure ? "rtmps" : "rtmp")://\(host)\(port == (secure ? 443 : 1935) ? "" : ":\(port)")/\(app)" }

    init?(_ s: String) {
        guard let c = URLComponents(string: s.trimmingCharacters(in: .whitespacesAndNewlines)), let scheme = c.scheme?.lowercased(),
              ["rtmp", "rtmps"].contains(scheme), let h = c.host, !h.isEmpty else { return nil }
        let path = c.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !path.isEmpty, c.port.map({ (1...65535).contains($0) }) ?? true else { return nil }
        secure = scheme == "rtmps"
        host = h
        port = UInt16(c.port ?? (secure ? 443 : 1935))
        app = path + (c.query.map { "?" + $0 } ?? "")
    }
}

/// Sendet einen RTMP-Strom. Alle Aufrufe und Rückrufe laufen auf `queue`.
final class RTMPConnection {
    var onReady: () -> Void = {}
    var onFailure: (String) -> Void = { _ in }
    private(set) var pending = 0            // Bytes, die noch nicht im Netz sind
    private(set) var sent = 0

    private let address: StreamAddress, key: String, queue: DispatchQueue
    private let net: NWConnection
    private var inbox: [UInt8] = []
    private var greeted = false, ready = false, over = false
    private var chunkIn = 128, chunkOut = 128
    private var received = 0, acknowledged = 0, window = 0
    private var streamID: UInt32 = 0
    private struct Incoming { var time = 0, length = 0, type: UInt8 = 0, extended = false, data: [UInt8] = [] }
    private var incoming: [Int: Incoming] = [:]

    init(_ a: StreamAddress, key: String, queue: DispatchQueue) {
        address = a
        self.key = key
        self.queue = queue
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = 10
        net = NWConnection(host: .init(a.host), port: .init(rawValue: a.port)!, using: NWParameters(tls: a.secure ? .init() : nil, tcp: tcp))
    }

    func open() {
        net.stateUpdateHandler = { [weak self] s in
            guard let self else { return }
            switch s {
            case .ready:
                self.write([3] + [UInt8](repeating: 0, count: 8) + (0..<1528).map { _ in UInt8.random(in: 0...255) })
                self.read()
            case .waiting(let e), .failed(let e): self.fail(Self.explain(e))
            default: break
            }
        }
        net.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 15) { [weak self] in
            if let self, !self.ready { self.fail("Der Server antwortet nicht.") }
        }
    }

    /// Meldet den Strom ab und schließt, sobald alles draußen ist
    func close() {
        guard !over else { return }
        over = true
        if ready {
            command([.string("FCUnpublish"), .number(6), .null, .string(key)])
            command([.string("deleteStream"), .number(7), .null, .number(Double(streamID))])
        }
        net.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [net] _ in net.cancel() })
        queue.asyncAfter(deadline: .now() + 2) { [net] in net.cancel() }
    }

    private static func explain(_ e: NWError) -> String {
        switch e {
        case .dns: return "Der Server wurde nicht gefunden. Prüfe Adresse und Internet."
        case .tls: return "Die verschlüsselte Verbindung kam nicht zustande."
        case .posix(.ECONNREFUSED): return "Der Server lehnt die Verbindung ab."
        default: return "Keine Verbindung: \(e.localizedDescription)"
        }
    }

    private func fail(_ why: String) {
        guard !over else { return }
        over = true
        net.cancel()
        onFailure(why)
    }

    private func write(_ b: [UInt8]) {
        pending += b.count
        net.send(content: b, completion: .contentProcessed { [weak self] e in
            guard let self else { return }
            self.pending -= b.count
            self.sent += b.count
            if let e { self.fail(Self.explain(e)) }
        })
    }

    private func read() {
        net.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] d, _, done, e in
            guard let self, !self.over else { return }
            if let d {
                self.inbox += d
                self.received += d.count
                self.digest()
            }
            if done || e != nil {
                self.fail(self.ready ? "Der Server hat die Verbindung beendet." : "Der Server hat die Verbindung beendet. Prüfe Adresse und Streamschlüssel.")
            } else { self.read() }
        }
    }

    private func digest() {
        if !greeted {
            guard inbox.count >= 3073 else { return }
            greeted = true
            write(Array(inbox[1..<1537]))           // C2 = S1
            inbox.removeFirst(3073)
            control(1, 4096)
            chunkOut = 4096
            command([.string("connect"), .number(1), .object([
                "app": .string(address.app), "type": .string("nonprivate"), "flashVer": .string("FMLE/3.0 (compatible; Flimmer)"), "tcUrl": .string(address.url),
            ])])
        }
        while !over, let used = chunk() { inbox.removeFirst(used) }
        if window > 0, received - acknowledged >= window / 2 {
            acknowledged = received
            control(3, UInt32(truncatingIfNeeded: received))
        }
    }

    /// Liest einen Abschnitt und liefert seine Länge, oder nil, wenn noch Bytes fehlen
    private func chunk() -> Int? {
        guard let first = inbox.first else { return nil }
        let format = Int(first >> 6)
        var id = Int(first & 63), p = 1
        if id < 2 {
            let n = id + 1
            guard inbox.count >= 1 + n else { return nil }
            id = 64 + Int(inbox[1]) + (n == 2 ? Int(inbox[2]) << 8 : 0)
            p += n
        }
        func big(_ at: Int, _ n: Int) -> Int { inbox[at..<(at + n)].reduce(0) { $0 << 8 | Int($1) } }
        let header = [11, 7, 3, 0][format]
        guard inbox.count >= p + header else { return nil }
        var m = incoming[id] ?? Incoming()
        if format < 3 { m.time = big(p, 3); m.extended = m.time == 0xFFFFFF }
        if format < 2 { m.length = big(p + 3, 3); m.type = inbox[p + 6] }
        p += header
        if m.extended { p += 4 }
        guard m.length <= 1 << 20 else { fail("Der Server antwortet unverständlich."); return nil }
        let n = min(chunkIn, m.length - m.data.count)
        guard n >= 0, inbox.count >= p + n else { return nil }
        m.data += inbox[p..<(p + n)]
        let complete = m.data.count == m.length, data = m.data
        if complete { m.data = [] }
        incoming[id] = m
        if complete { handle(m.type, data) }
        return p + n
    }

    private func handle(_ type: UInt8, _ d: [UInt8]) {
        func number() -> Int { d.prefix(4).reduce(0) { $0 << 8 | Int($1) } }
        switch type {
        case 1 where d.count >= 4: chunkIn = max(1, number() & 0x7FFFFFFF)
        case 5 where d.count >= 4: window = number()
        case 4 where d.count >= 6 && d[0] == 0 && d[1] == 6: send(type: 4, channel: 2, stream: 0, time: 0, [0, 7] + d[2..<6])
        case 20:
            let v = AMF.decode(d)
            guard case .string(let name)? = v.first else { return }
            let transaction: Double = v.count > 1 ? { if case .number(let n) = v[1] { return n } else { return 0 } }() : 0
            switch (name, transaction) {
            case ("_result", 1):
                command([.string("releaseStream"), .number(2), .null, .string(key)])
                command([.string("FCPublish"), .number(3), .null, .string(key)])
                command([.string("createStream"), .number(4), .null])
            case ("_result", 4):
                if v.count > 3, case .number(let n) = v[3], n >= 0, n < 4e9 { streamID = UInt32(n) } else { streamID = 1 }
                command([.string("publish"), .number(5), .null, .string(key), .string("live")], stream: streamID)
            case ("_error", 1), ("_error", 4), ("_error", 5): fail("Der Server lehnt den Stream ab. \(Self.reason(v))")
            case ("onStatus", _):
                let info = v.last.flatMap { x -> [String: AMF]? in if case .object(let o) = x { return o } else { return nil } } ?? [:]
                if info["code"] == .string("NetStream.Publish.Start") {
                    if !ready { ready = true; onReady() }
                } else if info["level"] == .string("error") { fail("Der Server lehnt den Stream ab. \(Self.reason(v))") }
            default: break
            }
        default: break
        }
    }
    private static func reason(_ v: [AMF]) -> String {
        for case .object(let o) in v.reversed() { if case .string(let s)? = o["description"], !s.isEmpty { return s } }
        return "Prüfe den Streamschlüssel."
    }

    private func control(_ type: UInt8, _ v: UInt32) { send(type: type, channel: 2, stream: 0, time: 0, withUnsafeBytes(of: v.bigEndian) { Array($0) }) }
    private func command(_ v: [AMF], stream: UInt32 = 0) { send(type: 20, channel: 3, stream: stream, time: 0, v.flatMap(\.data)) }

    func metadata(_ o: [String: AMF]) { send(type: 18, channel: 4, stream: streamID, time: 0, [AMF.string("@setDataFrame"), .string("onMetaData"), .object(o)].flatMap(\.data)) }
    func video(_ b: [UInt8], time: UInt32) { send(type: 9, channel: 6, stream: streamID, time: time, b) }
    func audio(_ b: [UInt8], time: UInt32) { send(type: 8, channel: 5, stream: streamID, time: time, b) }

    private func send(type: UInt8, channel: UInt8, stream: UInt32, time: UInt32, _ body: [UInt8]) {
        write(Self.pack(type: type, channel: channel, stream: stream, time: time, body, chunk: chunkOut))
    }

    /// Zerlegt eine Nachricht in Abschnitte. Zeiten ab 0xFFFFFF (gut 4,6 Stunden) stehen in einem Zusatzfeld.
    static func pack(type: UInt8, channel: UInt8, stream: UInt32, time: UInt32, _ body: [UInt8], chunk: Int) -> [UInt8] {
        let long = time >= 0xFFFFFF, t = long ? 0xFFFFFF : time, n = body.count
        let extra = long ? withUnsafeBytes(of: time.bigEndian) { Array($0) } : []
        var out: [UInt8] = [channel, UInt8(t >> 16 & 255), UInt8(t >> 8 & 255), UInt8(t & 255), UInt8(n >> 16 & 255), UInt8(n >> 8 & 255), UInt8(n & 255), type]
        out.reserveCapacity(n + n / chunk * 5 + 16)
        out += withUnsafeBytes(of: stream.littleEndian) { Array($0) } + extra
        var i = 0
        repeat {
            if i > 0 { out.append(0xC0 | channel); out += extra }
            let e = min(n, i + chunk)
            out += body[i..<e]
            i = e
        } while i < n
        return out
    }
}

// MARK: Ton

/// Liefert fortlaufend AAC-Pakete: vom Audioeingang oder als Stille. Viele Plattformen verlangen eine Tonspur.
final class StreamAudio {
    static let rate = 48000.0
    static let header: [UInt8] = [0xAF, 0, 0x11, 0x90]          // AAC-LC, 48 kHz, Stereo
    private let lock = NSLock()
    private var ring: [SIMD2<Float>] = []
    private var flowing = false
    private var peak: Float = 0
    private var capture: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private let pcm = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
    private let encoder: AVAudioConverter?
    private var packets = 0

    init() {
        let aac = AVAudioFormat(settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Self.rate, AVNumberOfChannelsKey: 2])
        encoder = aac.flatMap { [pcm] in AVAudioConverter(from: pcm, to: $0) }
        encoder?.bitRate = 160_000
    }

    var level: Float { lock.lock(); defer { lock.unlock(); peak *= 0.6 }; return peak }

    /// Hauptthread. Liefert einen Fehlertext oder nil.
    func listen() -> String? {
        stop()
        let e = AVAudioEngine(), f = e.inputNode.outputFormat(forBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0, let stereo = AVAudioFormat(standardFormatWithSampleRate: f.sampleRate, channels: 2),
              let resample = AVAudioConverter(from: stereo, to: pcm) else { return "Kein Audioeingang gefunden. Der Stream läuft ohne Ton." }
        e.inputNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self, pcm] b, _ in
            guard let self, let src = b.floatChannelData, b.frameLength > 0, b.format.sampleRate == stereo.sampleRate,
                  let two = AVAudioPCMBuffer(pcmFormat: stereo, frameCapacity: b.frameLength),
                  let out = AVAudioPCMBuffer(pcmFormat: pcm, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * Self.rate / stereo.sampleRate) + 64) else { return }
            two.frameLength = b.frameLength
            let bytes = Int(b.frameLength) * 4
            memcpy(two.floatChannelData![0], src[0], bytes)
            memcpy(two.floatChannelData![1], src[b.format.channelCount > 1 ? 1 : 0], bytes)      // Mono auf beide Seiten
            var given = false
            resample.convert(to: out, error: nil) { _, status in
                status.pointee = given ? .noDataNow : .haveData
                defer { given = true }
                return given ? nil : two
            }
            self.add(out)
        }
        do { try e.start() } catch { e.inputNode.removeTap(onBus: 0); return "Der Audioeingang ließ sich nicht öffnen. Der Stream läuft ohne Ton." }
        capture = e
        // Anderes Mikrofon oder Interface eingesteckt
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: e, queue: .main) { [weak self] _ in _ = self?.listen() }
        return nil
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        capture?.inputNode.removeTap(onBus: 0)
        capture?.stop()
        capture = nil
        lock.lock(); ring = []; flowing = false; peak = 0; lock.unlock()
    }

    private func add(_ b: AVAudioPCMBuffer) {
        guard let c = b.floatChannelData else { return }
        lock.lock(); defer { lock.unlock() }
        for i in 0..<Int(b.frameLength) {
            let s = SIMD2(c[0][i], c[1][i])
            peak = max(peak, abs(s.x), abs(s.y))
            ring.append(s)
        }
        if ring.count > 24000 { ring.removeFirst(ring.count - 9600) }       // läuft die Quelle schneller, nicht immer später werden
    }

    func restart() { packets = 0 }

    /// Alle Pakete bis `elapsed` Sekunden nach Beginn
    func packets(until elapsed: Double) -> [(data: [UInt8], time: UInt32)] {
        var out: [(data: [UInt8], time: UInt32)] = []
        while Double(packets + 1) * 1024 / Self.rate <= elapsed, out.count < 200 {
            let time = UInt32(Double(packets) * 1024 / Self.rate * 1000)
            packets += 1
            if let d = encode() { out.append(([0xAF, 1] + d, time)) }
        }
        return out
    }

    private func encode() -> [UInt8]? {
        guard let encoder, let b = AVAudioPCMBuffer(pcmFormat: pcm, frameCapacity: 1024), let c = b.floatChannelData else { return nil }
        b.frameLength = 1024
        memset(c[0], 0, 4096); memset(c[1], 0, 4096)
        lock.lock()
        if !flowing { flowing = ring.count >= 4800 }        // 0,1 s Vorrat gegen Knackser
        if flowing {
            let n = min(1024, ring.count)
            for i in 0..<n { c[0][i] = ring[i].x; c[1][i] = ring[i].y }
            ring.removeFirst(n)
            if n < 1024 { flowing = false }
        }
        lock.unlock()
        let out = AVAudioCompressedBuffer(format: encoder.outputFormat, packetCapacity: 1, maximumPacketSize: max(2048, encoder.maximumOutputPacketSize))
        var given = false
        encoder.convert(to: out, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : b
        }
        guard out.packetCount > 0, let p = out.packetDescriptions?[0] else { return nil }
        return Array(UnsafeRawBufferPointer(start: out.data + Int(p.mStartOffset), count: Int(p.mDataByteSize)))
    }
}

// MARK: Streamer

struct StreamSettings: Equatable {
    var server = "", key = "", kbps = 6000, sound = false
    /// Bildhöhe des Streams, unabhängig vom Livebild
    var height = 1080
    /// Was noch fehlt, oder nil
    var problem: String? {
        if StreamAddress(server) == nil { return "Die Serveradresse muss so aussehen: rtmp://server/app" }
        if key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Trage den Streamschlüssel ein." }
        return nil
    }
}

/// Kodiert das Livebild (H.264) und schickt es an einen RTMP-Server. Bricht die Verbindung ab, verbindet er sich neu.
final class Streamer {
    enum State: Equatable { case off, connecting, live(since: Date), waiting(String) }
    struct Status { var state = State.off; var kbps = 0; var dropped = 0 }

    let sound = StreamAudio()
    private let queue = DispatchQueue(label: "flimmer.stream", qos: .userInitiated)
    private let lock = NSLock()
    private var _status = Status()
    // ab hier nur auf `queue`
    private var settings: StreamSettings?
    private var link: RTMPConnection?
    private var session: VTCompressionSession?
    private var size = (0, 0)
    private var origin = 0.0, live = false, headerSent = false, wantKey = true, choked = false
    private var timer: DispatchSourceTimer?
    private var measured = (time: 0.0, sent: 0)

    var status: Status { lock.lock(); defer { lock.unlock() }; return _status }
    private func update(_ f: (inout Status) -> Void) { lock.lock(); f(&_status); lock.unlock() }

    func start(_ s: StreamSettings) {
        update { $0 = Status(state: .connecting) }
        queue.async { [self] in
            end()
            settings = s
            connect()
        }
    }

    /// Wartet, bis der Strom abgemeldet ist
    func stop() {
        queue.sync { settings = nil; end() }
        update { $0 = Status() }
    }

    private func end() {
        timer?.cancel(); timer = nil
        live = false
        link?.close(); link = nil
        if let session { VTCompressionSessionInvalidate(session) }
        session = nil
    }

    private func connect() {
        guard let s = settings, let a = StreamAddress(s.server) else { return }
        let l = RTMPConnection(a, key: s.key.trimmingCharacters(in: .whitespacesAndNewlines), queue: queue)
        link = l
        l.onReady = { [weak self] in self?.begin() }
        l.onFailure = { [weak self, weak l] why in
            guard let self, let l, self.link === l else { return }
            self.end()
            self.update { $0.state = .waiting(why); $0.kbps = 0 }
            self.queue.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self, self.settings == s, self.link == nil else { return }
                self.update { $0.state = .connecting }
                self.connect()
            }
        }
        l.open()
    }

    private func begin() {
        origin = CACurrentMediaTime()
        live = true; headerSent = false; wantKey = true; choked = false
        measured = (origin, 0)
        sound.restart()
        update { $0.state = .live(since: Date()) }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: .milliseconds(10))
        t.setEventHandler { [weak self] in self?.pump() }
        t.resume()
        timer = t
    }

    private func pump() {
        guard live, headerSent, let link else { return }
        let now = CACurrentMediaTime()
        for p in sound.packets(until: now - origin) where !choked { link.audio(p.data, time: p.time) }
        if now - measured.time >= 2 {
            let rate = Double(link.sent - measured.sent) * 8 / 1000 / (now - measured.time)
            measured = (now, link.sent)
            update { $0.kbps = Int(rate) }
        }
    }

    /// Von der Engine, `time` nach CACurrentMediaTime
    func frame(_ px: CVPixelBuffer, time: Double) {
        queue.async { [self] in
            guard live, time >= origin, let s = settings, let link else { return }
            // Leitung zu langsam: Bilder auslassen, bis sie wieder frei ist, statt immer weiter hinterherzuhinken
            let second = s.kbps * 125
            if link.pending > second * 2 { choked = true }
            if choked {
                if link.pending > second / 4 { update { $0.dropped += 1 }; return }
                choked = false; wantKey = true
            }
            if session == nil { makeSession(CVPixelBufferGetWidth(px), CVPixelBufferGetHeight(px), s.kbps) }
            guard let session else { return }
            let options = wantKey ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary : nil
            wantKey = false
            let e = VTCompressionSessionEncodeFrame(session, imageBuffer: px, presentationTimeStamp: CMTime(seconds: time - origin, preferredTimescale: 90000),
                                                    duration: .invalid, frameProperties: options, infoFlagsOut: nil) { [weak self, weak link] status, _, sample in
                guard status == noErr, let sample else { return }
                self?.queue.async { if let self, let link, self.link === link { self.deliver(sample) } }
            }
            if e != noErr { VTCompressionSessionInvalidate(session); self.session = nil; wantKey = true }
        }
    }

    private func makeSession(_ w: Int, _ h: Int, _ kbps: Int) {
        var s: VTCompressionSession?
        guard VTCompressionSessionCreate(allocator: nil, width: Int32(w), height: Int32(h), codecType: kCMVideoCodecType_H264, encoderSpecification: nil,
                                         imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &s) == noErr, let s else {
            update { $0.state = .waiting("Dieser Mac kann das Bild nicht als H.264 kodieren.") }
            return
        }
        let p: [CFString: Any] = [
            kVTCompressionPropertyKey_RealTime: true, kVTCompressionPropertyKey_AllowFrameReordering: false,
            kVTCompressionPropertyKey_ProfileLevel: kVTProfileLevel_H264_High_AutoLevel, kVTCompressionPropertyKey_ExpectedFrameRate: 30,
            kVTCompressionPropertyKey_AverageBitRate: kbps * 1000, kVTCompressionPropertyKey_DataRateLimits: [kbps * 188, 1],
            kVTCompressionPropertyKey_MaxKeyFrameInterval: 60, kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration: 2,
            kVTCompressionPropertyKey_ColorPrimaries: kCVImageBufferColorPrimaries_ITU_R_709_2, kVTCompressionPropertyKey_TransferFunction: kCVImageBufferTransferFunction_ITU_R_709_2,
            kVTCompressionPropertyKey_YCbCrMatrix: kCVImageBufferYCbCrMatrix_ITU_R_709_2,
        ]
        for (k, v) in p { VTSessionSetProperty(s, key: k, value: v as CFTypeRef) }
        size = (w, h)
        session = s
        wantKey = true
    }

    private func deliver(_ sample: CMSampleBuffer) {
        guard live, let link, let s = settings, let block = CMSampleBufferGetDataBuffer(sample) else { return }
        let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]])?.first
        let isKey = !(info?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false)
        if !headerSent {
            guard isKey, let f = CMSampleBufferGetFormatDescription(sample),
                  let atoms = CMFormatDescriptionGetExtension(f, extensionKey: kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms) as? [String: Any],
                  let avc = atoms["avcC"] as? Data else { return }
            link.metadata(["width": .number(Double(size.0)), "height": .number(Double(size.1)), "framerate": .number(30), "videocodecid": .number(7),
                           "videodatarate": .number(Double(s.kbps)), "audiocodecid": .number(10), "audiodatarate": .number(160),
                           "audiosamplerate": .number(48000), "audiosamplesize": .number(16), "stereo": .bool(true), "encoder": .string("Flimmer")])
            link.video([0x17, 0, 0, 0, 0] + avc, time: 0)
            link.audio(StreamAudio.header, time: 0)
            headerSent = true
        }
        var body = [UInt8](repeating: 0, count: 5 + CMBlockBufferGetDataLength(block))
        body[0] = isKey ? 0x17 : 0x27
        body[1] = 1
        let n = body.count - 5
        guard body.withUnsafeMutableBytes({ CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: n, destination: $0.baseAddress! + 5) }) == noErr else { return }
        link.video(body, time: UInt32(max(0, CMSampleBufferGetPresentationTimeStamp(sample).seconds * 1000)))
    }
}

/// Der Streamschlüssel ist ein Geheimnis und liegt deshalb im Schlüsselbund, nicht im Projekt
enum KeyStore {
    private static let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "Flimmer Streamschlüssel", kSecAttrAccount: "rtmp"]
    static func load() -> String {
        var r: CFTypeRef?
        guard SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return "" }
        return String(decoding: d, as: UTF8.self)
    }
    static func save(_ s: String) {
        let v = [kSecValueData: Data(s.utf8)] as [CFString: Any]
        if s.isEmpty { SecItemDelete(query as CFDictionary) }
        else if SecItemUpdate(query as CFDictionary, v as CFDictionary) == errSecItemNotFound { SecItemAdd(query.merging(v) { $1 } as CFDictionary, nil) }
    }
}
