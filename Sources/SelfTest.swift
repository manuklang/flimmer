import AVFoundation
import AppKit
import Metal
import UniformTypeIdentifiers

/// `Flimmer --selftest <ordner>`: prüft Logik und Bild ohne Fenster und legt übersicht.jpg ab
enum SelfTest {
    private static var failures = 0

    private static func check(_ ok: Bool, _ what: String) {
        print((ok ? "ok      " : "FEHLER  ") + what)
        if !ok { failures += 1 }
    }

    static func write(_ img: CGImage, _ path: String) -> Bool {
        let type: UTType = path.hasSuffix("jpg") ? .jpeg : .png
        guard let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, type.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(d, img, [kCGImageDestinationLossyCompressionQuality: 0.6] as CFDictionary)
        return CGImageDestinationFinalize(d)
    }

    static func run(folder: String) -> Bool {
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        logic()
        wall()
        light()
        MainActor.assumeIsolated { operation() }
        do { try rendering(folder) } catch { check(false, "Metal: \(error)") }
        print(failures == 0 ? "Alles in Ordnung." : "\(failures) Fehler")
        return failures == 0
    }

    // MARK: Logik

    private static func logic() {
        check(Bus.a.gain(0) == 1 && Bus.b.gain(0) == 0, "A/B ganz links zeigt nur A")
        check(Bus.a.gain(0.5) == 1 && Bus.b.gain(0.5) == 1, "A/B in der Mitte zeigt beide")
        check(Bus.a.gain(1) == 0 && Bus.b.gain(1) == 1 && Bus.both.gain(1) == 1, "A/B ganz rechts zeigt nur B")
        check(BlendMode.allCases.count == 11, "11 Mischmodi")

        var t = TapTempo()
        check(t.tap(at: 0) == nil && t.tap(at: 0.5) == nil, "Tap braucht drei Schläge")
        check(t.tap(at: 1) == 120, "Tap ergibt 120 BPM")
        check(t.tap(at: 10) == nil, "Tap nach langer Pause beginnt neu")
        check(t.tap(at: 10.4) == nil && t.tap(at: 10.8) == 150, "Neue Messung ergibt 150 BPM")

        let p = Project.starter()
        check((try? Project.decode(p.encoded())) == p, "Projekt sichern und laden")
        func fails(_ s: String, _ e: Project.LoadError) -> Bool {
            do { _ = try Project.decode(Data(s.utf8)); return false } catch let x as Project.LoadError { return x == e } catch { return false }
        }
        check(fails("Unsinn", .damaged) && fails("{\"version\":1}", .damaged), "Defekte Datei wird abgelehnt")
        // Datei aus Version 1: ohne Wand, Schnitte und Licht
        var old = (try? JSONSerialization.jsonObject(with: p.encoded())) as? [String: Any] ?? [:]
        for k in ["wall", "mapping", "lighting"] { old[k] = nil }
        old["version"] = 1
        check((try? Project.decode(JSONSerialization.data(withJSONObject: old))) == p, "Projekt aus Version 1 lässt sich öffnen")
        check(fails("{\"version\":99}", .newer), "Neuere Datei wird erkannt")
        check(Source(file: URL(fileURLWithPath: "/x/A.MOV")) == .video("/x/A.MOV") && Source(file: URL(fileURLWithPath: "/x/a.txt")) == nil, "Dateitypen")
        check(Source.image("/gibt/es/nicht.png").isMissing, "Fehlende Datei wird erkannt")
    }

    // MARK: LED-Wand

