import AppKit
import CoreText
import Metal
import simd

/// Gleiches Layout wie struct U in 3-Passes.metal
struct Uniforms {
    var a = SIMD4<Float>(repeating: 0)
    var b = SIMD4<Float>(repeating: 0)
    var c1 = SIMD4<Float>(repeating: 0)
    var c2 = SIMD4<Float>(repeating: 0)
    var c3 = SIMD4<Float>(repeating: 0)
    var f = SIMD4<Float>(repeating: 0)

    mutating func setPalette(_ p: Palette) {
        let c = p.colors
        c1 = SIMD4(c[0], 1); c2 = SIMD4(c[1], 1); c3 = SIMD4(c[2], 1)
    }
}

struct GPUError: LocalizedError { let errorDescription: String? }

/// Metal-Gerät samt Shadern. Pipelines werden beim ersten Gebrauch gebaut; Zugriff ist durch eine Sperre geschützt.
final class GPU {
    let device: MTLDevice
    private let library: MTLLibrary
    private var pipelines: [String: MTLRenderPipelineState] = [:]
    private let lock = NSLock()

    init() throws {
        guard let d = MTLCreateSystemDefaultDevice() else { throw GPUError(errorDescription: "Dieser Mac unterstützt Metal nicht.") }
        device = d
        let source = try ["1-Prelude", "2-Effects", "2-Loops", "3-Passes"].map { name -> String in
            guard let url = Bundle.main.url(forResource: name, withExtension: "metal") else {
                throw GPUError(errorDescription: "\(name).metal fehlt in der App. Bitte Flimmer neu bauen.")
            }
            return try String(contentsOf: url, encoding: .utf8)
        }.joined(separator: "\n")
        library = try d.makeLibrary(source: source, options: nil)
    }

    func pipeline(_ fragment: String, _ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
        lock.lock(); defer { lock.unlock() }
        let key = "\(fragment)/\(format.rawValue)"
        if let p = pipelines[key] { return p }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "v_full")
        guard let f = library.makeFunction(name: fragment) else { throw GPUError(errorDescription: "Shader \(fragment) fehlt") }
        d.fragmentFunction = f
        d.colorAttachments[0].pixelFormat = format
        if fragment == "f_quad" {           // weiche Kanten, vormultipliziert
            let c = d.colorAttachments[0]!
            c.isBlendingEnabled = true
            c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        let p = try device.makeRenderPipelineState(descriptor: d)
        pipelines[key] = p
        return p
    }

    func texture(_ w: Int, _ h: Int, _ format: MTLPixelFormat = .bgra8Unorm, mipmapped: Bool = false) -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, w), height: max(1, h), mipmapped: mipmapped)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .private
        guard let t = device.makeTexture(descriptor: d) else { fatalError("Zu wenig Grafikspeicher (\(w)×\(h))") }
        return t
    }

    /// Ein bildfüllender Durchgang
    func pass(_ cmd: MTLCommandBuffer, _ target: MTLTexture, _ fragment: String, _ textures: [MTLTexture] = [], _ u: Uniforms = Uniforms()) {
        do {
            let state = try pipeline(fragment, target.pixelFormat)
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = target
            d.colorAttachments[0].loadAction = .dontCare
            d.colorAttachments[0].storeAction = .store
            guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
            var u = u
            e.setRenderPipelineState(state)
            e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
            for (i, t) in textures.enumerated() { e.setFragmentTexture(t, index: i) }
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.endEncoding()
        } catch { NSLog("Flimmer: \(fragment): \(error)") }
    }

    /// Zeichnet Ausschnitte in Pixel-Rechtecke des Ziels, der Rest bleibt schwarz
    func place(_ cmd: MTLCommandBuffer, _ target: MTLTexture, _ tex: MTLTexture, _ slices: [Placement]) {
        let d = MTLRenderPassDescriptor()
        d.colorAttachments[0].texture = target
        d.colorAttachments[0].loadAction = .clear
        d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        d.colorAttachments[0].storeAction = .store
        guard let flat = try? pipeline("f_slice", target.pixelFormat), let quad = try? pipeline("f_quad", target.pixelFormat), let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
        e.setFragmentTexture(tex, index: 0)
        for s in slices {
            var u = Uniforms()
            u.f = SIMD4(Float(s.source.x), Float(s.source.y), Float(s.source.w), Float(s.source.h))
            u.b.x = Float(s.turn)
            if let q = s.quad, let m = Quad.toUnit(q) {
                let r = m.transpose
                func row(_ v: SIMD3<Double>) -> SIMD4<Float> { SIMD4<Float>(Float(v.x), Float(v.y), Float(v.z), 0) }
                u.c1 = row(r.columns.0); u.c2 = row(r.columns.1); u.c3 = row(r.columns.2)
                e.setRenderPipelineState(quad)
                e.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(target.width), height: Double(target.height), znear: 0, zfar: 1))
                e.setScissorRect(Quad.bounds(q, target.width, target.height))
            } else {
                e.setRenderPipelineState(flat)
                e.setViewport(MTLViewport(originX: s.target.x, originY: s.target.y, width: s.target.w, height: s.target.h, znear: 0, zfar: 1))
                e.setScissorRect(MTLScissorRect(x: 0, y: 0, width: target.width, height: target.height))
            }
            e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        e.endEncoding()
    }

    /// Lädt Pixel (BGRA, vormultipliziert) in eine Textur mit Mipmaps
    func upload(_ image: CGImage, queue: MTLCommandQueue) -> MTLTexture? {
        let k = min(1, 4096 / Double(max(image.width, image.height)))
        let w = max(1, Int(Double(image.width) * k)), h = max(1, Int(Double(image.height) * k))
        guard let ctx = Self.bitmap(w, h) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: true)
        d.usage = [.shaderRead]
        guard let data = ctx.data, let t = device.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: ctx.bytesPerRow)
        if t.mipmapLevelCount > 1, let cmd = queue.makeCommandBuffer(), let blit = cmd.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: t)
            blit.endEncoding()
            cmd.commit()
        }
        return t
    }

    static func bitmap(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    /// Liest eine Textur zurück (Miniaturen, Selbsttest). Blockiert bis die GPU fertig ist.
    func read(_ t: MTLTexture, queue: MTLCommandQueue) -> [UInt8] {
        let row = t.width * 4
        guard let buf = device.makeBuffer(length: row * t.height, options: .storageModeShared),
              let cmd = queue.makeCommandBuffer(), let blit = cmd.makeBlitCommandEncoder() else { return [] }
        blit.copy(from: t, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: t.width, height: t.height, depth: 1),
                  to: buf, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * t.height)
        blit.endEncoding()
        cmd.commit()
        cmd.waitUntilCompleted()
        return Array(UnsafeRawBufferPointer(start: buf.contents(), count: row * t.height))
    }

    func image(_ t: MTLTexture, queue: MTLCommandQueue) -> CGImage? {
        let px = read(t, queue: queue)
        guard !px.isEmpty, let ctx = Self.bitmap(t.width, t.height), let dst = ctx.data else { return nil }
        px.withUnsafeBytes { dst.copyMemory(from: $0.baseAddress!, byteCount: px.count) }
        return ctx.makeImage()
    }
}

