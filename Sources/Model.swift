import Foundation

enum Generator: String, Codable, CaseIterable, Identifiable {
    case smoke, fire, water, bubbles, matrix, tunnel, text
    // Effektpaket: je eine Formel in 2-Loops.metal mit gleichem Namen
    case triTunnel, hexTunnel, starTunnel, squareTunnel, wormhole, spiral, corridor
    case triangles, honeycomb, cubes, moire, truchet, checker, spirograph, wireframe
    case kaleidoscope, mandala, plasma, liquid, fractal, flower, hypno, lava
    case lasers, spotlights, disco, bokeh, bars, rays
    case stars, galaxy, confetti, fireworks, network, hearts
    case lightning, aurora, snow
    case synthwave, equalizer, scope, glitch, pixels
    var id: String { rawValue }
    var title: String {
        switch self {
        case .smoke: return "Rauch"
        case .fire: return "Feuer"
        case .water: return "Wasser"
        case .bubbles: return "Blasen"
        case .matrix: return "Matrix-Regen"
        case .tunnel: return "Tunnel"
        case .text: return "Text"
        case .triTunnel: return "Dreieck-Tunnel"
        case .hexTunnel: return "Sechseck-Tunnel"
        case .starTunnel: return "Stern-Tunnel"
        case .squareTunnel: return "Würfel-Tunnel"
        case .wormhole: return "Wurmloch"
        case .spiral: return "Spirale"
        case .corridor: return "Neon-Korridor"
        case .triangles: return "Dreiecke"
        case .honeycomb: return "Waben"
        case .cubes: return "Würfelmuster"
        case .moire: return "Moiré"
        case .truchet: return "Schleifen"
        case .checker: return "Schachbrett"
        case .spirograph: return "Spirograph"
        case .wireframe: return "Drahtgitter"
        case .kaleidoscope: return "Kaleidoskop"
        case .mandala: return "Mandala"
        case .plasma: return "Plasma"
        case .liquid: return "Flüssige Farbe"
        case .fractal: return "Fraktal"
        case .flower: return "Blüte"
        case .hypno: return "Hypnose"
        case .lava: return "Lavalampe"
        case .lasers: return "Laser"
        case .spotlights: return "Scheinwerfer"
        case .disco: return "Discokugel"
        case .bokeh: return "Bokeh"
        case .bars: return "Lichtröhren"
        case .rays: return "Strahlen"
        case .stars: return "Sternenflug"
        case .galaxy: return "Galaxie"
        case .confetti: return "Konfetti"
        case .fireworks: return "Feuerwerk"
        case .network: return "Netzwerk"
        case .hearts: return "Herzen"
        case .lightning: return "Blitze"
        case .aurora: return "Polarlicht"
        case .snow: return "Schnee"
        case .synthwave: return "Synthwave"
        case .equalizer: return "Equalizer"
        case .scope: return "Oszilloskop"
        case .glitch: return "Bildstörung"
        case .pixels: return "Pixel"
        }
    }
    var group: Group {
        switch self {
        case .tunnel, .triTunnel, .hexTunnel, .starTunnel, .squareTunnel, .wormhole, .spiral, .corridor: return .tunnel
        case .triangles, .honeycomb, .cubes, .moire, .truchet, .checker, .spirograph, .wireframe: return .shapes
        case .kaleidoscope, .mandala, .plasma, .liquid, .fractal, .flower, .hypno, .lava: return .trippy
        case .lasers, .spotlights, .disco, .bokeh, .bars, .rays: return .light
        case .stars, .galaxy, .confetti, .fireworks, .network, .hearts: return .space
        case .smoke, .fire, .water, .bubbles, .lightning, .aurora, .snow: return .nature
        case .matrix, .synthwave, .equalizer, .scope, .glitch, .pixels: return .retro
        case .text: return .text
        }
    }
    enum Group: String, CaseIterable, Identifiable {
        case nature, tunnel, shapes, trippy, light, space, retro, text
        var id: String { rawValue }
        var title: String {
            switch self {
            case .nature: return "Natur"
            case .tunnel: return "Tunnel"
            case .shapes: return "Geometrie"
            case .trippy: return "Psychedelisch"
            case .light: return "Licht"
            case .space: return "Weltraum und Teilchen"
            case .retro: return "Retro und Technik"
            case .text: return "Text und Logo"
            }
        }
        var members: [Generator] { Generator.allCases.filter { $0.group == self } }
    }
    var icon: String {
        switch self {
        case .smoke: return "smoke.fill"
        case .fire: return "flame.fill"
        case .water: return "drop.fill"
        case .bubbles: return "bubbles.and.sparkles.fill"
        case .matrix: return "chevron.left.forwardslash.chevron.right"
        case .tunnel: return "circle.circle"
        case .text: return "textformat"
        default:
            switch group {
            case .nature: return "leaf.fill"
            case .tunnel: return "circle.circle"
            case .shapes: return "hexagon.fill"
            case .trippy: return "camera.filters"
            case .light: return "rays"
            case .space: return "sparkles"
            case .retro: return "waveform"
            case .text: return "textformat"
            }
        }
    }
    var defaultPalette: Palette {
        switch self {
        case .fire, .lava: return .fire
        case .water: return .ocean
        case .matrix, .aurora: return .green
        case .hearts, .synthwave, .liquid: return .magenta
        case .snow: return .white
        case .bokeh, .galaxy: return .gold
        default: return .neon
        }
    }
    /// Wofür der Regler „Stärke“ bei diesem Effekt steht
    var amountTitle: String {
        switch self {
        case .bubbles, .bokeh, .stars, .confetti, .snow, .hearts: return "Menge"
        case .matrix, .moire: return "Dichte"
        case .smoke, .triTunnel, .hexTunnel, .spiral, .liquid: return "Wirbel"
        default: return "Stärke"
        }
    }
}

