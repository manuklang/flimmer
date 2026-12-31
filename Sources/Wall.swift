import CoreGraphics
import CoreText
import Foundation
import Metal
import simd

struct Pitch: Identifiable, Hashable {
    let name: String
    let mm: Double          // tatsächlicher Pixelabstand
    var id: Double { mm }
    static let all: [Pitch] = [
        .init(name: "P1.25", mm: 1.25), .init(name: "P1.5", mm: 1.5625), .init(name: "P1.9", mm: 1.953), .init(name: "P2", mm: 2),
        .init(name: "P2.5", mm: 2.5), .init(name: "P2.6", mm: 2.604), .init(name: "P2.9", mm: 2.976), .init(name: "P3.9", mm: 3.906),
        .init(name: "P4.8", mm: 4.807), .init(name: "P5", mm: 5), .init(name: "P6", mm: 6), .init(name: "P8", mm: 8), .init(name: "P10", mm: 10),
    ]
}

struct GridPoint: Hashable { var col: Int; var row: Int }

struct Wall: Codable, Equatable {
    enum Path: Int, Codable, CaseIterable, Identifiable {
        case rows, columns
        var id: Int { rawValue }
        var title: String { ["Reihen", "Spalten"][rawValue] }
    }
    enum Corner: Int, Codable, CaseIterable, Identifiable {
        case topLeft, topRight, bottomLeft, bottomRight
        var id: Int { rawValue }
        var title: String { ["Oben links", "Oben rechts", "Unten links", "Unten rechts"][rawValue] }
        var right: Bool { self == .topRight || self == .bottomRight }
        var bottom: Bool { self == .bottomLeft || self == .bottomRight }
    }
    var pitch = 2.604
    var cabinetWidth = 500.0, cabinetHeight = 500.0     // mm
    var pixelWidth = 192, pixelHeight = 192             // je Modul
    var columns = 6, rows = 4
    var watts = 150.0, kilos = 8.0                      // je Modul, Höchstwerte laut Datenblatt
    var portPixels = 650_000
    var amps = 16.0
    var path = Path.rows
    var corner = Corner.bottomLeft

    var width: Int { columns * pixelWidth }
    var height: Int { rows * pixelHeight }
    var count: Int { columns * rows }
    var meters: (Double, Double) { (Double(columns) * cabinetWidth / 1000, Double(rows) * cabinetHeight / 1000) }

    /// Pixel je Modul aus Maß und Pitch neu berechnen
    mutating func derivePixels() {
        pixelWidth = max(1, Int((cabinetWidth / pitch).rounded()))
        pixelHeight = max(1, Int((cabinetHeight / pitch).rounded()))
    }

    var modulesPerPort: Int { portPixels / (pixelWidth * pixelHeight) }
    var modulesPerCircuit: Int { watts > 0 ? Int(amps * 230 * 0.8 / watts) : count }
    var dataChains: [[GridPoint]] { chains(limit: modulesPerPort) }
    var powerChains: [[GridPoint]] { chains(limit: modulesPerCircuit) }

    /// Schlangenlinie, aufgeteilt in Ketten mit höchstens `limit` Modulen. Jede Kette deckt genau ein Rechteck ab.
    /// Leer, wenn nicht einmal ein Modul in eine Kette passt.
    func chains(limit: Int) -> [[GridPoint]] {
        guard limit >= 1 else { return [] }
        let byRow = path == .rows
        let lines = byRow ? rows : columns, length = byRow ? columns : rows
        func point(_ line: Int, _ step: Int) -> GridPoint {
            var c = byRow ? step : line, r = byRow ? line : step
            if corner.right { c = columns - 1 - c }
            if corner.bottom { r = rows - 1 - r }
            return GridPoint(col: c, row: r)
        }
        if limit >= length {
            let per = limit / length
            return stride(from: 0, to: lines, by: per).map { first in
                (first..<min(lines, first + per)).flatMap { l in
                    (0..<length).map { point(l, (l - first) % 2 == 0 ? $0 : length - 1 - $0) }
                }
            }
        }
        return (0..<lines).flatMap { l in
            stride(from: 0, to: length, by: limit).map { s in (s..<min(length, s + limit)).map { point(l, $0) } }
        }
    }