/// Text als weiße Schrift auf Schwarz, dazu eine weichgezeichnete Fassung für das Leuchten
enum TextMask {
    static func make(_ text: String, width: Int, height: Int) -> (sharp: CGImage, glow: CGImage)? {
        let soft = height > 1080 ? 8 : 4         // das Leuchten ist unscharf und braucht keine 4K
        guard let sharp = draw(text, width, height), let small = GPU.bitmap(width / soft, height / soft) else { return nil }
        small.interpolationQuality = .high
        small.draw(sharp, in: CGRect(x: 0, y: 0, width: small.width, height: small.height))
        blur(small, radius: max(2, height * 4 / soft / 120))
        return small.makeImage().map { (sharp, $0) }
    }

    private static func draw(_ text: String, _ w: Int, _ h: Int) -> CGImage? {
        guard let ctx = GPU.bitmap(w, h) else { return nil }
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        func line(_ s: String, _ size: CGFloat) -> CTLine {
            let font = NSFont.systemFont(ofSize: size, weight: .black)
            return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor.white]))
        }
        // Größe so wählen, dass die längste Zeile und alle Zeilen zusammen hineinpassen
        let probe = lines.map { CTLineGetTypographicBounds(line($0, 100), nil, nil, nil) }.max() ?? 0
        var size = min(CGFloat(h) * 0.42, CGFloat(h) * 0.86 / (CGFloat(lines.count) * 1.05))
        if probe > 0 { size = min(size, CGFloat(w) * 0.84 / probe * 100) }
        let step = size * 1.05
        let cap = NSFont.systemFont(ofSize: size, weight: .black).capHeight
        for (i, s) in lines.enumerated() {
            let l = line(s, size)
            let lw = CTLineGetTypographicBounds(l, nil, nil, nil)
            let offset = (CGFloat(lines.count - 1) / 2 - CGFloat(i)) * step
            ctx.textPosition = CGPoint(x: (CGFloat(w) - lw) / 2, y: CGFloat(h) / 2 - cap / 2 + offset)
            CTLineDraw(l, ctx)
        }
        return ctx.makeImage()
    }

    /// Dreimal gleitender Mittelwert, nahezu ein Gauß-Filter
    private static func blur(_ ctx: CGContext, radius r: Int) {
        guard let base = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return }
        let w = ctx.width, h = ctx.height, row = ctx.bytesPerRow
        var v = [Float](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { v[y * w + x] = Float(base[y * row + x * 4]) } }
        func run(_ count: Int, _ start: Int, _ stride: Int, _ line: inout [Float]) {
            var sum: Float = 0
            for i in 0..<count { line[i] = v[start + i * stride] }
            for i in -r...r { sum += line[min(count - 1, max(0, i))] }
            for i in 0..<count {
                v[start + i * stride] = sum / Float(2 * r + 1)
                sum += line[min(count - 1, i + r + 1)] - line[max(0, i - r)]
            }
        }
        var line = [Float](repeating: 0, count: max(w, h))
        for _ in 0..<3 {
            for y in 0..<h { run(w, y * w, 1, &line) }
            for x in 0..<w { run(h, x, w, &line) }
        }
        for y in 0..<h { for x in 0..<w {
            let b = UInt8(min(255, max(0, v[y * w + x] * 1.6)))
            for c in 0..<3 { base[y * row + x * 4 + c] = b }
        } }
    }
}
