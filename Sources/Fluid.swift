import Metal

/// Mausbewegung im Bild: Ort und Weg in uv (0…1)
struct Stroke {
    var at: SIMD2<Float>
    var delta: SIMD2<Float>
    var live: Bool
}

/// 2D-Flüssigkeit auf der GPU (Advektion, Wirbel, Druckausgleich)
final class Fluid {
    private struct Pair { var read: MTLTexture; var write: MTLTexture; mutating func swap() { Swift.swap(&read, &write) } }
    private static let w = 320, h = 180
    private let gpu: GPU
    private var vel: Pair, pressure: Pair, dye: Pair
    private let curl: MTLTexture, div: MTLTexture
    private var fresh = true
    private var strokeHue: Float = 0

    /// `height`: Bildhöhe, für die der Rauch fein genug sein soll
    init(_ gpu: GPU, height: Int) {
        self.gpu = gpu
        func pair(_ w: Int, _ h: Int, _ f: MTLPixelFormat) -> Pair { Pair(read: gpu.texture(w, h, f), write: gpu.texture(w, h, f)) }
        vel = pair(Self.w, Self.h, .rg16Float)
        pressure = pair(Self.w, Self.h, .r16Float)
        let k = height > 1080 ? 2 : 1
        dye = pair(960 * k, 540 * k, .rgba16Float)
        curl = gpu.texture(Self.w, Self.h, .r16Float)
        div = gpu.texture(Self.w, Self.h, .r16Float)
    }

    func step(_ cmd: MTLCommandBuffer, dt: Float, time t: Float, params p: Params, strokes: [Stroke]) {
        if fresh {
            for x in [vel.read, pressure.read, dye.read] { gpu.pass(cmd, x, "f_zero") }
            fresh = false
        }
        let colors = p.palette.colors
        let amount = Float(p.amount), size = Float(p.scale)
        if p.auto && dt > 0 {
            for i in 0..<3 {
                let k = Float(i), s = t * 0.55 + k * 2.1
                let at = SIMD2<Float>(0.5 + 0.34 * sin(s * 1.1 + k), 0.55 + 0.3 * cos(s * 0.83 + k * 1.7))
                let dir = SIMD2<Float>(cos(s * 2.3 + k * 4), sin(s * 1.9 + k) - 0.35)
                let puff = 0.45 + 0.55 * sin(t * 1.7 + k * 2.4)
                let c = i == 2 ? colors[0] * 0.5 + colors[1] * 0.5 : colors[i]
                splat(cmd, at, velocity: dir * (900 + 2600 * amount) * dt, color: c * max(0, puff) * dt * 7, radius: 0.0022 * size)
            }
        }
        for s in strokes {
            strokeHue += 0.09
            let m = 0.5 + 0.5 * sin(strokeHue)
            let force = s.delta * SIMD2(Float(Self.w), Float(Self.h)) * 9
            splat(cmd, s.at, velocity: force, color: (colors[0] * (1 - m) + colors[1] * m) * 0.45, radius: 0.0016 * size)
        }
        guard dt > 0 else { return }

        var u = Uniforms()
        u.f = SIMD4(1 / Float(Self.w), 1 / Float(Self.h), dt, 0)
        gpu.pass(cmd, curl, "f_curl", [vel.read], u)
        u.f.w = 6 + 40 * amount
        gpu.pass(cmd, vel.write, "f_vorticity", [vel.read, curl], u); vel.swap()
        gpu.pass(cmd, div, "f_divergence", [vel.read], u)
        for _ in 0..<18 { gpu.pass(cmd, pressure.write, "f_pressure", [pressure.read, div], u); pressure.swap() }
        gpu.pass(cmd, vel.write, "f_gradient", [vel.read, pressure.read], u); vel.swap()
        u.f.w = 0.25
        gpu.pass(cmd, vel.write, "f_advect", [vel.read, vel.read], u); vel.swap()
        u.f.w = 0.5
        gpu.pass(cmd, dye.write, "f_advect", [vel.read, dye.read], u); dye.swap()
    }

    func draw(_ cmd: MTLCommandBuffer, to target: MTLTexture, background: Float) {
        var u = Uniforms()
        u.a.w = background
        u.f = SIMD4(1 / 960, 1 / 540, 0, 0)
        gpu.pass(cmd, target, "f_smoke", [dye.read], u)
    }

    private func splat(_ cmd: MTLCommandBuffer, _ at: SIMD2<Float>, velocity: SIMD2<Float>, color: SIMD3<Float>, radius: Float) {
        var u = Uniforms()
        u.a.x = 16 / 9
        u.f = SIMD4(at.x, at.y, radius, 0)
        u.c1 = SIMD4(velocity.x, velocity.y, 0, 0)
        gpu.pass(cmd, vel.write, "f_splat", [vel.read], u); vel.swap()
        u.c1 = SIMD4(color, 0)
        gpu.pass(cmd, dye.write, "f_splat", [dye.read], u); dye.swap()
    }
}
