import SwiftUI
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
        usb()
        streaming()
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
        for (h, name) in Project.sizes {
            var q = p; q.height = h
            check((try? Project.decode(q.encoded())) == q, "Projekt in \(name) lässt sich sichern und öffnen")
        }
        check((try? Project.decode({ var q = p; q.height = 1000; return q }().encoded())) == nil, "Unbekannte Auflösung wird abgelehnt")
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

    // MARK: USB-DMX

    private static func usb() {
        check(USBAdapter.proPacket([UInt8](repeating: 9, count: 512)).prefix(6) == [0x7E, 6, 1, 2, 0, 9] && USBAdapter.proPacket([UInt8](repeating: 9, count: 512)).count == 518, "USB Pro: Paketkopf")
        var host: Int32 = -1, device: Int32 = -1
        var name = [CChar](repeating: 0, count: 128)
        guard openpty(&host, &device, &name, nil, nil) == 0 else { return check(false, "Pseudo-Anschluss") }
        defer { close(host); close(device) }
        _ = fcntl(host, F_SETFL, O_NONBLOCK)
        var t = termios()
        tcgetattr(device, &t); cfmakeraw(&t); tcsetattr(device, TCSANOW, &t)
        var show = Lighting()
        show.fixtures = [Fixture(name: "x", channels: [.open], universe: 3, address: 512)]
        let e = LightEngine { .init(lighting: show, beat: 0, picture: []) }
        e.set(sending: true, dark: false, usb: USBAdapter(path: String(cString: name), kind: .pro, universe: 3))
        e.start()
        var got: [UInt8] = []
        func read(_ seconds: Double) {
            let end = Date().addingTimeInterval(seconds)
            var b = [UInt8](repeating: 0, count: 4096)
            while Date() < end { let n = Darwin.read(host, &b, 4096); if n > 0 { got += b[0..<n] } else { usleep(1000) } }
        }
        read(0.5)
        let lit = got.count >= 1036 && got[0] == 0x7E && got[516] == 255 && got[517] == 0xE7 && got[518] == 0x7E
        check(lit, "USB Pro: Werte kommen am Adapter an (\(got.count) Bytes)\(e.problem.map { ", " + $0 } ?? "")")
        let reader = DispatchQueue(label: "test"), done = DispatchSemaphore(value: 0)
        reader.async { read(0.6); done.signal() }
        e.stop()
        done.wait()
        check(got.count % 518 == 0 && got.suffix(518).dropFirst(5).dropLast().allSatisfy { $0 == 0 }, "USB Pro: Beim Beenden gehen die Lampen aus")
        let gone = USBDMX(USBAdapter(path: "/dev/cu.gibtesnicht", kind: .open))
        gone.send([1]); Thread.sleep(forTimeInterval: 0.1)
        check(gone.problem == "USB-Adapter nicht gefunden", "USB: fehlender Adapter wird gemeldet")
        gone.stop()
    }

    // MARK: Stream

    private static func streaming() {
        let v: [AMF] = [.string("connect"), .number(1), .object(["a": .bool(true), "b": .null, "c": .object(["d": .string("ü")])]), .null]
        check(AMF.decode(v.flatMap(\.data)) == v && AMF.decode([3, 0, 1]) == [] && AMF.decode([2, 255, 255, 1]) == [], "AMF schreiben und lesen, auch Unsinn")
        let yt = StreamAddress("rtmps://a.rtmps.youtube.com/live2")
        check(yt?.port == 443 && yt?.app == "live2" && yt?.secure == true && StreamAddress("rtmp://1.2.3.4:1936/a/b")?.app == "a/b", "Streamadressen")
        check(StreamAddress("http://x/y") == nil && StreamAddress("rtmp://x") == nil && StreamAddress("") == nil && StreamAddress("rtmp://x:99999/a") == nil, "Falsche Streamadressen")
        let k = RTMPConnection.pack(type: 9, channel: 6, stream: 1, time: 0x1000000, [UInt8](repeating: 7, count: 300), chunk: 128)
        check(k.count == 12 + 4 + 300 + 2 * 5 && Array(k[0..<16]) == [6, 255, 255, 255, 0, 1, 44, 9, 1, 0, 0, 0, 1, 0, 0, 0] && k[144] == 0xC6 && k[145] == 1, "RTMP-Abschnitte, auch nach fünf Stunden")
        let a = StreamAudio()
        let silence = a.packets(until: 1)
        check(silence.count > 40 && silence.count <= 46 && silence.allSatisfy { $0.data.count > 2 && $0.data[0] == 0xAF }, "Stille als AAC: \(silence.count) Pakete je Sekunde")
        // Falscher Server: Meldung statt Absturz, und Beenden klappt trotzdem
        let s = Streamer()
        s.start(StreamSettings(server: "rtmp://127.0.0.1:9/x", key: "k"))
        Thread.sleep(forTimeInterval: 0.6)
        if case .waiting(let why) = s.status.state { check(why.contains("lehnt"), "Stream: \(why)") } else { check(false, "Stream ohne Server: \(s.status.state)") }
        s.stop()
        check(s.status.state == .off, "Stream endet")
    }

    /// `Flimmer --streamtest <server> <schlüssel> [höhe]`: sendet zehn Sekunden lang das Vorführbild
    static func stream(to server: String, key: String, height: Int) -> Bool {
        var p = Project.starter()
        p.height = height
        p.layers[0].active = 0; p.layers[2].active = 1
        guard let e = try? Engine(.init(project: p, preview: nil)) else { return false }
        e.start()
        e.outputs.setStream(StreamSettings(server: server, key: key, kbps: SendSettings.rate(for: height), height: height))
        var good = false
        for _ in 0..<24 {
            Thread.sleep(forTimeInterval: 0.5)
            let s = e.outputs.streamer.status
            print(s, e.fps, "Bilder/s")
            if case .live(let since) = s.state { good = true; if Date().timeIntervalSince(since) > 10 { break } }
        }
        e.outputs.stop()
        Thread.sleep(forTimeInterval: 0.5)
        return good
    }

    /// Syphon und NDI: senden und selbst wieder empfangen
    private static func exchange(_ gpu: GPU, _ q: FrameRenderer) throws {
        func quadrants(_ t: MTLTexture) -> Bool {
            let px = gpu.read(t, queue: q.queue), w = t.width, h = t.height
            return zip([(w / 4, h / 4), (w * 3 / 4, h / 4), (w / 4, h * 3 / 4), (w * 3 / 4, h * 3 / 4)], [[1.0, 0, 0], [0, 1, 0], [0, 0, 1], [1, 1, 1]])
                .allSatisfy { p, c in zip(pixel(px, w, p.0, p.1), c).allSatisfy { abs($0 - $1) < 0.12 } }
        }
        func upright(_ i: LiveInput) -> MTLTexture? {
            guard let t = i.texture, let cmd = q.queue.makeCommandBuffer() else { return nil }
            let o = gpu.texture(t.width, t.height)
            var u = Uniforms(); u.f.x = i.upsideDown ? 1 : 0
            gpu.pass(cmd, o, "f_flip", [t], u)
            cmd.commit()
            return o
        }
        let big = try FrameRenderer(gpu: gpu, width: 640, height: 360)
        let copy = big.queue.makeCommandBuffer()!
        gpu.pass(copy, big.live, "f_copy", [q.live]); copy.commit(); copy.waitUntilCompleted()
        let out = LiveOutputs(gpu)
        func send() {
            guard let cmd = big.queue.makeCommandBuffer() else { return }
            out.encode(cmd, big.live, now: ProcessInfo.processInfo.systemUptime)
            cmd.commit(); cmd.waitUntilCompleted()
        }
        // Wartet mit laufender Ereignisschleife, weil Syphon Mitteilungen darüber empfängt
        func wait(_ seconds: Double, _ done: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while Date() < end { send(); RunLoop.main.run(until: Date().addingTimeInterval(0.03)); if done() { return true } }
            return false
        }
        check(out.setSyphon(true), "Syphon startet")
        check(wait(5) { Syphon.servers().contains { $0.name == "Livebild" } }, "Syphon: Quelle erscheint in der Liste")
        if let s = Syphon.servers().first(where: { $0.name == "Livebild" }) {
            let r = Syphon.Receiver(s, device: gpu.device)
            check(wait(5) { r.refresh(); return r.texture != nil } && out.syphonInUse, "Syphon: Verbindung steht")
            check(wait(3) { r.refresh(); return upright(r).map(quadrants) ?? false }, "Syphon: Bild kommt richtig herum an")
            // Zeile 0 der Fläche muss unten sein, sonst sehen andere Programme das Bild kopfstehend
            check(r.texture.map { pixel(gpu.read($0, queue: q.queue), $0.width, $0.width / 4, $0.height / 4) }.map { $0[2] > 0.8 && $0[0] < 0.2 } ?? false, "Syphon: Zeile 0 ist unten")
            r.close()
        }
        _ = out.setSyphon(false)
        check(wait(3) { !Syphon.servers().contains { $0.name == "Livebild" } }, "Syphon: Quelle verschwindet")

        guard NDI.library != nil else { print("        NDI-Laufzeit nicht installiert, Test übersprungen"); check(!out.setNDI(true), "NDI: fehlende Laufzeit wird gemeldet"); return }
        check(out.setNDI(true), "NDI startet")
        var name: String?
        check(wait(15) { name = NDI.sources().first { $0.contains("(Flimmer)") }; return name != nil }, "NDI: Quelle erscheint im Netz")
        if let name {
            let r = NDI.Receiver(name: name, device: gpu.device)
            check(wait(10) { r.refresh(); return r.texture != nil } && out.ndiViewers == 1, "NDI: Verbindung steht")
            check(r.texture?.width == 640 && wait(3) { r.refresh(); return r.texture.map(quadrants) ?? false }, "NDI: Bild kommt richtig herum an")
            r.close()
        }
        _ = out.setNDI(false)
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
        // Abbau, während der Licht-Taktgeber läuft: Früher stürzte das gelegentlich ab
        for _ in 0..<15 {
            autoreleasepool {
                guard let e = try? Engine(.init(project: .starter(), preview: nil)) else { return check(false, "Engine") }
                e.start()
                Thread.sleep(forTimeInterval: 0.03)
            }
        }
        check(true, "Engine lässt sich im Betrieb abbauen")
        // Jede Seite einmal aufbauen: Ein fehlender Baustein fällt sonst erst beim Öffnen auf
        for t in SettingsTab.allCases {
            app.settingsTab = t
            let v = NSHostingView(rootView: SettingsView().environmentObject(app))
            v.frame = NSRect(x: 0, y: 0, width: 720, height: 640)
            v.layoutSubtreeIfNeeded()
            check(v.fittingSize.width > 300 && v.fittingSize.width <= 720, "Einstellungen: \(t.title)")
        }
        check(AppState.Screen.allCases.map { SettingsTab($0) } == [.mix, .wall, .light, .send], "Zahnrad öffnet die passende Seite")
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

        check(Generator.allCases.count == 50 && Set(Generator.allCases.map(\.title)).count == 50, "50 Effekte mit eigenen Namen")
        check(Generator.Group.allCases.flatMap(\.members).count == 50, "Jeder Effekt steht in einer Gruppe")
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
        gpu.place(cmd, out, q.live, m.placement(width: 64, height: 36))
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
        // Vier Ecken: Das Bild folgt dem Viereck, außerhalb bleibt es schwarz
        var bend2: MTLCommandBuffer!
        var warp = Mapping(enabled: true, width: 640, height: 360, slices: [Slice(name: "w", target: Area(x: 0, y: 0, w: 640, h: 360))])
        check(warp.slices[0].move(corner: 0, to: Offset(x: 160, y: 40)) && warp.slices[0].move(corner: 1, to: Offset(x: -160, y: 40)) && warp.isWarped, "Ecken lassen sich verschieben")
        let before = warp
        check(!warp.slices[0].move(corner: 0, to: Offset(x: 900, y: 500)) && warp == before, "Umgeklapptes Viereck wird abgelehnt")
        let unit = Quad.toUnit(warp.slices[0].quad)!
        let ends = warp.slices[0].quad.map { p -> SIMD2<Double> in let h = unit * SIMD3(p.x, p.y, 1); return SIMD2(h.x / h.z, h.y / h.z) }
        check(zip(ends, [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)]).allSatisfy { abs($0.x - $1.x) + abs($0.y - $1.y) < 1e-9 }, "Homographie trifft die Ecken")
        let bent = gpu.texture(640, 360), bend = q.queue.makeCommandBuffer()!
        gpu.place(bend, bent, q.live, warp.placement(width: 640, height: 360))
        bend.commit()
        let bp = gpu.read(bent, queue: q.queue)
        func at(_ x: Int, _ y: Int, _ c: [Double]) -> Bool { zip(pixel(bp, 640, x, y), c).allSatisfy { abs($0 - $1) < 0.05 } }
        check(at(20, 60, [0, 0, 0]) && at(620, 60, [0, 0, 0]) && at(320, 20, [0, 0, 0]) && at(200, 60, [1, 0, 0]) && at(440, 60, [0, 1, 0]) && at(20, 350, [0, 0, 1]) && at(620, 350, [1, 1, 1]),
              "Vier Ecken: Bild liegt im Viereck")
        // Bei einer schrägen Fläche liegt die Bildmitte im Schnittpunkt der Diagonalen: y = 40 + 320 / 3
        check(at(300, 130, [1, 0, 0]) && at(300, 165, [0, 0, 1]) && abs(pixel(bp, 640, 300, 146)[0] - 0.5) < 0.15, "Vier Ecken: Perspektive statt bloßem Stauchen")
        warp.slices[0].corners = [Offset(), Offset(), Offset(), Offset()]
        gpu.place({ bend2 = q.queue.makeCommandBuffer()!; return bend2 }(), bent, q.live, warp.placement(width: 640, height: 360))
        bend2.commit()
        let sp = gpu.read(bent, queue: q.queue)
        check(zip([(0, 0), (639, 0), (0, 359), (639, 359)], [[1.0, 0, 0], [0, 1, 0], [0, 0, 1], [1, 1, 1]]).allSatisfy { p, c in zip(pixel(sp, 640, p.0, p.1), c).allSatisfy { abs($0 - $1) < 0.05 } }, "Vier Ecken in Ruhe: Rand bleibt voll")
        check((try? Project.decode({ var p = Project(); p.mapping = before; return p }().encoded()))?.mapping == before, "Ecken werden gesichert")
        try exchange(gpu, q)
        let empty = Mapping(enabled: true).placement(width: 1024, height: 768)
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
        var light: [Int: [Double]] = [:]
        for (h, name) in Project.sizes {
            let big = try FrameRenderer(gpu: gpu, width: h * 16 / 9, height: h)
            frames(full, count: 5, big)
            let t0 = CFAbsoluteTimeGetCurrent()
            frames(full, count: 30, preview: CellRef(layer: 0, column: 2), big)
            print(String(format: "\(name), 3 Ebenen + Vorschau: %.1f ms je Bild", (CFAbsoluteTimeGetCurrent() - t0) / 30 * 1000))
            if h == 1080, let img = gpu.image(big.live, queue: big.queue) { sheet.append(img) }
            if h == 2160, let img = gpu.image(big.live, queue: big.queue) { check(write(img, folder + "/4k.png") && img.width == 3840, "4K-Bild geschrieben") }
            // Mittlere Farbe: Neon, Text und Rauch sollen in jeder Auflösung gleich wirken
            let small = gpu.texture(16, 9), cmd = big.queue.makeCommandBuffer()!
            var u = Uniforms(); u.f = SIMD4(1 / 16, 1 / 9, 0, 0)
            gpu.pass(cmd, small, "f_average", [big.live], u); cmd.commit()
            let px = gpu.read(small, queue: big.queue)
            light[h] = (0..<3).map { c in Double(stride(from: c, to: px.count, by: 4).reduce(0) { $0 + Int(px[$1]) }) / 144 / 255 }
            big.closeAll()
        }
        check(zip(light[1080]!, light[2160]!).allSatisfy { abs($0 - $1) < 0.03 }, "4K sieht aus wie 1080p: \(light[1080]!.map { ($0 * 100).rounded() }) und \(light[2160]!.map { ($0 * 100).rounded() }) %")
        // Jeder Effekt einzeln in 4K: Keiner darf allein das Bild zum Ruckeln bringen
        var cost: [(Generator, Double)] = []
        for g in Generator.allCases {
            let big = try FrameRenderer(gpu: gpu, width: 3840, height: 2160)
            frames(single(Clip(g)), count: 4, big)
            let t = CFAbsoluteTimeGetCurrent()
            frames(single(Clip(g)), count: 10, big)
            cost.append((g, (CFAbsoluteTimeGetCurrent() - t) / 10 * 1000))
            big.closeAll()
        }
        cost.sort { $0.1 > $1.1 }
        print("Teuerste Effekte in 4K, ms je Bild: " + cost.prefix(12).map { String(format: "%@ %.1f", $0.0.title, $0.1) }.joined(separator: ", "))
        let t1 = CFAbsoluteTimeGetCurrent()
        check(TextMask.make("KOKOLORES", width: 3840, height: 2160) != nil, "Text in 4K")
        print(String(format: "Text in 4K vorbereiten: %.0f ms", (CFAbsoluteTimeGetCurrent() - t1) * 1000))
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