enum Palette: Int, Codable, CaseIterable, Identifiable {
    case neon, fire, ocean, green, magenta, gold, white
    var id: Int { rawValue }
    var title: String { ["Neon", "Feuer", "Ozean", "Grün", "Magenta", "Gold", "Weiß"][rawValue] }
    /// dunkel, Hauptfarbe, Spitzlicht
    var colors: [SIMD3<Float>] {
        switch self {
        case .neon: return [[0, 0.55, 0.85], [0.75, 0.2, 1], [0.95, 0.95, 1]]
        case .fire: return [[0.55, 0.04, 0], [1, 0.42, 0.03], [1, 0.93, 0.6]]
        case .ocean: return [[0, 0.12, 0.35], [0.05, 0.55, 0.8], [0.8, 1, 1]]
        case .green: return [[0, 0.25, 0.08], [0.1, 0.85, 0.35], [0.85, 1, 0.9]]
        case .magenta: return [[0.35, 0, 0.45], [1, 0.12, 0.55], [1, 0.8, 0.9]]
        case .gold: return [[0.35, 0.16, 0.02], [0.95, 0.65, 0.15], [1, 0.95, 0.75]]
        case .white: return [[0.2, 0.22, 0.26], [0.7, 0.74, 0.8], [1, 1, 1]]
        }
    }
}

enum TextStyle: Int, Codable, CaseIterable, Identifiable {
    case led, neon, title, wave, glitch
    var id: Int { rawValue }
    var title: String { ["LED", "Neon", "Titel", "Welle", "Glitch"][rawValue] }
}

enum MediaAnimation: Int, Codable, CaseIterable, Identifiable {
    case none, pulse, float, rotate, spin, bounce, glitch
    var id: Int { rawValue }
    var title: String { ["Fest", "Puls", "Schweben", "Drehen 2D", "Drehen 3D", "Abprallen", "Glitch"][rawValue] }
}

/// Reihenfolge wie fxBlend in 2-Effects.metal
enum BlendMode: Int, Codable, CaseIterable, Identifiable {
    case normal, add, multiply, screen, overlay, darken, lighten, difference, exclusion, softLight, subtract
    var id: Int { rawValue }
    var title: String {
        ["Normal", "Addieren", "Multiplizieren", "Negativ multiplizieren", "Überlagern", "Abdunkeln",
         "Aufhellen", "Differenz", "Ausschluss", "Weiches Licht", "Subtrahieren"][rawValue]
    }
}