    private static func wall() {
        var w = Wall()
        for (mm, px) in [(1.25, 400), (2.604, 192), (2.976, 168), (3.906, 128), (4.807, 104), (10, 50)] {
            w.pitch = mm; w.derivePixels()
            check(w.pixelWidth == px, "Pitch \(mm): \(w.pixelWidth) Pixel je 500 mm")
        }
        w = Wall()
        check(w.width == 1152 && w.height == 768 && w.meters == (3, 2), "Wand 6×4: 3 × 2 m, 1152 × 768")
        var good = true
        for path in Wall.Path.allCases { for corner in Wall.Corner.allCases { for limit in [1, 4, 6, 9, 13, 17, 100] {
            w.path = path; w.corner = corner
            let c = w.chains(limit: limit)
            let all = c.flatMap { $0 }
            good = good && all.count == 24 && Set(all).count == 24
            for x in c {
                let cols = Set(x.map(\.col)).count, rows = Set(x.map(\.row)).count
                good = good && x.count <= limit && cols * rows == x.count
                good = good && zip(x, x.dropFirst()).allSatisfy { abs($0.col - $1.col) + abs($0.row - $1.row) == 1 }
            }
            good = good && c[0][0] == GridPoint(col: corner.right ? 5 : 0, row: corner.bottom ? 3 : 0)
        } } }
        check(good, "Ketten: jedes Modul einmal, nur Nachbarn, Rechtecke, Grenze eingehalten")
        check(w.chains(limit: 0).isEmpty, "Zu großes Modul ergibt keine Kette")
        check(w.modulesPerPort == 17 && w.modulesPerCircuit == 19, "17 Module je Port, 19 je Sicherung")

        w = Wall()
        let one = w.slices(outputWidth: 1920, outputHeight: 1080)
        check(one?.count == 1 && one?[0].target == Area(x: 0, y: 0, w: 1152, h: 768), "Kleine Wand: ein Schnitt, pixelgenau")
        w.columns = 14; w.rows = 2
        let two = w.slices(outputWidth: 1920, outputHeight: 1080) ?? []
        check(two.count == 2 && two[0].target.w == 1920 && two[1].target == Area(x: 0, y: 384, w: 768, h: 384), "Breite Wand wird an Modulgrenze geteilt")
        check(two.count == 2 && abs(two[0].source.x + two[0].source.w - two[1].source.x) < 1e-9, "Bildausschnitte schließen aneinander an")
        w.rows = 6
        check(w.slices(outputWidth: 1920, outputHeight: 1080) == nil && w.slices(outputWidth: 3840, outputHeight: 2160) != nil, "Zu große Wand wird abgelehnt")
    }

    // MARK: Licht

