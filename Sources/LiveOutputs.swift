import CoreVideo
import Foundation
import Metal

/// Gibt das Livebild an andere Programme und ins Netz: Syphon, NDI und Stream. Läuft auch ohne Ausgabe-Bildschirm.
final class LiveOutputs {
    let streamer = Streamer()
    private let gpu: GPU
    private let lock = NSLock()
    private var syphon: SyphonOutput?
    private var ndi: NDI.Output?
    private var streamHeight: Int?           // nil: kein Stream
    // nur auf dem Render-Thread
    private var cache: CVMetalTextureCache?
    private var pools: [Int: CVPixelBufferPool] = [:]       // je Bildhöhe
    private var nextStream = 0.0

    init(_ gpu: GPU) {
        self.gpu = gpu
        CVMetalTextureCacheCreate(nil, nil, gpu.device, nil, &cache)
    }
    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }

    /// false, wenn Syphon nicht startet
    func setSyphon(_ on: Bool) -> Bool {
        guard on != (locked { syphon != nil }) else { return true }
        let new = on ? SyphonOutput(name: "Livebild", device: gpu.device) : nil
        let old = locked { () -> SyphonOutput? in defer { syphon = new }; return syphon }
        old?.stop()
        return !on || new != nil
    }
    /// false, wenn die NDI-Laufzeit fehlt
    func setNDI(_ on: Bool) -> Bool {
        guard on != (locked { ndi != nil }) else { return true }
        let new = on ? NDI.Output(name: "Flimmer") : nil
        locked { ndi = new }
        return !on || new != nil
    }
    func setStream(_ s: StreamSettings?) {
        locked { streamHeight = s?.height }
        if let s { streamer.start(s) } else { streamer.stop() }
    }
    var syphonInUse: Bool { locked { syphon }?.hasClients ?? false }
    var ndiViewers: Int { locked { ndi }?.viewers ?? 0 }

    func stop() { _ = setSyphon(false); _ = setNDI(false); setStream(nil); streamer.sound.stop() }

    func encode(_ cmd: MTLCommandBuffer, _ live: MTLTexture, now: Double) {
        let (syphon, ndi, streamHeight) = locked { (self.syphon, self.ndi, self.streamHeight) }
        if let syphon, let surface = syphon.surface(width: live.width, height: live.height) {
            var u = Uniforms()
            u.f.x = 1
            gpu.pass(cmd, surface, "f_flip", [live], u)
            cmd.addCompletedHandler { _ in syphon.publish() }
        }
        // Stream mit 30 Bildern je Sekunde, NDI mit allen
        let streamNow = streamHeight != nil && now >= nextStream - 0.004
        if streamNow { nextStream = max(nextStream + 1.0 / 30, now) }
        let ndiNow = ndi?.isFree ?? false
        // NDI bekommt das Livebild in voller Größe, der Stream die eingestellte
        var wanted: [Int: (stream: Bool, ndi: Bool)] = [:]
        if ndiNow { wanted[live.height, default: (false, false)].ndi = true }
        if streamNow, let h = streamHeight { wanted[h, default: (false, false)].stream = true }
        pools = pools.filter { $0.key == streamHeight || (ndi != nil && $0.key == live.height) }
        for (h, to) in wanted {
            guard let (px, held) = buffer(h), let target = CVMetalTextureGetTexture(held) else { continue }
            gpu.pass(cmd, target, "f_copy", [live])
            cmd.addCompletedHandler { [streamer] _ in
                withExtendedLifetime(held) {
                    if to.stream { streamer.frame(px, time: now) }
                    if to.ndi { ndi?.send(px) }
                }
            }
        }
    }

    /// Speicher, den GPU, Prozessor und Videokodierer ohne Kopie gemeinsam nutzen
    private func buffer(_ h: Int) -> (CVPixelBuffer, CVMetalTexture)? {
        let w = h * 16 / 9
        if pools[h] == nil {
            var p: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, nil, [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: h,
                kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any](),
            ] as [CFString: Any] as CFDictionary, &p)
            pools[h] = p
        }
        guard let pool = pools[h], let cache else { return nil }
        var px: CVPixelBuffer?
        // Hängt ein Empfänger, fallen Bilder aus, statt dass der Speicher vollläuft
        CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool, [kCVPixelBufferPoolAllocationThresholdKey: 12] as CFDictionary, &px)
        guard let px else { return nil }
        var t: CVMetalTexture?
        let usage = [kCVMetalTextureUsage: MTLTextureUsage([.renderTarget, .shaderRead]).rawValue] as CFDictionary
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, px, usage, .bgra8Unorm, w, h, 0, &t)
        return t.map { (px, $0) }
    }
}