enum Bus: Int, Codable, CaseIterable, Identifiable {
    case both, a, b
    var id: Int { rawValue }
    var title: String { ["A+B", "A", "B"][rawValue] }
    /// x: 0 = ganz A, 1 = ganz B. In der Mitte sind beide Seiten voll sichtbar.
    func gain(_ x: Double) -> Double {
        switch self {
        case .both: return 1
        case .a: return min(1, 2 * (1 - x))
        case .b: return min(1, 2 * x)
        }
    }
}

enum Source: Codable, Equatable {
    case generator(Generator)
    case image(String)
    case video(String)
    case syphon(app: String, name: String)
    case ndi(String)

    var path: String? {
        switch self {
        case .generator, .syphon, .ndi: return nil
        case .image(let p), .video(let p): return p
        }
    }
    var isMissing: Bool { path.map { !FileManager.default.fileExists(atPath: $0) } ?? false }
    var isVideo: Bool { if case .video = self { return true } else { return false } }
    /// Bild aus einem anderen Programm oder aus dem Netz
    var isLiveInput: Bool { switch self { case .syphon, .ndi: return true; default: return false } }
    var isImage: Bool { if case .image = self { return true } else { return false } }
    var generator: Generator? { if case .generator(let g) = self { return g } else { return nil } }

    static let videoTypes: Set<String> = ["mov", "mp4", "m4v"]
    static let imageTypes: Set<String> = ["png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp", "webp"]

    init?(file: URL) {
        let ext = file.pathExtension.lowercased()
        if Self.videoTypes.contains(ext) { self = .video(file.path) }
        else if Self.imageTypes.contains(ext) { self = .image(file.path) }
        else { return nil }
    }
}

struct Params: Codable, Equatable, Hashable {
    var speed = 1.0
    var amount = 0.6
    var scale = 1.0
    var background = 0.0
    var palette = Palette.neon
    var text = "FLIMMER"
    var textStyle = TextStyle.neon
    var motion = MediaAnimation.none
    var fill = false
    var volume = 0.0
    var auto = true
    var flip: Bool?         // Live-Eingang steht kopf (manche Programme senden falsch herum)
}

struct Clip: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var source: Source
    var params = Params()

    init(_ g: Generator) {
        name = g.title
        source = .generator(g)
        params.palette = g.defaultPalette
    }
    init?(file: URL) {
        guard let s = Source(file: file) else { return nil }
        source = s
        name = file.deletingPathExtension().lastPathComponent
    }
    init(syphon s: Syphon.Server) { name = s.title; source = .syphon(app: s.app, name: s.name) }
    init(ndi: String) { name = ndi; source = .ndi(ndi) }
    /// Gleicher Inhalt, eigene Identität (eigene Laufzeit, eigene Einstellungen)
    func copy() -> Clip { var c = self; c.id = UUID(); return c }
}

struct Layer: Codable, Equatable {
    static let columns = 8
    var opacity = 1.0
    var blend = BlendMode.normal
    var bus = Bus.both
    var neon = 0.0
    var glitch = 0.0
    var strobe = 0.0
    var strobeRate = 1.0
    var clips = [Clip?](repeating: nil, count: Layer.columns)
    var active: Int?

    var activeClip: Clip? { active.flatMap { clips.indices.contains($0) ? clips[$0] : nil } }
    var hasEffects: Bool { neon > 0 || glitch > 0 || strobe > 0 }
}

struct CellRef: Codable, Hashable {
    var layer: Int
    var column: Int
}

struct Project: Codable, Equatable {
    static let currentVersion = 4
    static let layerCount = 4
    /// Bildhöhen des Livebilds, immer 16:9
    static let sizes = [(720, "720p"), (1080, "1080p"), (1440, "1440p"), (2160, "4K")]
    var version = Project.currentVersion
    var layers = [Layer](repeating: Layer(), count: Project.layerCount)   // Index 0 liegt unten
    var library: [Clip] = []
    var crossfader = 0.5
    var bpm = 120.0
    var height = 1080
    var wall = Wall()
    var mapping = Mapping()
    var lighting = Lighting()