    /// Mittiger Ausschnitt des 16:9-Bildes im Seitenverhältnis der Wand (0…1)
    var sourceArea: Area {
        let a = Double(width) / Double(height) / (16 / 9)
        return a >= 1 ? Area(x: 0, y: (1 - 1 / a) / 2, w: 1, h: 1 / a) : Area(x: (1 - a) / 2, y: 0, w: a, h: 1)
    }

    /// Verteilt die Wand pixelgenau auf das Ausgabesignal. nil, wenn sie nicht hineinpasst.
    func slices(outputWidth ow: Int, outputHeight oh: Int) -> [Slice]? {
        let per = (min(columns, ow / pixelWidth), min(rows, oh / pixelHeight))
        guard per.0 > 0, per.1 > 0 else { return nil }
        let area = sourceArea
        var result: [Slice] = [], x = 0, y = 0, shelf = 0
        for r in stride(from: 0, to: rows, by: per.1) {
            for c in stride(from: 0, to: columns, by: per.0) {
                let nc = min(per.0, columns - c), nr = min(per.1, rows - r)
                let w = nc * pixelWidth, h = nr * pixelHeight
                if x + w > ow { x = 0; y += shelf; shelf = 0 }
                guard y + h <= oh else { return nil }
                let src = Area(x: area.x + area.w * Double(c) / Double(columns), y: area.y + area.h * Double(r) / Double(rows),
                               w: area.w * Double(nc) / Double(columns), h: area.h * Double(nr) / Double(rows))
                result.append(Slice(name: "Teil \(result.count + 1)", source: src, target: Area(x: Double(x), y: Double(y), w: Double(w), h: Double(h)),
                                    cells: .init(col: c, row: r, cols: nc, rows: nr)))
                x += w
                shelf = max(shelf, h)
            }
        }
        if result.count == 1 { result[0].name = "LED-Wand" }
        return result
    }

    var isValid: Bool {
        (1...64).contains(columns) && (1...64).contains(rows) && (1...4096).contains(pixelWidth) && (1...4096).contains(pixelHeight)
            && pitch > 0 && cabinetWidth > 0 && cabinetHeight > 0 && watts >= 0 && kilos >= 0 && portPixels > 0 && amps > 0
    }
}

struct Area: Codable, Equatable { var x = 0.0, y = 0.0, w = 1.0, h = 1.0 }
struct Offset: Codable, Equatable { var x = 0.0, y = 0.0 }

/// Wohin ein Ausschnitt gezeichnet wird, in Pixeln des Ziels
struct Placement {
    var source: Area
    var target: Area
    var turn = 0
    var quad: [SIMD2<Double>]?      // oben links, oben rechts, unten rechts, unten links
}

/// Rechnet mit verzogenen Vierecken (Ecken im Uhrzeigersinn ab oben links)
enum Quad {
    /// Nur Vierecke ohne einspringende Ecke lassen sich perspektivisch füllen
    static func isConvex(_ q: [SIMD2<Double>]) -> Bool {
        guard q.count == 4 else { return false }
        for i in 0..<4 {
            let a: SIMD2<Double> = q[(i + 1) % 4] - q[i]
            let b: SIMD2<Double> = q[(i + 2) % 4] - q[(i + 1) % 4]
            if cross(a, b) <= 1 { return false }
        }
        return true
    }
    private static func cross(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double { a.x * b.y - a.y * b.x }

    /// Homographie vom Viereck auf das Einheitsquadrat, so skaliert, dass der Nenner innen positiv ist
    static func toUnit(_ q: [SIMD2<Double>]) -> simd_double3x3? {
        guard isConvex(q) else { return nil }
        let a: SIMD2<Double> = q[1] - q[2]
        let b: SIMD2<Double> = q[3] - q[2]
        let s: SIMD2<Double> = (q[0] - q[1]) - b
        let d = cross(a, b)
        guard abs(d) > 1e-9 else { return nil }
        let g: Double = cross(s, b) / d
        let h: Double = cross(a, s) / d
        let u: SIMD2<Double> = (q[1] - q[0]) + q[1] * g
        let v: SIMD2<Double> = (q[3] - q[0]) + q[3] * h
        let m = simd_double3x3(columns: (SIMD3<Double>(u.x, u.y, g), SIMD3<Double>(v.x, v.y, h), SIMD3<Double>(q[0].x, q[0].y, 1)))
        guard abs(m.determinant) > 1e-9 else { return nil }
        let r: simd_double3x3 = m.inverse
        let middle: SIMD2<Double> = ((q[0] + q[1]) + (q[2] + q[3])) * 0.25
        let z: Double = (r * SIMD3<Double>(middle.x, middle.y, 1)).z
        return z < 0 ? simd_mul(-1.0, r) : r
    }
    static func bounds(_ q: [SIMD2<Double>], _ width: Int, _ height: Int) -> MTLScissorRect {
        func fit(_ v: Double, _ top: Int) -> Int { Int(min(Double(top), max(0, v))) }
        let x0 = fit(q.map(\.x).min()! - 1, width - 1), y0 = fit(q.map(\.y).min()! - 1, height - 1)
        let x1 = fit((q.map(\.x).max()! + 1).rounded(.up), width), y1 = fit((q.map(\.y).max()! + 1).rounded(.up), height)
        return MTLScissorRect(x: x0, y: y0, width: max(1, x1 - x0), height: max(1, y1 - y0))
    }
}

/// Ein Ausschnitt des Livebilds (0…1) an einer Stelle des Ausgabesignals (Pixel)
struct Slice: Codable, Equatable, Identifiable {
    struct Cells: Codable, Equatable { var col: Int; var row: Int; var cols: Int; var rows: Int }
    var id = UUID()
    var name: String
    var source = Area()
    var target: Area
    var turn = 0            // Vierteldrehungen im Uhrzeigersinn
    var cells: Cells?       // Module der Wand, für das Testbild
    var corners: [Offset]?  // Verschiebung der vier Ecken in Pixeln, im Uhrzeigersinn ab oben links

