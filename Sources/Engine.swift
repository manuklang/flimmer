import AVFoundation
import CoreGraphics
import Foundation
import Metal
import QuartzCore

struct AVAssetImageGeneratorBox {
    let generator: AVAssetImageGenerator
    init(_ path: String) {
        generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: path)))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 320, height: 320)
    }
    /// Bild nach einer Sekunde, bei kurzen Clips das erste. Nur abseits des Hauptthreads aufrufen.
    func frame() -> CGImage? {
        (try? generator.copyCGImage(at: CMTime(seconds: 1, preferredTimescale: 600), actualTime: nil))
            ?? (try? generator.copyCGImage(at: .zero, actualTime: nil))
    }
}

/// Eine Fläche, auf der das Live- oder Vorschaubild erscheint
final class Surface {
    enum Kind { case live, preview, output }
    let layer = CAMetalLayer()
    let kind: Kind
    private let lock = NSLock()
    private var _visible = false
    /// Verdeckte Fenster werden ausgelassen, sonst bremst nextDrawable() alle anderen
    var visible: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _visible }
        set { lock.lock(); _visible = newValue; lock.unlock() }
    }

    init(_ kind: Kind, device: MTLDevice) {
        self.kind = kind
        layer.device = device
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = true
        layer.isOpaque = true
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    }
}

/// Taktgeber: rendert 60-mal pro Sekunde auf eigenem Thread, unabhängig von der Oberfläche
final class Engine {
    struct Snapshot { var project: Project; var preview: CellRef?; var blackout = false; var testPattern = false }

    let gpu: GPU
    let thumbnails: Thumbnails
    let outputs: LiveOutputs
    private let work = DispatchQueue(label: "flimmer.render", qos: .userInteractive)
    private let lock = NSLock()
    private let inFlight = DispatchSemaphore(value: 2)
    private var timer: DispatchSourceTimer?
    private var renderer: FrameRenderer?
    private var last = CACurrentMediaTime()
    private var pattern: (mapping: Mapping, texture: MTLTexture)?
    private let average: MTLTexture
    private let patternQueue: MTLCommandQueue?
    private(set) lazy var light = LightEngine { [weak self] in
        // Der Taktgeber kann noch einmal laufen, während die Engine schon abgebaut wird
        guard let self else { return nil }
        return self.locked { .init(lighting: self.snapshot.project.lighting, beat: self.beatClock, picture: self.picture) }
    }

    // durch `lock` geschützt
    private var snapshot: Snapshot
    private var strokes: [Stroke] = []
    private var surfaces: [Surface] = []
    private var beatClock = 0.0
    private var picture: [SIMD3<Double>] = []
    private var frames = 0
    private var fpsSince = CACurrentMediaTime()
    private var measured = 0