    subscript(_ r: CellRef) -> Clip? {
        get { layers[r.layer].clips[r.column] }
        set { layers[r.layer].clips[r.column] = newValue }
    }
    func gain(_ layer: Int) -> Double { layers[layer].opacity * layers[layer].bus.gain(crossfader) }

    enum LoadError: LocalizedError {
        case newer, damaged
        var errorDescription: String? {
            switch self {
            case .newer: return "Das Projekt stammt aus einer neueren Flimmer-Version. Bitte Flimmer aktualisieren."
            case .damaged: return "Die Datei ist kein lesbares Flimmer-Projekt. Dein aktuelles Projekt bleibt unverändert."
            }
        }
    }
    func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(self)
    }
    static func decode(_ data: Data) throws -> Project {
        struct Head: Decodable { var version: Int }
        guard let head = try? JSONDecoder().decode(Head.self, from: data) else { throw LoadError.damaged }
        guard head.version <= currentVersion else { throw LoadError.newer }
        guard let p = try? JSONDecoder().decode(Project.self, from: data),
              p.layers.count == layerCount, p.layers.allSatisfy({ $0.clips.count == Layer.columns }),
              (20...400).contains(p.bpm), sizes.contains(where: { $0.0 == p.height }),
              p.wall.isValid, p.mapping.isValid, p.lighting.isValid else { throw LoadError.damaged }
        return p
    }

    /// Startprojekt mit fertigen Effekten, damit sofort etwas zu sehen ist
    static func starter() -> Project {
        var p = Project()
        func make(_ g: Generator, _ change: (inout Clip) -> Void = { _ in }) -> Clip { var c = Clip(g); change(&c); return c }
        p.layers[0].clips = [make(.tunnel), make(.water), make(.fire), make(.smoke),
                             make(.tunnel) { $0.name = "Tunnel Feuer"; $0.params.palette = .fire },
                             make(.water) { $0.name = "Wasser Magenta"; $0.params.palette = .magenta }, make(.kaleidoscope), make(.synthwave)]
        p.layers[1].clips = [make(.smoke), make(.bubbles), make(.matrix), make(.fire) { $0.name = "Feuer Neon"; $0.params.palette = .neon }, make(.stars), make(.lasers), make(.confetti), make(.disco)]
        p.layers[1].blend = .screen
        p.layers[2].clips = TextStyle.allCases.map { s in make(.text) { $0.name = "Text " + s.title; $0.params.textStyle = s } } + [nil, nil, nil]
        p.layers[2].blend = .screen
        return p
    }
}

extension Project {
    /// Dateien aus Version 1 kennen Wand, Schnitte und Licht noch nicht
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        layers = try c.decode([Layer].self, forKey: .layers)
        library = try c.decode([Clip].self, forKey: .library)
        crossfader = try c.decode(Double.self, forKey: .crossfader)
        bpm = try c.decode(Double.self, forKey: .bpm)
        height = try c.decode(Int.self, forKey: .height)
        wall = try c.decodeIfPresent(Wall.self, forKey: .wall) ?? Wall()
        mapping = try c.decodeIfPresent(Mapping.self, forKey: .mapping) ?? Mapping()
        lighting = try c.decodeIfPresent(Lighting.self, forKey: .lighting) ?? Lighting()
    }
}

/// Ermittelt das Tempo aus Tastendrücken. Nach 2 s Pause beginnt eine neue Messung.
struct TapTempo {
    private var taps: [TimeInterval] = []
    mutating func tap(at t: TimeInterval) -> Double? {
        if let last = taps.last, t - last > 2 || t <= last { taps = [] }
        taps.append(t)
        if taps.count > 8 { taps.removeFirst() }
        guard taps.count >= 3 else { return nil }
        let bpm = 60 * Double(taps.count - 1) / (taps.last! - taps.first!)
        return min(400, max(20, (bpm * 10).rounded() / 10))
    }
}