    private static func light() {
        var l = Lighting()
        l.fixtures = [Fixture(name: "a", channels: [.red, .green, .blue], address: 10), Fixture(name: "b", channels: [.dimmer, .red, .green, .blue, .white], address: 13)]
        l.groups[0].red = 1; l.groups[0].green = 0.5; l.groups[0].blue = 0.5; l.groups[0].intensity = 0.5
        let u = Light.compute(l, time: 0, beat: 0, picture: []).universes[0] ?? []
        check(u.count == 512 && Array(u[9..<12]) == [128, 64, 64], "RGB ohne Dimmer: Helligkeit steckt in der Farbe")
        check(u.count == 512 && Array(u[12..<17]) == [128, 128, 0, 0, 128], "RGBW mit Dimmer: Weißanteil getrennt")
        check(Light.compute(l, time: 0, beat: 0, picture: [], dark: true).universes[0]!.allSatisfy { $0 == 0 }, "Licht aus")
        l.groups[0].mode = .chase
        let c = Light.compute(l, time: 0, beat: 1.2, picture: []).colors
        check(c[l.fixtures[0].id] == .zero && c[l.fixtures[1].id] != .zero, "Lauflicht folgt dem Takt")
        l.groups[0].mode = .picture
        let p = Light.compute(l, time: 0, beat: 0, picture: [SIMD3(1, 0, 0), SIMD3(0, 0, 1)]).colors
        check(p[l.fixtures[0].id]!.x > 0 && p[l.fixtures[1].id]!.z > 0 && p[l.fixtures[1].id]!.x == 0, "Livebild färbt von links nach rechts")
        let gray = Light.columns([UInt8](repeating: 128, count: 576)), blue = Light.columns((0..<144).flatMap { _ in [200, 100, 100, 255] as [UInt8] })
        check(gray.count == 16 && abs(gray[0].x - gray[0].z) < 0.01 && blue[0].x < 0.25 && abs(blue[0].z - 200 / 255) < 0.02, "Livebildfarben: Grau bleibt grau, Farben werden kräftig")
        check(l.conflicts.isEmpty, "Keine Überschneidung")
        l.fixtures[1].address = 12
        check(l.conflicts.count == 2, "Überschneidung wird erkannt")
        l.fixtures[1].address = 510
        check(!l.fixtures[1].fits && Light.compute(l, time: 0, beat: 0, picture: []).universes[0]!.count == 512, "Über Kanal 512: wird nicht gesendet")
        l.fixtures = (0..<128).map { Fixture(name: "\($0)", channels: [.red, .green, .blue, .white], address: $0 * 4 + 1) }
        check(l.freeAddress(count: 4, from: 0) == (1, 1), "Volles Universum: weiter im nächsten")
        l.fixtures.remove(at: 5)
        check(l.freeAddress(count: 4, from: 0) == (0, 21), "Lücke wird genutzt")

        let k = ArtNet.packet(universe: 0x123, sequence: 7, data: [UInt8](repeating: 9, count: 512))
        check(k.count == 530 && Array(k[0..<18]) == [65, 114, 116, 45, 78, 101, 116, 0, 0, 0x50, 0, 14, 7, 0, 0x23, 1, 2, 0], "Art-Net-Kopf")
        check(ArtNet.address("") != nil && ArtNet.address("192.168.1.50") != nil && ArtNet.address("quatsch") == nil, "IP-Adressen")

        // Echter Versand über das Netzwerk an diesen Rechner, samt Nullen beim Ausschalten
        let rx = socket(AF_INET, SOCK_DGRAM, 0)
        defer { close(rx) }
        var a = sockaddr_in()
        a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); a.sin_family = sa_family_t(AF_INET); a.sin_port = ArtNet.port.bigEndian
        let bound = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(rx, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        var wait = timeval(tv_sec: 2, tv_usec: 0)
        setsockopt(rx, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        var show = Lighting()
        show.host = "127.0.0.1"
        show.fixtures = [Fixture(name: "x", channels: [.open], address: 512)]
        let e = LightEngine { .init(lighting: show, beat: 0, picture: []) }
        e.set(sending: true, dark: false)
        e.start()
        var buf = [UInt8](repeating: 0, count: 1024)
        var n = recv(rx, &buf, 1024, 0)
        check(bound == 0 && n == 530 && buf[529] == 255, "Art-Net kommt an")
        Thread.sleep(forTimeInterval: 0.1)
        e.stop()
        var last: UInt8 = 255
        wait = timeval(tv_sec: 0, tv_usec: 200_000)
        setsockopt(rx, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        repeat { n = recv(rx, &buf, 1024, 0); if n == 530 { last = buf[529] } } while n > 0
        check(last == 0, "Beim Beenden gehen die Lampen aus")
    }

    // MARK: Bedienung

    @MainActor private static func operation() {
        guard let app = try? AppState(demo: true) else { return check(false, "App-Zustand") }
        func at(_ l: Int, _ c: Int) -> CellRef { CellRef(layer: l, column: c) }
        app.directStart = false
        app.select(at(0, 2))
        check(app.selection == at(0, 2) && app.project.layers[0].active == 0, "Klick ändert nur die Vorschau")
        app.launchSelection()
        check(app.isLive(at(0, 2)), "Live schalten")
        let id = app.project[at(0, 2)]?.id
        app.move(at(0, 2), to: at(0, 0))
        check(app.isLive(at(0, 0)) && app.project[at(0, 0)]?.id == id, "Verschobener Clip bleibt live")
        app.move(at(0, 0), to: at(3, 0))
        check(app.project.layers[0].active == nil && app.project[at(3, 0)]?.id == id && !app.isLive(at(3, 0)), "Anderswohin verschobener Clip hält an")
        app.launchColumn(1)
        check((0..<3).allSatisfy { app.isLive(at($0, 1)) } && app.project.layers[3].active == nil, "Spalte starten")
        app.remove(at(1, 1))
        check(app.project[at(1, 1)] == nil && app.project.layers[1].active == nil, "Entfernen hält den Clip an")
        app.put(Clip(file: URL(fileURLWithPath: "/fehlt/x.mov"))!, at: at(1, 7))
        app.launch(at(1, 7))
        check(app.message != nil && app.project.layers[1].active == nil, "Fehlende Datei: Hinweis statt Ausfall")
        app.message = nil
        check(app.importFiles([URL(fileURLWithPath: "/x/notiz.txt")]).isEmpty && app.message != nil, "Falscher Dateityp: Hinweis")
        app.output.toggle()
        check(app.output.active != nil || app.output.screens.isEmpty, "Ausgabe öffnet")
        app.output.close()
        check(app.output.active == nil, "Ausgabe schließt")
    }

    // MARK: Bild

    private static let w = 640, h = 360

    private static func rendering(_ folder: String) throws {
        let gpu = try GPU()
        print("GPU: \(gpu.device.name)")
        var sheet: [CGImage] = []

        func frames(_ p: Project, count: Int, blackout: Bool = false, preview: CellRef? = nil, _ r: FrameRenderer) {
            for _ in 0..<count {
                let cmd = r.queue.makeCommandBuffer()!
                r.render(cmd, p, preview: preview, blackout: blackout, dt: 1 / 30, beat: 0.1)
                cmd.commit()
                cmd.waitUntilCompleted()
                if let e = cmd.error { check(false, "GPU: \(e)") }
            }
        }
        func single(_ c: Clip) -> Project { var p = Project(); p.layers[0].clips[0] = c; p.layers[0].active = 0; return p }
        func brightness(_ px: [UInt8]) -> Double { px.isEmpty ? 0 : Double(px.reduce(0) { $0 + Int($1) }) / Double(px.count) - 255 / 4 }

        // Jeder Effekt zeigt etwas und bewegt sich
        for g in Generator.allCases {
            let r = try FrameRenderer(gpu: gpu, width: w, height: h)
            let p = single(Clip(g))
            frames(p, count: g == .smoke ? 90 : 12, r)
            let a = gpu.read(r.live, queue: r.queue)
            if let img = gpu.image(r.live, queue: r.queue) { sheet.append(img) }
            frames(p, count: 12, r)
            let b = gpu.read(r.live, queue: r.queue)
            check(brightness(a) > 0.5, "\(g.title) ist sichtbar (\(String(format: "%.1f", brightness(a))))")
            check(a != b, "\(g.title) bewegt sich")
            frames(p, count: 1, blackout: true, r)
            if g == .fire { check(brightness(gpu.read(r.live, queue: r.queue)) < 0.01, "Blackout ist schwarz") }
        }
        for s in TextStyle.allCases {
            var c = Clip(.text); c.params.textStyle = s; c.params.text = "HALLO\nWELT"
            let r = try FrameRenderer(gpu: gpu, width: w, height: h)
            frames(single(c), count: 20, r)
            if let img = gpu.image(r.live, queue: r.queue) { sheet.append(img) }
        }

        // Mischformeln gegen eine Rechnung auf der CPU
        let bottom: [Double] = [0.8, 0.4, 0.2], top: [Double] = [0.6, 0.2, 0.9]
        let f1 = folder + "/unten.png", f2 = folder + "/oben.png"
        check(flat(bottom, f1) && flat(top, f2), "Testbilder schreiben")
        for mode in BlendMode.allCases {
            var p = single(Clip(file: URL(fileURLWithPath: f1))!)
            p.layers[1].clips[0] = Clip(file: URL(fileURLWithPath: f2))!
            p.layers[1].active = 0
            p.layers[1].blend = mode
            let r = try FrameRenderer(gpu: gpu, width: 64, height: 36)
            frames(p, count: 1, r)
            let px = pixel(gpu.read(r.live, queue: r.queue), 64, 32, 18)
            let want = zip(bottom, top).map { blend(mode, $0, $1) }
            check(zip(px, want).allSatisfy { abs($0 - $1) < 0.02 }, "Mischen \(mode.title): \(px.map { String(format: "%.2f", $0) })")
        }

        // Deckkraft, A/B und Strobo wirken
        var ab = single(Clip(file: URL(fileURLWithPath: f1))!)
        ab.layers[0].bus = .b
        ab.crossfader = 0
        let r = try FrameRenderer(gpu: gpu, width: 64, height: 36)
        frames(ab, count: 1, r)
        check(pixel(gpu.read(r.live, queue: r.queue), 64, 32, 18)[0] < 0.01, "A/B links blendet B aus")
        ab.crossfader = 0.25
        frames(ab, count: 1, r)
        check(abs(pixel(gpu.read(r.live, queue: r.queue), 64, 32, 18)[0] - 0.4) < 0.02, "A/B halb blendet B halb ein")

        // Schnitte: pixelgenaue Lage, Ausschnitt und Drehung
        let quad = folder + "/quadranten.png"
        check(quadrants(quad), "Quadranten schreiben")
        let q = try FrameRenderer(gpu: gpu, width: 64, height: 36)
        frames(single(Clip(file: URL(fileURLWithPath: quad))!), count: 1, q)
        var m = Mapping(enabled: true, width: 64, height: 36)
        m.slices = [Slice(name: "a", source: Area(x: 0.5, y: 0, w: 0.5, h: 0.5), target: Area(x: 3, y: 5, w: 10, h: 10)),
                    Slice(name: "b", target: Area(x: 20, y: 0, w: 36, h: 36), turn: 1)]
        let out = gpu.texture(64, 36), cmd = q.queue.makeCommandBuffer()!
        gpu.place(cmd, out, q.live, Engine.placement(m, width: 64, height: 36))
        cmd.commit()
        let px = gpu.read(out, queue: q.queue)
        func near(_ x: Int, _ y: Int, _ c: [Double]) -> Bool { zip(pixel(px, 64, x, y), c).allSatisfy { abs($0 - $1) < 0.1 } }
        // An den Kanten zählt nur, welche Pixel leuchten; Farben mischen sich dort beim Verkleinern
        func lit(_ x: Int, _ y: Int) -> Bool { pixel(px, 64, x, y)[1] > 0.7 }
        func black(_ x: Int, _ y: Int) -> Bool { pixel(px, 64, x, y).allSatisfy { $0 == 0 } }
        check(lit(3, 5) && lit(12, 5) && lit(3, 14) && lit(12, 14) && black(2, 5) && black(3, 4) && black(13, 14) && black(12, 15) && near(8, 9, [0, 1, 0]),
              "Schnitt liegt auf den Pixel genau")
        // Rot oben links, Grün oben rechts, Blau unten links, Weiß unten rechts; 90° im Uhrzeigersinn
        check(near(25, 5, [0, 0, 1]) && near(50, 5, [1, 0, 0]) && near(25, 30, [1, 1, 1]) && near(50, 30, [0, 1, 0]), "Drehung um 90°")
        let empty = Engine.placement(Mapping(enabled: true), width: 1024, height: 768)
        check(empty.count == 1 && empty[0].target == Area(x: 0, y: 96, w: 1024, h: 576), "Ohne Schnitte: ganzes Bild statt Schwarz")
        let demo = Wall()
        let pattern = Mapping(enabled: true, slices: demo.slices(outputWidth: 1920, outputHeight: 1080)!)
        check(TestPattern.make(pattern).map { write($0, folder + "/testbild.jpg") } ?? false, "Testbild")

        // Ebenen-Effekte
        for (neon, glitch) in [(1.0, 0.0), (0.0, 1.0)] {
            var p = single(Clip(.bubbles))
            p.layers[0].neon = neon; p.layers[0].glitch = glitch
            let r = try FrameRenderer(gpu: gpu, width: w, height: h)
            frames(p, count: 15, r)
            check(brightness(gpu.read(r.live, queue: r.queue)) > 0.3, neon > 0 ? "Neon-Effekt" : "Glitch-Effekt")
            if let img = gpu.image(r.live, queue: r.queue) { sheet.append(img) }
        }

        // Video: läuft, und beim Wechsel bleibt das alte Bild bis zum ersten neuen stehen
        let movie = folder + "/test.mov"
        try makeMovie(movie)
        var v = single(Clip(file: URL(fileURLWithPath: f1))!)
        v.layers[0].clips[1] = Clip(file: URL(fileURLWithPath: movie))!
        let vr = try FrameRenderer(gpu: gpu, width: 64, height: 36)
        frames(v, count: 2, vr)
        v.layers[0].active = 1
        frames(v, count: 1, vr)
        check(pixel(gpu.read(vr.live, queue: vr.queue), 64, 32, 18)[0] > 0.7, "Wechsel ohne schwarze Lücke")
        var green = false
        let limit = Date().addingTimeInterval(15)
        while !green && Date() < limit {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            frames(v, count: 1, vr)
            let px = pixel(gpu.read(vr.live, queue: vr.queue), 64, 32, 18)
            green = px[1] > 0.5 && px[0] < 0.4
        }
        check(green, "Video wird abgespielt")
        // Video ist 1 s lang: nach 2,5 s muss es dank Schleife noch laufen
        RunLoop.main.run(until: Date().addingTimeInterval(2.5))
        frames(v, count: 1, vr)
        check(pixel(gpu.read(vr.live, queue: vr.queue), 64, 32, 18)[1] > 0.5, "Video läuft in Schleife")
        vr.closeAll()

        // Geschwindigkeit bei voller Auflösung
        var full = Project.starter()
        for i in 0..<3 { full.layers[i].active = 0; full.layers[i].neon = 0.5 }
        let big = try FrameRenderer(gpu: gpu, width: 1920, height: 1080)
        frames(full, count: 5, big)
        let t0 = CFAbsoluteTimeGetCurrent()
        frames(full, count: 30, preview: CellRef(layer: 0, column: 2), big)
        print(String(format: "1080p, 3 Ebenen + Vorschau: %.1f ms je Bild", (CFAbsoluteTimeGetCurrent() - t0) / 30 * 1000))
        if let img = gpu.image(big.live, queue: big.queue) { sheet.append(img) }
        check(contact(sheet, folder + "/uebersicht.jpg"), "Übersicht geschrieben")
    }

    private static func pixel(_ px: [UInt8], _ w: Int, _ x: Int, _ y: Int) -> [Double] {
        let i = (y * w + x) * 4
        return px.count > i + 2 ? [px[i + 2], px[i + 1], px[i]].map { Double($0) / 255 } : [-1, -1, -1]
    }

    private static func blend(_ m: BlendMode, _ b: Double, _ s: Double) -> Double {
        switch m {
        case .normal: return s
        case .add: return min(1, b + s)
        case .multiply: return b * s
        case .screen: return b + s - b * s
        case .overlay: return b < 0.5 ? 2 * b * s : 1 - 2 * (1 - b) * (1 - s)
        case .darken: return min(b, s)
        case .lighten: return max(b, s)
        case .difference: return abs(b - s)
        case .exclusion: return b + s - 2 * b * s
        case .softLight: return b * b + 2 * s * b * (1 - b)
        case .subtract: return max(0, b - s)
        }
    }

    private static func flat(_ c: [Double], _ path: String) -> Bool {
        guard let x = GPU.bitmap(160, 90) else { return false }
        x.setFillColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: c.map { CGFloat($0) } + [1])!)
        x.fill(CGRect(x: 0, y: 0, width: 160, height: 90))
        return x.makeImage().map { write($0, path) } ?? false
    }