    init(_ s: Snapshot) throws {
        gpu = try GPU()
        thumbnails = try Thumbnails(gpu)
        average = gpu.texture(16, 9)
        outputs = LiveOutputs(gpu)
        patternQueue = gpu.device.makeCommandQueue()
        snapshot = s
        renderer = try FrameRenderer(gpu: gpu, width: s.project.height * 16 / 9, height: s.project.height)
    }

    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }

    var beat: Double { locked { beatClock } }
    var fps: Int { locked { measured } }
    func update(_ s: Snapshot) { locked { snapshot = s } }
    func resetBeat() { locked { beatClock = 0 } }
    func add(_ s: Stroke) { locked { if strokes.count < 32 { strokes.append(s) } } }
    func attach(_ s: Surface) { locked { surfaces.append(s) } }
    func detach(_ s: Surface) { locked { surfaces.removeAll { $0 === s } } }

    func start() {
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: work)
        t.schedule(deadline: .now(), repeating: 1.0 / 60, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in autoreleasepool { self?.tick() } }
        t.resume()
        timer = t
        light.start()
    }

    private func tick() {
        guard inFlight.wait(timeout: .now()) == .success else { return }
        let now = CACurrentMediaTime()
        let elapsed = now - last          // der Takt braucht die echte Zeit, Effekte nur kleine Schritte
        let dt = min(0.1, elapsed)
        last = now
        let (s, input, shown, beat) = locked { () -> (Snapshot, [Stroke], [Surface], Double) in
            // Takt läuft im Kreis, damit die Genauigkeit auch nach Stunden stimmt
            beatClock = (beatClock + elapsed * snapshot.project.bpm / 60).truncatingRemainder(dividingBy: 64)
            frames += 1
            if now - fpsSince >= 1 { measured = Int((Double(frames) / (now - fpsSince)).rounded()); frames = 0; fpsSince = now }
            defer { strokes = [] }
            return (snapshot, strokes, surfaces, beatClock)
        }
        if renderer?.height != s.project.height {
            renderer?.closeAll()
            renderer = try? FrameRenderer(gpu: gpu, width: s.project.height * 16 / 9, height: s.project.height)
        }
        guard let renderer, let cmd = renderer.queue.makeCommandBuffer() else { inFlight.signal(); return }
        renderer.render(cmd, s.project, preview: s.preview, blackout: s.blackout, dt: dt, beat: beat, strokes: input)
        for surface in shown where surface.visible {
            guard let d = surface.layer.nextDrawable() else { continue }
            switch surface.kind {
            case .live: gpu.pass(cmd, d.texture, "f_copy", [renderer.live])
            case .preview: gpu.pass(cmd, d.texture, "f_copy", [renderer.preview])
            case .output: drawOutput(cmd, d.texture, s, renderer)
            }
            cmd.present(d)
        }
        outputs.encode(cmd, renderer.live, now: now)
        if s.project.lighting.groups.contains(where: { $0.mode == .picture }) { sample(cmd, renderer.live) }
        cmd.addCompletedHandler { [inFlight] _ in inFlight.signal() }
        cmd.commit()
    }

    private func drawOutput(_ cmd: MTLCommandBuffer, _ target: MTLTexture, _ s: Snapshot, _ r: FrameRenderer) {
        let m = s.project.mapping
        if s.testPattern {
            if pattern?.mapping != m, let img = TestPattern.make(m), let t = gpu.upload(img, queue: r.queue) { pattern = (m, t) }
            guard let pattern else { return }
            if m.isWarped { gpu.place(cmd, target, pattern.texture, m.patternPlacement(width: Double(target.width), height: Double(target.height))) }
            else { gpu.pass(cmd, target, "f_copy", [pattern.texture]) }
            return
        }
        gpu.place(cmd, target, r.live, m.placement(width: Double(target.width), height: Double(target.height)))
    }

    /// Testbild samt verzogener Ecken, für die Ansicht im Fenster. Nicht auf dem Hauptthread aufrufen.
    func patternImage(_ m: Mapping) -> CGImage? {
        guard let flat = TestPattern.make(m) else { return nil }
        guard m.isWarped, let q = patternQueue, let t = gpu.upload(flat, queue: q), let cmd = q.makeCommandBuffer() else { return flat }
        let out = gpu.texture(m.width, m.height)
        gpu.place(cmd, out, t, m.patternPlacement(width: Double(m.width), height: Double(m.height)))
        cmd.commit()
        return gpu.image(out, queue: q)
    }

    /// Verkleinert das Livebild auf 16×9 Farben für das Licht
    private func sample(_ cmd: MTLCommandBuffer, _ live: MTLTexture) {
        var u = Uniforms()
        u.f = SIMD4(1 / 16, 1 / 9, 0, 0)
        gpu.pass(cmd, average, "f_average", [live], u)
        guard let buf = gpu.device.makeBuffer(length: 16 * 9 * 4, options: .storageModeShared), let blit = cmd.makeBlitCommandEncoder() else { return }
        blit.copy(from: average, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: 16, height: 9, depth: 1),
                  to: buf, destinationOffset: 0, destinationBytesPerRow: 64, destinationBytesPerImage: 576)
        blit.endEncoding()
        cmd.addCompletedHandler { [weak self] _ in
            let colors = Light.columns(Array(UnsafeRawBufferPointer(start: buf.contents(), count: 576)))
            self?.locked { self?.picture = colors }
        }
    }
}
