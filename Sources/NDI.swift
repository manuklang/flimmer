import CoreVideo
import Darwin
import Foundation
import Metal

/// Lädt die kostenlose NDI-Laufzeit, falls sie installiert ist. Sie wird nicht mitgeliefert (eigene Lizenz).
/// Die Aufzeichnungen sind nach Processing.NDI.structs.h aufgebaut und werden hier Byte für Byte beschrieben.
enum NDI {
    static let download = URL(string: "https://ndi.link/NDIRedistV6Apple")!
    private static let lock = NSLock()
    private static var _library: Library?

    /// Sucht bei jedem Aufruf neu, bis die Laufzeit gefunden ist: Man darf sie bei laufender App installieren
    static var library: Library? {
        lock.lock(); defer { lock.unlock() }
        if _library == nil { _library = Library() }
        return _library
    }

    final class Library {
        typealias Make = @convention(c) (UnsafeRawPointer?) -> UnsafeMutableRawPointer?
        typealias Drop = @convention(c) (UnsafeMutableRawPointer?) -> Void
        typealias Give = @convention(c) (UnsafeMutableRawPointer?, UnsafeRawPointer?) -> Void
        typealias Count = @convention(c) (UnsafeMutableRawPointer?, UInt32) -> Int32
        typealias Sources = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<UInt32>) -> UnsafeRawPointer?
        typealias Capture = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UInt32) -> Int32
        let sendCreate: Make, sendDestroy: Drop, sendVideo: Give, viewers: Count
        let findCreate: Make, findSources: Sources
        let receiveCreate: Make, receiveDestroy: Drop, capture: Capture, freeVideo: Give

        init?() {
            var paths = ["NDI_RUNTIME_DIR_V6", "NDI_RUNTIME_DIR_V5"].compactMap { ProcessInfo.processInfo.environment[$0].map { $0 + "/libndi.dylib" } }
            paths += ["/usr/local/lib/libndi.dylib", "/opt/homebrew/lib/libndi.dylib", "/Library/NDI SDK for Apple/lib/macOS/libndi.dylib"]
            guard let path = paths.first(where: { FileManager.default.fileExists(atPath: $0) }), let h = dlopen(path, RTLD_NOW | RTLD_LOCAL) else { return nil }
            func f<T>(_ name: String, _ t: T.Type) -> T? { dlsym(h, "NDIlib_" + name).map { unsafeBitCast($0, to: t) } }
            typealias Begin = @convention(c) () -> Bool
            guard let begin = f("initialize", Begin.self), begin(),
                  let a = f("send_create", Make.self), let b = f("send_destroy", Drop.self), let c = f("send_send_video_v2", Give.self), let d = f("send_get_no_connections", Count.self),
                  let e = f("find_create_v2", Make.self), let g = f("find_get_current_sources", Sources.self),
                  let i = f("recv_create_v3", Make.self), let j = f("recv_destroy", Drop.self), let k = f("recv_capture_v2", Capture.self), let l = f("recv_free_video_v2", Give.self)
            else { return nil }
            (sendCreate, sendDestroy, sendVideo, viewers) = (a, b, c, d)
            (findCreate, findSources) = (e, g)
            (receiveCreate, receiveDestroy, capture, freeVideo) = (i, j, k, l)
        }
    }

    static func fourCC(_ s: String) -> UInt32 { s.utf8.reversed().reduce(0) { $0 << 8 | UInt32($1) } }

    /// Nullgefüllter Speicher für eine C-Aufzeichnung
    static func record<T>(_ size: Int, _ body: (UnsafeMutableRawPointer) -> T) -> T {
        let p = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 16)
        defer { p.deallocate() }
        memset(p, 0, size)
        return body(p)
    }

    // MARK: Quellen im Netz

    private static var finder: UnsafeMutableRawPointer?
    /// Namen aller sichtbaren NDI-Quellen. Der erste Aufruf startet die Suche, Ergebnisse kommen nach und nach.
    static func sources() -> [String] {
        guard let lib = library else { return [] }
        lock.lock(); defer { lock.unlock() }
        if finder == nil { finder = record(24) { p in p.storeBytes(of: true, as: Bool.self); return lib.findCreate(p) } }
        guard let finder else { return [] }
        var n: UInt32 = 0
        guard let list = lib.findSources(finder, &n) else { return [] }
        return (0..<Int(n)).compactMap { list.load(fromByteOffset: $0 * 16, as: UnsafePointer<CChar>?.self).map { String(cString: $0) } }.sorted()
    }

    // MARK: Senden

    final class Sender {
        private let lib: Library, instance: UnsafeMutableRawPointer
        init?(name: String) {
            guard let l = NDI.library else { return nil }
            let made = name.withCString { n in
                NDI.record(24) { p -> UnsafeMutableRawPointer? in p.storeBytes(of: n, as: UnsafePointer<CChar>.self); return l.sendCreate(p) }
            }
            guard let made else { return nil }
            lib = l; instance = made
        }
        deinit { lib.sendDestroy(instance) }
        var viewers: Int { Int(lib.viewers(instance, 0)) }

        func send(_ px: CVPixelBuffer) {
            guard CVPixelBufferLockBaseAddress(px, .readOnly) == kCVReturnSuccess else { return }
            defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
            NDI.record(72) { p in
                p.storeBytes(of: Int32(CVPixelBufferGetWidth(px)), toByteOffset: 0, as: Int32.self)
                p.storeBytes(of: Int32(CVPixelBufferGetHeight(px)), toByteOffset: 4, as: Int32.self)
                p.storeBytes(of: NDI.fourCC("BGRX"), toByteOffset: 8, as: UInt32.self)
                p.storeBytes(of: 60, toByteOffset: 12, as: Int32.self)
                p.storeBytes(of: 1, toByteOffset: 16, as: Int32.self)
                p.storeBytes(of: 1, toByteOffset: 24, as: Int32.self)               // Vollbilder
                p.storeBytes(of: Int64.max, toByteOffset: 32, as: Int64.self)       // Zeit setzt NDI
                p.storeBytes(of: CVPixelBufferGetBaseAddress(px), toByteOffset: 40, as: UnsafeMutableRawPointer?.self)
                p.storeBytes(of: Int32(CVPixelBufferGetBytesPerRow(px)), toByteOffset: 48, as: Int32.self)
                lib.sendVideo(instance, p)
            }
        }
    }

    /// Sendet auf eigener Warteschlange. Ist sie noch mit dem letzten Bild beschäftigt, fällt das nächste aus.
    final class Output {
        private let sender: Sender
        private let queue = DispatchQueue(label: "flimmer.ndi", qos: .userInitiated)
        private let lock = NSLock()
        private var busy = false
        init?(name: String) { guard let s = Sender(name: name) else { return nil }; sender = s }
        var viewers: Int { sender.viewers }
        var isFree: Bool { lock.lock(); defer { lock.unlock() }; return !busy }
        func send(_ px: CVPixelBuffer) {
            lock.lock()
            if busy { lock.unlock(); return }
            busy = true
            lock.unlock()
            queue.async { [self] in
                sender.send(px)
                lock.lock(); busy = false; lock.unlock()
            }
        }
    }

    // MARK: Empfangen

    /// Empfängt eine Quelle auf eigenem Thread. Verschwindet sie, bleibt das letzte Bild stehen, bis sie wiederkommt.
    final class Receiver: LiveInput {
        private let lock = NSLock()
        private var latest: (data: [UInt8], width: Int, height: Int, stride: Int)?
        private var stopped = false
        private var textures: [MTLTexture] = []
        private var turn = 0
        private(set) var texture: MTLTexture?
        private let device: MTLDevice
        let upsideDown = false

        init(name: String, device: MTLDevice) {
            self.device = device
            Thread.detachNewThread { [weak self] in
                guard let lib = NDI.library else { return }
                let made = name.withCString { n in
                    NDI.record(40) { p -> UnsafeMutableRawPointer? in
                        p.storeBytes(of: n, as: UnsafePointer<CChar>.self)
                        p.storeBytes(of: 0, toByteOffset: 16, as: Int32.self)        // BGRX/BGRA
                        p.storeBytes(of: 100, toByteOffset: 20, as: Int32.self)      // volle Qualität
                        return lib.receiveCreate(p)
                    }
                }
                guard let made else { return }
                defer { lib.receiveDestroy(made) }
                while self?.isRunning == true {
                    NDI.record(72) { p in
                        guard lib.capture(made, p, nil, nil, 200) == 1 else { return }
                        defer { lib.freeVideo(made, p) }
                        let w = Int(p.load(fromByteOffset: 0, as: Int32.self)), h = Int(p.load(fromByteOffset: 4, as: Int32.self))
                        let stride = Int(p.load(fromByteOffset: 48, as: Int32.self)), kind = p.load(fromByteOffset: 8, as: UInt32.self)
                        guard let d = p.load(fromByteOffset: 40, as: UnsafeRawPointer?.self), (1...16384).contains(w), (1...16384).contains(h), stride >= w * 4,
                              kind == NDI.fourCC("BGRX") || kind == NDI.fourCC("BGRA") else { return }
                        var bytes = Array(UnsafeRawBufferPointer(start: d, count: stride * h))
                        if kind == NDI.fourCC("BGRX") { bytes.withUnsafeMutableBufferPointer { b in for i in Swift.stride(from: 3, to: b.count, by: 4) { b[i] = 255 } } }
                        else { NDI.premultiply(&bytes) }
                        self?.store(bytes, w, h, stride)
                    }
                }
            }
        }
        private var isRunning: Bool { lock.lock(); defer { lock.unlock() }; return !stopped }
        private func store(_ d: [UInt8], _ w: Int, _ h: Int, _ s: Int) { lock.lock(); latest = (d, w, h, s); lock.unlock() }
        func close() { lock.lock(); stopped = true; lock.unlock() }
        deinit { close() }

        /// Render-Thread: lädt das neueste Bild in eine Textur
        func refresh() {
            lock.lock(); let new = latest; latest = nil; lock.unlock()
            guard let new else { return }
            if textures.first?.width != new.width || textures.first?.height != new.height {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: new.width, height: new.height, mipmapped: false)
                d.usage = .shaderRead
                textures = (0..<4).compactMap { _ in device.makeTexture(descriptor: d) }     // reihum, damit die GPU nie aus einer liest, die gerade beschrieben wird
                guard textures.count == 4 else { textures = []; return }
            }
            turn = (turn + 1) % 4
            textures[turn].replace(region: MTLRegionMake2D(0, 0, new.width, new.height), mipmapLevel: 0, withBytes: new.data, bytesPerRow: new.stride)
            texture = textures[turn]
        }
    }

    static func premultiply(_ b: inout [UInt8]) {
        b.withUnsafeMutableBufferPointer { b in
            for i in stride(from: 0, to: b.count - 3, by: 4) where b[i + 3] < 255 {
                let a = Int(b[i + 3])
                for k in 0..<3 { b[i + k] = UInt8((Int(b[i + k]) * a + 127) / 255) }
            }
        }
    }
}
