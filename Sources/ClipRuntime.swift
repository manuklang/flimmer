import AVFoundation
import CoreVideo
import ImageIO
import Metal

/// Endlos laufendes Video, dessen Bilder direkt als Metal-Texturen ankommen
final class VideoPlayer {
    private let player = AVPlayer()
    private let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferMetalCompatibilityKey as String: true,
    ])
    private var cache: CVMetalTextureCache?
    private var held: [CVMetalTexture] = []      // müssen leben, bis die GPU fertig ist
    private(set) var texture: MTLTexture?
    private var rate: Float = -1, volume: Float = -1
    private var loop: NSObjectProtocol?
    private var closed = false

    init(path: String, device: MTLDevice) {
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        player.actionAtItemEnd = .none
        player.volume = 0
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        Task { [weak self] in
            // Gedrehte Handyvideos aufrichten
            let track = try? await asset.loadTracks(withMediaType: .video).first
            let transform = (try? await track?.load(.preferredTransform)) ?? .identity
            let upright = transform.isIdentity ? nil : try? await AVMutableVideoComposition.videoComposition(withPropertiesOf: asset)
            await MainActor.run { self?.start(asset, upright) }
        }
    }

    private func start(_ asset: AVAsset, _ composition: AVVideoComposition?) {
        guard !closed else { return }
        let item = AVPlayerItem(asset: asset)
        item.videoComposition = composition
        item.audioTimePitchAlgorithm = .varispeed
        item.add(output)
        loop = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.replaceCurrentItem(with: item)
        player.rate = max(0, rate)
    }

    func update(rate r: Float, volume v: Float) {
        guard r != rate || v != volume else { return }
        rate = r; volume = v
        DispatchQueue.main.async { [player] in
            if player.currentItem != nil { player.rate = r }
            player.volume = v
        }
    }

    func refresh() {
        let t = output.itemTime(forHostTime: CACurrentMediaTime())
        guard let cache, output.hasNewPixelBuffer(forItemTime: t),
              let px = output.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil) else { return }
        var cv: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, px, nil, .bgra8Unorm, CVPixelBufferGetWidth(px), CVPixelBufferGetHeight(px), 0, &cv)
        guard let cv, let tex = CVMetalTextureGetTexture(cv) else { return }
        held.append(cv)
        if held.count > 4 { held.removeFirst() }
        texture = tex
    }

    func close() {
        DispatchQueue.main.async { [self] in
            closed = true
            if let loop { NotificationCenter.default.removeObserver(loop) }
            player.replaceCurrentItem(with: nil)
        }
    }
}

/// Laufender Zustand eines sichtbaren Clips. Wird nur vom Render-Thread benutzt.
final class ClipRuntime {
    let source: Source
    let output: MTLTexture
    private(set) var ready = false
    private let gpu: GPU
    private let queue: MTLCommandQueue
    private var time: Double = 0
    private var frame = -1
    private var video: VideoPlayer?
    private var input: LiveInput?
    private var upright: MTLTexture?
    private var picture: MTLTexture?
    private var fluid: Fluid?
    private var mask: (text: String, sharp: MTLTexture, glow: MTLTexture)?

    init(_ clip: Clip, gpu: GPU, queue: MTLCommandQueue, width: Int, height: Int, startTime: Double = 0) {
        source = clip.source
        time = startTime
        self.gpu = gpu
        self.queue = queue
        output = gpu.texture(width, height)
        switch clip.source {
        case .video(let path): video = VideoPlayer(path: path, device: gpu.device)
        case .image(let path): picture = Self.loadImage(path).flatMap { gpu.upload($0, queue: queue) }
        case .syphon(let app, let name): input = Syphon.Receiver(.init(app: app, name: name), device: gpu.device)
        case .ndi(let name): input = NDI.Receiver(name: name, device: gpu.device)
        case .generator(.smoke): fluid = Fluid(gpu, height: height)
        case .generator: break
        }
    }

    func close() { video?.close(); input?.close() }

    static func loadImage(_ path: String) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        // Als „Thumbnail“ laden, damit die Drehung aus Kamerafotos berücksichtigt wird
        return CGImageSourceCreateThumbnailAtIndex(src, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4096,
        ] as CFDictionary)
    }

    /// Zeichnet den Clip höchstens einmal je Bild in `output` (vormultipliziertes Alpha)
    func render(_ cmd: MTLCommandBuffer, _ p: Params, dt: Double, beat: Double, frame f: Int, strokes: [Stroke]) {
        guard f != frame else { return }
        frame = f
        time += dt * p.speed
        var u = Uniforms()
        u.a = SIMD4(Float(output.width) / Float(output.height), Float(time), Float(beat), Float(p.background))
        u.b = SIMD4(Float(p.amount), Float(p.scale), 0, p.fill ? 1 : 0)
        u.setPalette(p.palette)
        switch source {
        case .generator(let g):
            switch g {
            case .smoke:
                fluid?.step(cmd, dt: Float(min(dt * p.speed, 1 / 20)), time: Float(time), params: p, strokes: strokes)
                fluid?.draw(cmd, to: output, background: Float(p.background))
            case .text:
                if mask?.text != p.text, let m = TextMask.make(p.text, width: output.width, height: output.height),
                   let a = gpu.upload(m.sharp, queue: queue), let b = gpu.upload(m.glow, queue: queue) { mask = (p.text, a, b) }
                guard let mask else { return }
                u.b.z = Float(p.textStyle.rawValue)
                gpu.pass(cmd, output, "f_text", [mask.sharp, mask.glow], u)
            case .fire: gpu.pass(cmd, output, "f_fire", [], u)
            case .water: gpu.pass(cmd, output, "f_water", [], u)
            case .bubbles: gpu.pass(cmd, output, "f_bubbles", [], u)
            case .matrix: gpu.pass(cmd, output, "f_matrix", [], u)
            case .tunnel: gpu.pass(cmd, output, "f_tunnel", [], u)
            }
        case .image, .video, .syphon, .ndi:
            if let video {
                video.update(rate: Float(p.speed), volume: Float(p.volume))
                video.refresh()
                picture = video.texture
            }
            if let input {
                input.refresh()
                guard let t = input.texture else { return }
                // Eigene, aufrechte Kopie: Der Sender überschreibt seine Fläche jederzeit
                if upright?.width != t.width || upright?.height != t.height { upright = gpu.texture(t.width, t.height) }
                var flip = Uniforms()
                flip.f.x = input.upsideDown != (p.flip ?? false) ? 1 : 0
                gpu.pass(cmd, upright!, "f_flip", [t], flip)
                picture = upright
            }
            guard let picture else { return }
            u.b.z = Float(p.motion.rawValue)
            u.f.x = Float(picture.width) / Float(picture.height)
            gpu.pass(cmd, output, "f_media", [picture], u)
        }
        ready = true
    }
}
