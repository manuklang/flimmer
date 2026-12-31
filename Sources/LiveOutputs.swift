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
    private var streaming = false
    // nur auf dem Render-Thread
    private var cache: CVMetalTextureCache?
    private var pool: (pool: CVPixelBufferPool, width: Int, height: Int)?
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
        locked { streaming = s != nil }
        if let s { streamer.start(s) } else { streamer.stop() }
    }
    var syphonInUse: Bool { locked { syphon }?.hasClients ?? false }
    var ndiViewers: Int { locked { ndi }?.viewers ?? 0 }

    func stop() { _ = setSyphon(false); _ = setNDI(false); setStream(nil); streamer.sound.stop() }

    func encode(_ cmd: MTLCommandBuffer, _ live: MTLTexture, now: Double) {
        let (syphon, ndi, streaming) = locked { (self.syphon, self.ndi, self.streaming) }
        if let syphon, let surface = syphon.surface(width: live.width, height: live.height) {
            var u = Uniforms()
            u.f.x = 1
            gpu.pass(cmd, surface, "f_flip", [live], u)
            cmd.addCompletedHandler { _ in syphon.publish() }
        }
        // Stream mit 30 Bildern je Sekunde, NDI mit allen
        let streamNow = streaming && now >= nextStream - 0.004
        if streamNow { nextStream = max(nextStream + 1.0 / 30, now) }
        let ndiNow = ndi?.isFree ?? false
        guard streamNow || ndiNow, let (px, held) = buffer(live.width, live.height), let target = CVMetalTextureGetTexture(held) else { return }
        gpu.pass(cmd, target, "f_copy", [live])
        cmd.addCompletedHandler { [streamer] _ in
            withExtendedLifetime(held) {
                if streamNow { streamer.frame(px, time: now) }
                if ndiNow { ndi?.send(px) }
            }
        }
    }

    /// Speicher, den GPU, Prozessor und Videokodierer ohne Kopie gemeinsam nutzen
    private func buffer(_ w: Int, _ h: Int) -> (CVPixelBuffer, CVMetalTexture)? {
        if pool?.width != w || pool?.height != h {
            var p: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, nil, [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: h,
                kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any](),
            ] as [CFString: Any] as CFDictionary, &p)
            pool = p.map { ($0, w, h) }
        }
        guard let pool, let cache else { return nil }
        var px: CVPixelBuffer?
        // Hängt ein Empfänger, fallen Bilder aus, statt dass der Speicher vollläuft
        CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool.pool, [kCVPixelBufferPoolAllocationThresholdKey: 12] as CFDictionary, &px)
        guard let px else { return nil }
        var t: CVMetalTexture?
        let usage = [kCVMetalTextureUsage: MTLTextureUsage([.renderTarget, .shaderRead]).rawValue] as CFDictionary
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, px, usage, .bgra8Unorm, w, h, 0, &t)
        return t.map { (px, $0) }
    }
}