    /// Lage der Ecken im Signal
    var quad: [SIMD2<Double>] {
        let t = target
        let flat = [SIMD2<Double>(t.x, t.y), SIMD2<Double>(t.x + t.w, t.y), SIMD2<Double>(t.x + t.w, t.y + t.h), SIMD2<Double>(t.x, t.y + t.h)]
        guard let corners else { return flat }
        return zip(flat, corners).map { p, o in p + SIMD2<Double>(o.x, o.y) }
    }
    /// Verschiebt eine Ecke. false, wenn das Viereck dadurch umklappen würde.
    mutating func move(corner i: Int, to o: Offset) -> Bool {
        var new = self
        var c = corners ?? [Offset](repeating: Offset(), count: 4)
        c[i] = o
        new.corners = c.allSatisfy { $0 == Offset() } ? nil : c
        guard Quad.isConvex(new.quad) else { return false }
        self = new
        return true
    }
}

struct Mapping: Codable, Equatable {
    var enabled = false
    var width = 1920, height = 1080
    var slices: [Slice] = []
    static let sizes = [(1920, 1080), (1920, 1200), (2560, 1440), (3840, 2160)]
    var isValid: Bool { (16...8192).contains(width) && (16...8192).contains(height) && slices.allSatisfy { (0..<4).contains($0.turn) && $0.target.w > 0 && $0.target.h > 0 && ($0.corners?.count ?? 4) == 4 } }
}

extension Mapping {
    var isWarped: Bool { enabled && slices.contains { $0.corners != nil } }