    private static func quadrants(_ path: String) -> Bool {
        guard let x = GPU.bitmap(160, 90) else { return false }
        for (c, r) in [([1, 0, 0], (0, 45)), ([0, 1, 0], (80, 45)), ([0, 0, 1], (0, 0)), ([1, 1, 1], (80, 0))] as [([CGFloat], (Int, Int))] {
            x.setFillColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: c + [1])!)
            x.fill(CGRect(x: r.0, y: r.1, width: 80, height: 45))
        }
        return x.makeImage().map { write($0, path) } ?? false
    }

    private static func contact(_ images: [CGImage], _ path: String) -> Bool {
        let cols = 4, cw = 240, ch = 135
        guard let c = GPU.bitmap(cols * cw, (images.count + cols - 1) / cols * ch) else { return false }
        for (i, img) in images.enumerated() { c.draw(img, in: CGRect(x: i % cols * cw, y: c.height - (i / cols + 1) * ch, width: cw - 3, height: ch - 3)) }
        return c.makeImage().map { write($0, path) } ?? false
    }

    /// 1 Sekunde Grün, H.264
    private static func makeMovie(_ path: String) throws {
        try? FileManager.default.removeItem(atPath: path)
        let writer = try AVAssetWriter(outputURL: URL(fileURLWithPath: path), fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 180])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        var px: CVPixelBuffer?
        CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, nil, &px)
        guard let px else { throw GPUError(errorDescription: "Kein Pixelpuffer") }
        CVPixelBufferLockBaseAddress(px, [])
        let row = CVPixelBufferGetBytesPerRow(px), base = CVPixelBufferGetBaseAddress(px)!.assumingMemoryBound(to: UInt8.self)
        for y in 0..<180 { for x in 0..<320 { let i = y * row + x * 4; base[i] = 30; base[i + 1] = 200; base[i + 2] = 30; base[i + 3] = 255 } }
        CVPixelBufferUnlockBaseAddress(px, [])
        for f in 0..<30 {
            while !input.isReadyForMoreMediaData { usleep(2000) }
            adaptor.append(px, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: 30))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: 30, timescale: 30))
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        if writer.status != .completed { throw writer.error ?? GPUError(errorDescription: "Testvideo") }
    }
}
