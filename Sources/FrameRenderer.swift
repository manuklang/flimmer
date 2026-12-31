import CoreGraphics
import Foundation
import Metal

/// Setzt aus einem Projekt das Live- und das Vorschaubild zusammen. Nicht threadsicher: ein Thread je Instanz.
final class FrameRenderer {
    let gpu: GPU
    let queue: MTLCommandQueue
    let width: Int, height: Int
    private(set) var live: MTLTexture
    let preview: MTLTexture
    private var spare: MTLTexture
    private let effected: MTLTexture
    private var runtimes: [UUID: ClipRuntime] = [:]
    private var onAir: [ClipRuntime?] = Array(repeating: nil, count: Project.layerCount)
    private var onAirParams: [Params] = Array(repeating: Params(), count: Project.layerCount)
    private var frame = 0

    init(gpu: GPU, width: Int, height: Int) throws {
        guard let q = gpu.device.makeCommandQueue() else { throw GPUError(errorDescription: "Metal-Warteschlange konnte nicht angelegt werden.") }
        self.gpu = gpu
        queue = q
        self.width = width
        self.height = height
        live = gpu.texture(width, height)
        spare = gpu.texture(width, height)
        preview = gpu.texture(width, height)
        effected = gpu.texture(width, height)
    }

    private func runtime(_ clip: Clip) -> ClipRuntime {
        if let r = runtimes[clip.id], r.source == clip.source { return r }
        let r = ClipRuntime(clip, gpu: gpu, queue: queue, width: width, height: height)
        runtimes[clip.id] = r
        return r
    }

    func render(_ cmd: MTLCommandBuffer, _ p: Project, preview cell: CellRef?, blackout: Bool, dt: Double, beat: Double, strokes: [Stroke] = []) {
        frame += 1
        let time = Float(frame) / 60
        let liveIDs = Set(p.layers.compactMap { $0.activeClip?.id })
        let previewClip = cell.flatMap { p[$0] }
        // Laufzeiten, die niemand mehr zeigt. Was noch auf Sendung steht, lebt über onAir weiter.
        let old = runtimes
        runtimes = runtimes.filter { liveIDs.contains($0.key) || $0.key == previewClip?.id }
        let previous = onAir

        gpu.pass(cmd, live, "f_black")
        for (i, layer) in p.layers.enumerated() {
            guard let clip = layer.activeClip else { onAir[i] = nil; continue }
            let r = runtime(clip)
            r.render(cmd, clip.params, dt: dt, beat: beat, frame: frame, strokes: strokes.filter(\.live))
            if r.ready {
                onAir[i] = r
                onAirParams[i] = clip.params
            } else {
                // Neuer Clip hat noch kein Bild: der alte läuft weiter
                onAir[i]?.render(cmd, onAirParams[i], dt: dt, beat: beat, frame: frame, strokes: [])
            }
            guard let shown = onAir[i] else { continue }
            let gain = p.gain(i)
            guard gain > 0 else { continue }
            var u = Uniforms()
            u.f = SIMD4(Float(layer.blend.rawValue), Float(gain), 0, 0)
            gpu.pass(cmd, spare, "f_blend", [live, effects(cmd, layer, shown.output, clip.params, beat, time)], u)
            swap(&live, &spare)
        }
        if blackout { gpu.pass(cmd, live, "f_black") }

        gpu.pass(cmd, spare, "f_black")
        if let cell, let clip = previewClip {
            let r = runtime(clip)
            r.render(cmd, clip.params, dt: dt, beat: beat, frame: frame, strokes: strokes.filter { !$0.live })
            var u = Uniforms()
            u.f.y = r.ready ? 1 : 0
            gpu.pass(cmd, preview, "f_blend", [spare, effects(cmd, p.layers[cell.layer], r.output, clip.params, beat, time)], u)
        } else {
            gpu.pass(cmd, preview, "f_black")
        }

        // Videos anhalten, die weder geladen noch gezeigt werden
        let kept = Set(runtimes.values.map(ObjectIdentifier.init) + onAir.compactMap { $0.map(ObjectIdentifier.init) })
        var closed = Set<ObjectIdentifier>()
        for r in Array(old.values) + previous.compactMap({ $0 }) where !kept.contains(ObjectIdentifier(r)) {
            if closed.insert(ObjectIdentifier(r)).inserted { r.close() }
        }
    }

    private func effects(_ cmd: MTLCommandBuffer, _ layer: Layer, _ tex: MTLTexture, _ p: Params, _ beat: Double, _ time: Float) -> MTLTexture {
        guard layer.hasEffects else { return tex }
        var u = Uniforms()
        u.a = SIMD4(0, time, Float(beat), 0)
        u.setPalette(p.palette)
        u.f = SIMD4(Float(layer.neon), Float(layer.glitch), Float(layer.strobe), Float(layer.strobeRate))
        gpu.pass(cmd, effected, "f_layer", [tex], u)
        return effected
    }

    func closeAll() {
        for r in runtimes.values { r.close() }
        for r in onAir { r?.close() }
        runtimes = [:]
        onAir = Array(repeating: nil, count: Project.layerCount)
    }
}

/// Kleine Standbilder für Mediathek und Raster, auf eigener Warteschlange
final class Thumbnails {
    static let width = 192, height = 108
    private let gpu: GPU
    private let queue: MTLCommandQueue
    private let work = DispatchQueue(label: "flimmer.thumbnails", qos: .utility)
    private var cache: [String: CGImage] = [:]     // nur auf `work`

    init(_ gpu: GPU) throws {
        guard let q = gpu.device.makeCommandQueue() else { throw GPUError(errorDescription: "Metal-Warteschlange konnte nicht angelegt werden.") }
        self.gpu = gpu
        queue = q
    }

    static func key(_ c: Clip) -> String {
        if let path = c.source.path { return path }
        if c.source.isLiveInput { return "eingang" }
        let p = c.params
        let text = c.source.generator == .text ? "\(p.textStyle.rawValue)/\(p.text)" : ""
        return "\(c.source.generator!.rawValue)/\(p.palette.rawValue)/\(Int(p.amount * 20))/\(Int(p.scale * 20))/\(text)"
    }

    func image(_ clip: Clip) async -> CGImage? {
        await withCheckedContinuation { done in
            work.async { [self] in
                let key = Self.key(clip)
                if cache[key] == nil { cache[key] = make(clip) }
                done.resume(returning: cache[key])
            }
        }
    }

    private func make(_ clip: Clip) -> CGImage? {
        switch clip.source {
        case .syphon, .ndi: return nil          // zeigt ein Symbol
        case .video(let path):
            let g = AVAssetImageGeneratorBox(path)
            return g.frame()
        case .image(let path):
            guard let img = ClipRuntime.loadImage(path) else { return nil }
            let k = min(1, 320 / Double(max(img.width, img.height)))
            guard let ctx = GPU.bitmap(max(1, Int(Double(img.width) * k)), max(1, Int(Double(img.height) * k))) else { return nil }
            ctx.interpolationQuality = .medium
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
            return ctx.makeImage()
        case .generator(let g):
            let r = ClipRuntime(clip, gpu: gpu, queue: queue, width: Self.width, height: Self.height, startTime: 3.4)
            var p = clip.params
            p.background = 1; p.auto = true; p.speed = 1
            for i in 0..<(g == .smoke ? 70 : 1) {
                guard let cmd = queue.makeCommandBuffer() else { return nil }
                r.render(cmd, p, dt: g == .smoke ? 1 / 30 : 0, beat: 0.1, frame: i, strokes: [])
                cmd.commit()
            }
            return gpu.image(r.output, queue: queue)
        }
    }
}