    /// Ohne Schnitte: ganzes Bild, mittig in 16:9
    func placement(width w: Double, height h: Double) -> [Placement] {
        guard enabled, !slices.isEmpty else {
            let k = min(w / 16, h / 9)
            return [Placement(source: Area(), target: Area(x: (w - 16 * k) / 2, y: (h - 9 * k) / 2, w: 16 * k, h: 9 * k))]
        }
        let k = SIMD2(w / Double(width), h / Double(height))
        return slices.map { s in
            Placement(source: s.source, target: Area(x: s.target.x * k.x, y: s.target.y * k.y, w: s.target.w * k.x, h: s.target.h * k.y),
                      turn: s.turn, quad: s.corners == nil ? nil : s.quad.map { $0 * k })
        }
    }
    /// Das flach gezeichnete Testbild, an dieselben Stellen verzogen wie das Livebild
    func patternPlacement(width w: Double, height h: Double) -> [Placement] {
        zip(placement(width: w, height: h), slices).map { p, s in
            var p = p
            p.turn = 0
            p.source = Area(x: s.target.x / Double(width), y: s.target.y / Double(height), w: s.target.w / Double(width), h: s.target.h / Double(height))
            return p
        }
    }
}

/// Testbild im Pixelraster des Ausgabesignals
enum TestPattern {
    static func make(_ m: Mapping) -> CGImage? {
        guard let c = GPU.bitmap(m.width, m.height) else { return nil }
        c.setShouldAntialias(true)
        let slices = m.enabled && !m.slices.isEmpty ? m.slices
            : [Slice(name: "Ausgabe", target: Area(x: 0, y: 0, w: Double(m.width), h: Double(m.height)))]
        for (i, s) in slices.enumerated() {
            let box = CGRect(x: s.target.x, y: Double(m.height) - s.target.y - s.target.h, width: s.target.w, height: s.target.h)
            c.saveGState()
            c.clip(to: box)
            let n = s.cells ?? .init(col: 0, row: 0, cols: 16, rows: 9)
            let w = box.width / CGFloat(n.cols), h = box.height / CGFloat(n.rows)
            for r in 0..<n.rows { for k in 0..<n.cols {
                let cell = CGRect(x: box.minX + CGFloat(k) * w, y: box.maxY - CGFloat(r + 1) * h, width: w, height: h)
                let hue = CGFloat(i) * 0.17 + 0.55
                c.setFillColor(color(hue: hue, value: (r + n.row + k + n.col) % 2 == 0 ? 0.32 : 0.16))
                c.fill(cell)
                c.setStrokeColor(CGColor(gray: 1, alpha: 1))
                c.setLineWidth(1)
                c.stroke(cell.insetBy(dx: 0.5, dy: 0.5))
            } }
            // Kreis zeigt Verzerrung, Balken zeigen Farben und Graustufen
            let d = min(box.width, box.height) * 0.86
            c.setLineWidth(2)
            c.strokeEllipse(in: CGRect(x: box.midX - d / 2, y: box.midY - d / 2, width: d, height: d))
            let bars: [[CGFloat]] = [[1, 1, 1], [1, 1, 0], [0, 1, 1], [0, 1, 0], [1, 0, 1], [1, 0, 0], [0, 0, 1]]
            let bw = box.width * 0.6 / 7, bh = max(4, box.height * 0.05)
            for (j, b) in bars.enumerated() {
                c.setFillColor(CGColor(srgbRed: b[0], green: b[1], blue: b[2], alpha: 1))
                c.fill(CGRect(x: box.minX + box.width * 0.2 + CGFloat(j) * bw, y: box.minY + box.height * 0.2, width: bw, height: bh))
                c.setFillColor(CGColor(gray: CGFloat(j) / 6, alpha: 1))
                c.fill(CGRect(x: box.minX + box.width * 0.2 + CGFloat(j) * bw, y: box.minY + box.height * 0.2 - bh, width: bw, height: bh))
            }
            let label = "\(s.name)  \(Int(s.target.w)) × \(Int(s.target.h))"
            let size = min(box.height * 0.1, box.width * 0.055)
            c.setFillColor(CGColor(gray: 0, alpha: 0.75))
            c.fill(CGRect(x: box.midX - box.width * 0.3, y: box.maxY - box.height * 0.25, width: box.width * 0.6, height: size * 1.7))
            text(c, label, size: size, at: CGPoint(x: box.midX, y: box.maxY - box.height * 0.25 + size * 0.85))
            // Nummern zuletzt, damit nichts sie verdeckt
            if s.cells != nil {
                let size = min(w, h) * 0.2
                for r in 0..<n.rows { for k in 0..<n.cols {
                    let tag = CGRect(x: box.minX + CGFloat(k) * w + 3, y: box.maxY - CGFloat(r + 1) * h + 3, width: size * 2.8, height: size * 1.4)
                    c.setFillColor(CGColor(gray: 0, alpha: 0.8))
                    c.fill(tag)
                    text(c, "\(n.col + k + 1)·\(n.row + r + 1)", size: size, at: CGPoint(x: tag.midX, y: tag.midY))
                } }
            }
            c.restoreGState()
        }
        return c.makeImage()
    }

    private static func color(hue: CGFloat, value: CGFloat) -> CGColor {
        let c = Light.hsv(Double(hue), 0.7, Double(value))
        return CGColor(srgbRed: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }

    private static func text(_ c: CGContext, _ s: String, size: CGFloat, at p: CGPoint) {
        guard size >= 5 else { return }
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)!
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [
            kCTFontAttributeName as NSAttributedString.Key: font, kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: 1, alpha: 1)]))
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        c.textPosition = CGPoint(x: p.x - w / 2, y: p.y - CTFontGetCapHeight(font) / 2)
        CTLineDraw(line, c)
    }
}
